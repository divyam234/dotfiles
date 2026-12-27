{ den, ... }:
{
  den.aspects.luciole.homeManager = { lib, ... }: {
    stylix.targets.luciole.enable = true;
    programs.luciole = {
      enable = true;
      settings.browser.color_scheme = lib.mkDefault "auto";
    };
  };
}
