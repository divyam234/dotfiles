{ den, ... }:
{
  den.aspects.fastfetch = {
    homeManager = { pkgs, ... }: {
      programs.fastfetch = {
        enable = true;
        # Fastfetch's optional ZFS dependency is incompatible with the pinned
        # Nixpkgs package set on both architectures.
        package = pkgs.fastfetch.override {
          fastfetch-unwrapped = pkgs.fastfetch-unwrapped.override { zfs = null; };
          zfsSupport = false;
        };
      };
    };
  };
}
