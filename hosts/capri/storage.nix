{
  config,
  pkgs,
  ...
}:
let
  volumeLabel = "NIXOS_EMMC";
in
{
  # NixOS lives in the former Android userdata partition (eMMC mmcblk0p77).
  # U-Boot does not boot from the removable microSD.
  fileSystems."/" = {
    device = "/dev/disk/by-label/${volumeLabel}";
    fsType = "ext4";
  };

  system.build.rootfsImage = pkgs.callPackage ../../packages/phone-rootfs-image.nix {
    inherit config volumeLabel;
    # Verified internal userdata partition: 98007007 sectors of 512 bytes.
    partitionBytes = 98007007 * 512;
  };
}
