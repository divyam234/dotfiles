/**
  Recovery-streamable root filesystem image for the Qualcomm phones.

  The GNU tar archive contains one raw ext4 image, not a partition table.
  GNU format supports large files without PAX headers; do not use sparse
  archive extensions because recovery's Toybox tar must extract the image.
*/
{
  config,
  pkgs,
  partitionBytes ? null,
  volumeLabel,
}:
let
  imageName = "rootfs.ext4";
  image = pkgs.callPackage (pkgs.path + "/nixos/lib/make-ext4-fs.nix") {
    storePaths = [ config.system.build.toplevel ];
    compressImage = false;
    inherit volumeLabel;
    populateImageCommands = ''
      mkdir -p ./files/boot
      ${config.boot.loader.generic-extlinux-compatible.populateCmd} \
        -g 0 -c ${config.system.build.toplevel} -d ./files/boot
    '';
  };
in
image.overrideAttrs (old: {
  name = "rootfs-gnu.tar.gz";
  nativeBuildInputs = old.nativeBuildInputs ++ [
    pkgs.gnutar
    pkgs.pigz
    pkgs.gzip
  ];
  # Keep the upstream filesystem creation and resize logic, but redirect its
  # raw output to the build directory. Fail on upstream changes rather than
  # accidentally writing an uncompressed image to the final output path.
  buildCommand =
    assert pkgs.lib.hasPrefix "img=$out\n" old.buildCommand;
    ''
      set -euo pipefail
      img=${imageName}
    ''
    + pkgs.lib.removePrefix "img=$out\n" old.buildCommand
    + ''
      bytes=$(stat -c %s "$img")
      ${pkgs.lib.optionalString (partitionBytes != null) ''
        if (( bytes > ${toString partitionBytes} )); then
          echo "Image exceeds the verified userdata partition size" >&2
          exit 1
        fi
      ''}
      echo "rootfs image: $bytes bytes (limit: ${
        if partitionBytes == null then "unknown" else toString partitionBytes
      })"

      tar --format=gnu --owner=0 --group=0 --numeric-owner --mtime=@1 \
        -cf - "$img" | pigz -n -p "$NIX_BUILD_CORES" > "$out"

      rawHash=$(sha256sum "$img" | cut -d ' ' -f1)
      archiveHash=$(tar -xzOf "$out" "$img" | sha256sum | cut -d ' ' -f1)
      test "$rawHash" = "$archiveHash"
      echo "Verified $img: $rawHash ($bytes bytes)"
    '';
})
