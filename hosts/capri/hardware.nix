{
  lib,
  pkgs,
  ...
}:
let
  kernel = pkgs.callPackage ./kernel/build.nix { };
in
{
  boot.kernelPackages = lib.mkForce (pkgs.linuxPackagesFor kernel);

  # The handset uses built-in Qualcomm MMC, eMMC and ext4 drivers.
  boot.initrd = {
    # EXT support adds ext2, but Capri only has built-in EXT4_FS=y.
    availableKernelModules.ext2 = lib.mkForce false;
  };

  # Compiled from the Power-specific DT source, not an Android vendor DTBO.
  hardware.deviceTree = {
    enable = true;
    name = "qcom/sm4250-motorola-capri-power.dtb";
  };
}
