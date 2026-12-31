{
  flake.modules.nixos.nas =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      syncDirs = {
        projects = "Projects";
        school = "Documents/School";
      };

      # Syncs $1 (a local directory) with $2 (its path on the share) whenever
      # either side changes. inotify reports local changes and smbclient remote
      # ones, as rclone has no change notifications for SMB.
      nasSync = pkgs.writeShellApplication {
        name = "nas-sync";
        runtimeInputs = with pkgs; [
          bash
          coreutils
          findutils
          gnugrep
          gnused
          inotify-tools
          rclone
          samba
        ];
        text = ''
          export LC_ALL=C
          dir=$1 remote=$2 state=''${STATE_DIRECTORY:?}

          conf() { sed -n "s/^$1 *= *//p" "''${RCLONE_CONFIG:?}"; }
          host=$(conf host)
          user=$(conf user)

          online() {
            # shellcheck disable=SC2016
            timeout 5 bash -c 'true < "/dev/tcp/$1/445"' _ "$host" 2>/dev/null
          }

          watch_local() {
            while true; do
              inotifywait -qmr -e close_write,create,delete,move --format local "$dir" || true
              sleep 5
            done
          }

          # Reports every reconnect too, to catch up on whatever was missed.
          watch_remote() {
            PASSWD=$(rclone reveal "$(conf pass)")
            export PASSWD
            local offline=
            while true; do
              if online; then
                [ -z "$offline" ] || echo "NAS reachable again" >&2
                offline=
                echo connected
                stdbuf -oL smbclient "//$host/NAS" -U "$user" -W WORKGROUP -s /dev/null \
                  -O 'SO_KEEPALIVE TCP_KEEPIDLE=10 TCP_KEEPINTVL=5 TCP_KEEPCNT=3' \
                  -c "notify \"''${remote//\//\\}\"" 2>/dev/null |
                  grep --line-buffered -E '^[0-9a-f]{4} ' || true
              elif [ -z "$offline" ]; then
                echo "NAS unreachable, waiting for it" >&2
                offline=1
              fi
              sleep 5
            done
          }

          # SMB drops the executable bit, so put it back on received files that
          # had it before, and set it on new scripts and ELF binaries.
          snapshot_modes() {
            touch "$state/started"
            find "$dir" -type f -perm -u+x -print0 | sort -z > "$state/exec"
            find "$dir" -type f ! -perm -u+x -print0 | sort -z > "$state/plain"
          }
          restore_modes() {
            find "$dir" -type f ! -perm -u+x -newercc "$state/started" -print0 |
              sort -z > "$state/received"
            {
              comm -z -12 "$state/received" "$state/exec"
              comm -z -23 "$state/received" <(sort -zm "$state/exec" "$state/plain") |
                while IFS= read -r -d "" file; do
                  magic=
                  IFS= read -r -N 4 magic 2>/dev/null < "$file" || true
                  case $magic in
                    '#!'* | $'\x7fELF') printf '%s\0' "$file" ;;
                  esac
                done
            } | xargs -0r chmod -f +x -- || true
          }

          run_sync() {
            online || return 1
            local args=() status=0
            if [ -z "$(find "$state/bisync" -name "*.path1.lst" 2>/dev/null)" ]; then
              echo "no usable sync history, merging both sides"
              args=(--resync --resync-mode newer)
            fi
            snapshot_modes
            rclone bisync "$dir" "nas:NAS/$remote" "''${args[@]}" \
              --workdir "$state/bisync" \
              --links \
              --create-empty-src-dirs \
              --fix-case \
              --max-delete 100 \
              --conflict-resolve newer \
              --resilient --recover --max-lock 2m \
              --exclude '*.{{[0-9a-f]{8}}}.partial' \
              --transfers 16 \
              --color NEVER || status=$?
            restore_modes
            return "$status"
          }

          pending=
          { watch_local & watch_remote & wait; } | while true; do
            if [ -n "$pending" ]; then
              read -r -t 30 _ || true
            else
              read -r _
            fi
            # Let a burst of changes settle, but not forever.
            deadline=$((SECONDS + 10))
            while [ "$SECONDS" -lt "$deadline" ] && read -r -t 1 _; do :; done
            if run_sync; then pending=; else pending=1; fi
          done
        '';
      };
    in
    {
      systemd.tmpfiles.rules = [
        "d /home/maxfh/Documents 0755 maxfh users -"
      ]
      ++ map (dir: "d /home/maxfh/${dir} 0755 maxfh users -") (lib.attrValues syncDirs);

      systemd.services = lib.mapAttrs' (
        name: dir:
        lib.nameValuePair "nas-sync-${name}" {
          description = "Two-way sync of ~/${dir} with the NAS";
          wantedBy = [ "multi-user.target" ];
          # Keep throwaway VMs from changing the real files.
          unitConfig.ConditionVirtualization = "!vm";

          environment.RCLONE_CONFIG = config.sops.secrets."rclone-nas-conf".path;

          serviceConfig = {
            User = "maxfh";
            Group = "users";
            StateDirectory = "nas-sync/${name}";
            ExecStart = "${lib.getExe nasSync} /home/maxfh/${dir} ${dir}";
            Restart = "always";
            RestartSec = 5;
          };
        }
      ) syncDirs;
    };
}
