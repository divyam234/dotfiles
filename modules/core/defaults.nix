{
  inputs,
  lib,
  den,
  ...
}:
let
  dotBootstrap = import ../../lib/bootstrap.nix { inherit inputs lib; };
  inherit (dotBootstrap) dotfilesLib;
  packagePolicy = import ../../lib/package-policy.nix { inherit inputs lib; };
in
{
  flake-file.inputs = {
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    quadlet-nix.url = "github:SEIAROTg/quadlet-nix";
    nix-pkgs = {
      url = "github:divyam234/nix-pkgs";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    teldrive = {
      url = "github:tgdrive/teldrive";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-cache = {
      url = "github:divyam234/nix-cache";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  imports = [ ./schema.nix ];

  den = {
    quirks = {
      caddyLayer4Routes.description = "Caddy layer4 route snippets emitted by service aspects.";
      caddyRoutes.description = "Caddy virtual host routes emitted by service aspects.";
      homeSecrets.description = "Secret contract paths required by Home Manager aspects.";
      nixosSecrets.description = "Secret contract paths required by NixOS aspects.";
    };

    schema = {
      host.includes = [
        den.batteries.user-aspects
        den.aspects.home-manager-policy
      ];

      user = {
        includes = [
          den.aspects.users
        ];

        config.classes = lib.mkDefault [ "homeManager" ];
      };
    };

    default = {
      includes = [
        den.batteries.define-user
        den.batteries.hostname
        den.batteries.inputs'
        den.batteries.self'
      ];
      homeManager =
        {
          config,
          homeSecrets,
          osConfig ? null,
          pkgs,
          ...
        }@args:
        let
          host = args.host or null;
          secrets = dotfilesLib.secrets.for { inherit config host; };
          useGlobalPkgs = osConfig != null && (osConfig.home-manager.useGlobalPkgs or false);
        in
        {
          imports = [
            inputs.sops-nix.homeManagerModules.sops
            inputs.nix-pkgs.homeManagerModules.luciole
            inputs.nix-pkgs.homeManagerModules.umbriel
          ];
          home.stateVersion = "26.05";
          home.packages = [ pkgs.sops ];
          _module.args.secrets = secrets;
          sops.age.keyFile = "${config.xdg.configHome}/sops/age/keys.txt";
          sops.secrets = secrets.declare (secrets.select homeSecrets);
        }
        // lib.optionalAttrs (!useGlobalPkgs) {
          nixpkgs = packagePolicy // {
            overlays = lib.mkAfter dotBootstrap.overlays;
          };
        };
      nixos =
        {
          config,
          host,
          nixosSecrets,
          ...
        }:
        let
          containers = {
            dataRoot = "/var/lib/oci-services";
            networkName = "svc";
            secretDir = "/run/secrets/container-env";
          };
          secrets = dotfilesLib.secrets.for { inherit config host; };
        in
        {
          imports = [
            inputs.sops-nix.nixosModules.sops
            inputs.disko.nixosModules.disko
            inputs.quadlet-nix.nixosModules.quadlet
          ];

          config = {
            _module.args = {
              inherit containers secrets;
              dotfiles = dotfilesLib;
            };
            networking.nftables.enable = true;
            sops = {
              defaultSopsFormat = "yaml";
              age.keyFile = "/var/lib/sops-nix/key.txt";
            };
            sops.secrets = secrets.declare (secrets.select nixosSecrets);
            nixpkgs = packagePolicy;
            system.stateVersion = lib.mkDefault "26.05";
          };
        };
    };
  };
}
