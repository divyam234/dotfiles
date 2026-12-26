{ inputs, lib }:
let
  dotfilesLib = import ./default.nix { inherit inputs lib; };

  additionalOverlays = [
    inputs.rust-overlay.overlays.default
    inputs.teldrive.overlays.default
    (_final: prev: {
      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
        (_pythonFinal: pythonPrev: {
          hid-parser = pythonPrev.hid-parser.overridePythonAttrs (old: {
            # Relax the outdated build-backend cap; keep package tests enabled.
            postPatch = (old.postPatch or "") + ''
              substituteInPlace pyproject.toml \
                --replace-fail 'flit_core >=3.2,<4' 'flit_core >=3.2'
            '';
          });
        })
      ];
    })
    (final: _prev: dotfilesLib.importPackages final ../packages)
  ];
  overlays = [ inputs.nix-pkgs.overlays.default ] ++ additionalOverlays;
in
{
  inherit dotfilesLib overlays additionalOverlays;
}
