{
  lib,
  inputs,
  ...
}:
{
  flake.modules.nixos.desktop =
    { pkgs, config, ... }:
    let
      cfg = config.my.desktop;
    in
    {
      imports = [
        ./options.nix
        inputs.self.modules.nixos.steam
        inputs.self.modules.nixos.vivaldi
        inputs.self.modules.nixos.zen-browser
        inputs.self.modules.nixos.floorp
        inputs.self.modules.nixos.obs
        inputs.self.modules.nixos.greetd
        inputs.self.modules.nixos.xdg
        inputs.self.modules.nixos.flatpak
        inputs.self.modules.nixos.scripts
        inputs.self.modules.nixos.kitty
        inputs.self.modules.nixos.ghostty
        inputs.self.modules.nixos.hyprland
        inputs.self.modules.nixos.noctalia
        inputs.self.modules.nixos.mimeapps
        inputs.self.modules.nixos.discord
        inputs.self.modules.nixos.nemo
        inputs.self.modules.nixos.qview
        inputs.self.modules.nixos.niri
        inputs.self.modules.nixos.kdeconnect
        inputs.self.modules.nixos.kde
        inputs.self.modules.nixos.virt-manager
      ];

      config = lib.mkMerge [
        {
          # Electrum's python deps are broken on current nixpkgs. Drop these once
          nixpkgs.overlays = [
            (_final: prev: {
              pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
                (_pyfinal: pyprev: {
                  # (via trezor) pins flit_core<4 as build backend; nixpkgs has 4.x.
                  construct-classes = pyprev.construct-classes.overridePythonAttrs (old: {
                    postPatch = (old.postPatch or "") + ''
                      substituteInPlace pyproject.toml \
                        --replace-fail 'flit_core>=3.4,<4' 'flit_core>=3.4'
                    '';
                  });
                  # Test collection crashes on the newer pytest-asyncio; tests only.
                  aiorpcx = pyprev.aiorpcx.overridePythonAttrs { doCheck = false; };
                })
              ];
            })
          ];
        }
        {
          environment.systemPackages = with pkgs; [
            config.my.terminal
            prismlauncher
            heroic
            gale
            inputs.nixpkgs-stable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.prusa-slicer
            antigravity-ide
            spotify-player
            electrum
            obs-studio
            godot
            inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-desktop
          ];
          users.users.maxfh.packages = [ pkgs.libreoffice ];
        }
        {
          environment = {
            systemPackages = [ pkgs.adw-gtk3 ];
            etc = {
              "xdg/gtk-3.0/settings.ini".text = ''
                [Settings]
                gtk-theme-name=adw-gtk3-dark
              '';
              "xdg/gtk-4.0/settings.ini".text = ''
                [Settings]
              '';
              "gtk-2.0/gtkrc".text = ''
                gtk-theme-name = "adw-gtk3-dark"
              '';
            };
            sessionVariables.GTK2_RC_FILES = "/etc/gtk-2.0/gtkrc";
          };
          programs.dconf = {
            enable = true;
            profiles.user.databases = [
              {
                settings."org/gnome/desktop/interface" = {
                  color-scheme = "prefer-dark";
                  gtk-theme = "adw-gtk3-dark";
                };
              }
            ];
          };
          services = {
            gvfs.enable = true;
            udisks2.enable = true;
          };
        }
        (lib.mkIf (cfg.hyprland.enable || cfg.niri.enable) {
          services.gnome.gnome-keyring.enable = true;
          security.pam.services.login.enableGnomeKeyring = lib.mkIf cfg.kde.enable (lib.mkForce false);
        })
        (lib.mkIf cfg.gnome.enable {
          services = {
            displayManager.gdm.enable = true;
            desktopManager.gnome.enable = true;
          };
          xdg.portal.extraPortals = [
            pkgs.xdg-desktop-portal-gtk
          ];
        })
      ];
    };
}
