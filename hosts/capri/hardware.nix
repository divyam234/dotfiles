{
  lib,
  pkgs,
  ...
}:
let
  kernel = pkgs.callPackage ../../packages/capri/kernel { };
in
{
  boot.kernelPackages = lib.mkForce (pkgs.linuxPackagesFor kernel);

  # The handset uses built-in Qualcomm MMC, eMMC and ext4 drivers.
  boot.initrd = {
    # Touch is built in and requests firmware before the real root is
    # mounted; module dependency discovery cannot include this file for us.
    extraFirmwarePaths = [ "novatek/capri-djn-nt36525b.bin" ];
    # EXT support adds ext2, but Capri only has built-in EXT4_FS=y.
    availableKernelModules.ext2 = lib.mkForce false;
  };

  # The native NixOS root lives in the former Android userdata partition
  # (eMMC mmcblk0p77). U-Boot does not boot from the removable microSD.
  fileSystems."/" = {
    device = "/dev/disk/by-label/NIXOS_EMMC";
    fsType = "ext4";
  };

  # Compiled from the Power-specific DT source, not an Android vendor DTBO.
  hardware.deviceTree = {
    enable = true;
    name = "qcom/sm4250-motorola-capri-power.dtb";
  };
}
