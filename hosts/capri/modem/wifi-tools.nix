{ pkgs }:
let
  # Identical translate.c to the Capri RAMUI Wi-Fi scan success.
  # Rebase only firmware filesystem paths to the runtime staged firmware root.
  tqftpserv = pkgs.tqftpserv.overrideAttrs (old: {
    buildInputs = (old.buildInputs or [ ]) ++ [ pkgs.xz ];
    postPatch = ''
      cp ${./tqftpserv-translate.c} translate.c
      cp ${./xz-decompress.c} xz-decompress.c
      cp ${./xz-decompress.h} xz-decompress.h
      cp ${./zstd-decompress.h} zstd-decompress.h
      substituteInPlace translate.c \
        --replace-fail '/lib/firmware/' '/run/capri-firmware/'
    '';
  });
in
{
  inherit tqftpserv;
}
