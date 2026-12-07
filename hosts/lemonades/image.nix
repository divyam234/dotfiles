{
  config,
  pkgs,
  ...
}:
let
  # /dev/block/sda24 on UFS LUN 0, read from the device as
  # 226221784 sectors of 512 bytes. The image is checked against this size.
  userdataBytes = 226221784 * 512;
in
{
  system.build.rootfsImage = pkgs.callPackage ../../packages/phone-rootfs-image.nix {
    inherit config;
    partitionBytes = userdataBytes;
    volumeLabel = "NIXOS_LEMONADES";
  };
}
