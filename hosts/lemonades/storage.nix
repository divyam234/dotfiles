{
  config,
  pkgs,
  ...
}:
let
  # /dev/block/sda24 on UFS LUN 0, read from the device as
  # 226221784 sectors of 512 bytes. The image is checked against this size.
  userdataBytes = 226221784 * 512;
  volumeLabel = "NIXOS_LEMONADES";
in
{
  # Native NixOS root in the former Android userdata partition.
  fileSystems."/" = {
    device = "/dev/disk/by-label/${volumeLabel}";
    fsType = "ext4";
  };

  fileSystems."/mnt/drive" = {
    device = "/dev/disk/by-uuid/ac2e4981-1234-40a9-80d0-f473eb1488ef";
    fsType = "ext4";
    options = [
      "nofail"
      "x-systemd.automount"
      "x-gvfs-show"
      "noatime"
    ];
  };

  # Let bhunter create/rename top-level entries on the drive (stash caches);
  # non-recursive, mountpoint itself only.
  systemd.tmpfiles.rules = [
    "d /mnt/drive 0755 bhunter users -"
  ];

  system.build.rootfsImage = pkgs.callPackage ../../packages/phone-rootfs-image.nix {
    inherit config volumeLabel;
    partitionBytes = userdataBytes;
  };
}
