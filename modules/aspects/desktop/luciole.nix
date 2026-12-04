{ den, inputs, ... }:
{
  flake-file.inputs.luciole = {
    url = "github:noctalia-dev/luciole";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  den.aspects.luciole.homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      colors = config.lib.stylix.colors.withHashtag;
    in
    {
      imports = [ inputs.luciole.homeModules.default ];
      programs.luciole = {
        enable = true;
        settings.browser.color_scheme = lib.mkDefault "auto";
      };

      xdg.configFile."luciole/colors.toml".source =
        (pkgs.formats.toml { }).generate "luciole-stylix-colors.toml"
          {
            colors = {
              primary = colors.base0D;
              on_primary = colors.base00;
              primary_container = colors.base02;
              on_primary_container = colors.base0D;
              secondary = colors.base0C;
              on_secondary = colors.base00;
              secondary_container = colors.base02;
              on_secondary_container = colors.base0C;
              tertiary = colors.base0E;
              on_tertiary = colors.base00;
              tertiary_container = colors.base02;
              on_tertiary_container = colors.base0E;
              error = colors.base08;
              on_error = colors.base00;
              error_container = colors.base02;
              on_error_container = colors.base08;
              surface = colors.base00;
              surface_container_low = colors.base01;
              surface_container = colors.base01;
              surface_container_high = colors.base02;
              surface_container_highest = colors.base03;
              on_surface = colors.base05;
              on_surface_variant = colors.base04;
              outline_variant = colors.base03;
              hover = colors.base02;
              on_hover = colors.base05;
              shadow = "#000000";
              scrim = "#000000";
            };
          };
    };
}
