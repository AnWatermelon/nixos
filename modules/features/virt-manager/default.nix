_: {
  flake.modules.nixos.virt-manager = { pkgs, ... }: {
    programs.virt-manager.enable = true;

    virtualisation = {
      libvirtd = {
        enable = true;
        qemu = {
          swtpm.enable = true;
          vhostUserPackages = [ pkgs.virtiofsd ];
        };
      };
      spiceUSBRedirection.enable = true;
    };

    users.users.maxfh.extraGroups = [ "libvirtd" ];
  };
}
