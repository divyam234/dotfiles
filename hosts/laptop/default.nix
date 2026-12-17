{ den, ... }:
{
  den.aspects.laptop = {
    includes = with den.aspects; [
      base
      workstation
      btrfs
      oci-base
    ];

    nixos = {
      imports = [
        ./graphics.nix
        ./networking.nix
        ./disko.nix
        ./msi-ec/kmod.nix
      ];
      facter.reportPath = ./facter.json;

      # Initialize the hardware clock before timesyncd restores the saved system time.
      boot.initrd.kernelModules = [ "rtc_cmos" ];

      hardware.i2c.enable = true;
      fileSystems."/mnt/drive" = {
        device = "/dev/disk/by-id/ata-ST1000LM048-2E7172_WL18LWDC-part1";
        fsType = "ext4";
        options = [
          "nofail"
          "x-systemd.automount"
          "x-gvfs-show"
          "noatime"
        ];
      };
    };

    homeManager = { pkgs, ... }: {
      home.packages = [ pkgs.mcontrolcenter ];
    };
  };

}
