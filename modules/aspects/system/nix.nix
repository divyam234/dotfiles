{
  den,
  inputs,
  ...
}:
{
  den.aspects.nix = { user, ... }: {
    nixos =
      { ... }:
      {
        imports = [ inputs.nix-cache.nixosModules.default ];
        services.nix-cache.enable = true;

        programs.nix-ld.enable = true;

        time.timeZone = "Asia/Calcutta";
        i18n.defaultLocale = "en_US.UTF-8";
        services.timesyncd = {
          enable = true;
          # Use numeric IP NTP servers so time sync works even when strict DNSOverTLS
          # fails TLS certificate validation due to a stale/reset clock.
          servers = [
            "162.159.200.123" # time.cloudflare.com
            "162.159.200.1" # time.cloudflare.com
            "216.239.35.0" # time.google.com
            "216.239.35.4" # time.google.com
          ];
        };

        nix = {
          channel.enable = false;
          registry.nixpkgs.flake = inputs.nixpkgs;
          settings = {
            nix-path = [ "nixpkgs=flake:nixpkgs" ];
            experimental-features = [
              "nix-command"
              "flakes"
            ];
            trusted-users = [
              "@wheel"
              user.userName
            ];
            warn-dirty = false;
            use-xdg-base-directories = true;
          };
          gc = {
            automatic = true;
            dates = "weekly";
            options = "--delete-older-than 14d";
          };
          optimise = {
            automatic = true;
            dates = [ "weekly" ];
          };
        };
      };
  };
}
