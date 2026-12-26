# Intel CNVi PCIe Bluetooth (btintel_pcie) can wedge after a failed reset and
# then never ack the D2 transition, so its suspend callback returns -EBUSY and
# every s2idle attempt is aborted. Unload the driver for the duration of sleep
# and load it again on resume, so a stuck controller can't block suspend.
{
  flake.modules.nixos.btintel-suspend =
    { pkgs, ... }:
    {
      systemd.services.btintel-suspend = {
        description = "Unload btintel_pcie across system sleep";
        before = [ "sleep.target" ];
        wantedBy = [ "sleep.target" ];
        unitConfig.StopWhenUnneeded = true;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "-${pkgs.kmod}/bin/modprobe -r btintel_pcie";
          ExecStop = "${pkgs.kmod}/bin/modprobe btintel_pcie";
          TimeoutStartSec = 10;
        };
      };
    };
}
