{ inputs, lib }:
let
  dotfilesLib = import ./default.nix { inherit inputs lib; };

  additionalOverlays = [
    inputs.rust-overlay.overlays.default
    inputs.teldrive.overlays.default
    (final: _prev: dotfilesLib.importPackages final ../packages)
  ];
  overlays = [ inputs.nix-pkgs.overlays.default ] ++ additionalOverlays;
in
{
  inherit dotfilesLib overlays additionalOverlays;
}
