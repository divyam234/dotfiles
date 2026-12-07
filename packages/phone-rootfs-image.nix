/**
  Root filesystem image for the Qualcomm phones.

  The image grows the ext4 filesystem inside the existing userdata partition;
  it never contains or rewrites a partition table. `partitionBytes` is the
  verified size of that partition and is enforced when known.
*/
{
  config,
  pkgs,
  partitionBytes ? null,
  volumeLabel,
}:
let
  image = pkgs.callPackage (pkgs.path + "/nixos/lib/make-ext4-fs.nix") {
    storePaths = [ config.system.build.toplevel ];
    compressImage = true;
    inherit volumeLabel;
    populateImageCommands = ''
      mkdir -p ./files/boot
      ${config.boot.loader.generic-extlinux-compatible.populateCmd} \
        -g 0 -c ${config.system.build.toplevel} -d ./files/boot
    '';
  };
in
image.overrideAttrs (old: {
  name = "${volumeLabel}.ext4.zst";
  buildCommand = old.buildCommand + ''
    # The upstream builder retains $img as the uncompressed filesystem.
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
  '';
})
