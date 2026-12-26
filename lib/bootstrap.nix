{ inputs, lib }:
let
  dotfilesLib = import ./default.nix { inherit inputs lib; };

  additionalOverlays = [
    inputs.rust-overlay.overlays.default
    inputs.teldrive.overlays.default
    (_final: prev: {
      # Only the device rules are needed, not Solaar's Python/GTK application.
      logitech-udev-rules = prev.runCommand "logitech-udev-rules" { } ''
        install -Dm444 -t "$out/etc/udev/rules.d" ${prev.solaar.src}/rules.d-uinput/*.rules
      '';
    })
    (final: _prev: dotfilesLib.importPackages final ../packages)
  ];
  overlays = [ inputs.nix-pkgs.overlays.default ] ++ additionalOverlays;
in
{
  inherit dotfilesLib overlays additionalOverlays;
}
