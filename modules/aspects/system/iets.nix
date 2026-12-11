{ den, ... }:
{
  den.aspects.iets = {
    nixos =
      { pkgs, ... }:
      {
        nix.package = pkgs.iets-classic;
        environment.systemPackages = [ pkgs.iets ];
      };

    homeManager =
      { lib, osConfig, ... }:
      {
        nix.package = lib.mkForce osConfig.nix.package;
      };
  };
}
