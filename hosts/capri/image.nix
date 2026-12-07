{
  config,
  pkgs,
  ...
}:
{
  system.build.rootfsImage = pkgs.callPackage ../../packages/phone-rootfs-image.nix {
    inherit config;
    # Verified internal userdata partition: 98007007 sectors of 512 bytes.
    partitionBytes = 98007007 * 512;
    volumeLabel = "NIXOS_EMMC";
  };
}
