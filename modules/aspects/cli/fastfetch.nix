{ den, ... }:
{
  den.aspects.fastfetch = {
    homeManager = { pkgs, ... }: {
      programs.fastfetch = {
        enable = true;
        package =
          if pkgs.stdenv.hostPlatform.isAarch64 then
            pkgs.fastfetch.override {
              fastfetch-unwrapped = pkgs.fastfetch-unwrapped.override { zfs = null; };
              zfsSupport = false;
            }
          else
            pkgs.fastfetch;
      };
    };
  };
}
