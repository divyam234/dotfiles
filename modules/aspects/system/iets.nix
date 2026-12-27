{ den, ... }:
let
  configText = ''
    build-gc-root = false
  '';
in
{
  den.aspects.iets = {
    nixos =
      { pkgs, ... }:
      {
        nix.package = pkgs.iets-classic;
        environment.systemPackages = [ pkgs.iets ];
        environment.etc."iets/root.toml".text = configText;
        systemd.tmpfiles.rules = [
          "L /root/.config/iets/iets.toml - - - - /etc/iets/root.toml"
        ];
      };

    homeManager =
      { lib, osConfig, ... }:
      {
        nix.package = lib.mkForce osConfig.nix.package;
        xdg.configFile."iets/iets.toml".text = configText;
      };
  };
}
