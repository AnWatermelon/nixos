{
  flake.modules.nixos.steam =
    { pkgs, ... }:
    {
      programs = {
        steam = {
          enable = true;
          package = pkgs.steamWithMillennium;
          remotePlay.openFirewall = true;
          dedicatedServer.openFirewall = true;
          localNetworkGameTransfers.openFirewall = true;
        };
        gamescope.enable = true;
      };
      systemd.user.tmpfiles.rules = [
        "L %h/.steam/steam - - - - %h/.local/share/Steam"
      ];
      environment.systemPackages = with pkgs; [
        mangohud
      ];
    };
}
