{ inputs, lib, ... }:
{
  # Packages pinned to nixpkgs-stable.
  flake.modules.nixos.stable =
    { config, ... }:
    {
      nixpkgs.overlays = [
        (
          final: _prev:
          let
            stable = inputs.nixpkgs-stable.legacyPackages.${final.stdenv.hostPlatform.system};
            glibcVersion = pkgs: lib.versions.majorMinor pkgs.glibc.version;

            needsStableMesa =
              (config.my.hardware.gpu.vendor or null) != "nvidia"
              && lib.versionOlder (glibcVersion stable) (glibcVersion final);

            graphical =
              pkg:
              if !needsStableMesa then
                pkg
              else
                final.symlinkJoin {
                  inherit (pkg) name meta;
                  paths = [ pkg ];
                  nativeBuildInputs = [ final.makeWrapper ];
                  postBuild = ''
                    for bin in ${pkg}/bin/*; do
                      out_bin="$out/bin/$(basename "$bin")"
                      rm "$out_bin"
                      makeWrapper "$bin" "$out_bin" \
                        --set __EGL_VENDOR_LIBRARY_FILENAMES ${stable.mesa}/share/glvnd/egl_vendor.d/50_mesa.json \
                        --set LIBGL_DRIVERS_PATH ${stable.mesa}/lib/dri \
                        --set GBM_BACKENDS_PATH ${stable.mesa}/lib/gbm \
                        --prefix LD_LIBRARY_PATH : ${stable.mesa}/lib
                    done

                    for desktop in ${pkg}/share/applications/*.desktop; do
                      [ -e "$desktop" ] || continue
                      out_desktop="$out/share/applications/$(basename "$desktop")"
                      rm "$out_desktop"
                      sed "s|${pkg}/bin/|$out/bin/|g" "$desktop" > "$out_desktop"
                    done
                  '';
                };
          in
          {
            # gnustep-base fails to configure on unstable (Dec 2026).
            inherit (stable) unar;

            prusa-slicer = graphical stable.prusa-slicer;
            onlyoffice-desktopeditors = graphical stable.onlyoffice-desktopeditors;
          }
        )
      ];
    };
}
