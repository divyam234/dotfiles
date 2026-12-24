{
  self,
  inputs,
  lib,
  den,
  ...
}:
{
  perSystem =
    { pkgs, system, ... }:
    let
      mkInstallerIso = import ../lib/installer-iso.nix { inherit inputs self; };
      netcup = self.nixosConfigurations.netcup.config;
      capri = self.nixosConfigurations.capri.config;
      lemonades = self.nixosConfigurations.lemonades.config;
      homelab = self.nixosConfigurations.homelab.config;
      ideapad = self.nixosConfigurations.ideapad.config;
      laptop = self.nixosConfigurations.laptop.config;
      capriBoot = pkgs.callPackage ../hosts/capri/uboot/build.nix { };
      lemonadesBoot = pkgs.callPackage ../hosts/lemonades/uboot/build.nix { };
      home = laptop.home-manager.users.bhunter;
      contracts = {
        capri = import ../lib/checks/capri.nix { inherit capri lib; };
        cache = import ../lib/checks/cache.nix {
          inherit
            capri
            homelab
            ideapad
            laptop
            lemonades
            netcup
            ;
        };
        containers = import ../lib/checks/containers.nix {
          inherit capri;
          netcupSystem = self.nixosConfigurations.netcup;
          inherit
            homelab
            ideapad
            laptop
            lib
            netcup
            ;
        };
        homelab = import ../lib/checks/homelab.nix { inherit homelab; };
        ideapad = import ../lib/checks/ideapad.nix {
          inherit ideapad;
          pkgs = self.nixosConfigurations.ideapad.pkgs;
        };
        laptop = import ../lib/checks/laptop.nix { inherit home laptop; };
        lemonades = import ../lib/checks/lemonades.nix { inherit lemonades; };
        netcup = import ../lib/checks/netcup.nix { inherit lemonades lib netcup; };
        security = import ../lib/checks/security.nix {
          inherit
            capri
            homelab
            ideapad
            laptop
            lemonades
            netcup
            ;
        };
        secrets = import ../lib/checks/secrets.nix {
          inherit
            capri
            home
            homelab
            ideapad
            laptop
            lemonades
            netcup
            ;
        };
      };
      contractChecks = lib.mapAttrs' (
        name: contract:
        lib.nameValuePair "contract-${name}" (
          assert builtins.addErrorContext "while checking ${name} composition contract" contract;
          pkgs.runCommand "dotfiles-contract-${name}" { } ''
            touch $out
          ''
        )
      ) contracts;
    in
    {
      packages =
        den.lib.nh.denPackages { fromFlake = true; } pkgs
        // {
          dot = pkgs.callPackage ../packages/dot {
            hosts = builtins.attrNames self.nixosConfigurations;
            homes = builtins.attrNames (self.homeConfigurations or { });
          };
        }
        // lib.optionalAttrs (system == "x86_64-linux") {
          nix-cache-proxy = inputs.nix-cache.packages.${system}.default;
          homelab-installer-iso = mkInstallerIso {
            name = "homelab";
            diskoConfig = ../hosts/homelab/disko.nix;
          };
          ideapad-installer-iso = mkInstallerIso {
            name = "ideapad";
            diskoConfig = ../hosts/ideapad/disko.nix;
          };
          laptop-installer-iso = mkInstallerIso {
            name = "laptop";
            diskoConfig = ../hosts/laptop/disko.nix;
          };
        }
        // lib.optionalAttrs (system == "aarch64-linux") {
          capri-kernel = self.nixosConfigurations.capri.config.boot.kernelPackages.kernel;
          capri-rootfs-image = self.nixosConfigurations.capri.config.system.build.rootfsImage;
          capri-uboot = capriBoot.uboot;
          capri-uboot-boot-image = capriBoot.bootImage;
          lemonades-kernel = self.nixosConfigurations.lemonades.config.boot.kernelPackages.kernel;
          lemonades-rootfs-image = lemonades.system.build.rootfsImage;
          lemonades-uboot = lemonadesBoot.uboot;
          lemonades-uboot-boot-image = lemonadesBoot.bootImage;
        };

      formatter = pkgs.writeShellApplication {
        name = "dotfiles-fmt";
        runtimeInputs = with pkgs; [
          git
          nixfmt
        ];
        text = ''
          git ls-files '*.nix' -z \
            | while IFS= read -r -d ''' file; do
                if [ -e "$file" ]; then
                  printf '%s\0' "$file"
                fi
              done \
            | xargs -0 --no-run-if-empty nixfmt
        '';
      };

      devShells.default = pkgs.mkShell {
        packages = with pkgs; [
          age
          deadnix
          disko
          git
          go-task
          home-manager
          just
          nh
          nil
          nix-output-monitor
          nixfmt
          sops
          statix
        ];
      };

      checks = {
        dot = self.packages.${system}.dot.tests.behavior;
        formatter = pkgs.runCommand "dotfiles-format-check" { nativeBuildInputs = [ pkgs.nixfmt ]; } ''
          find ${../.} -name '*.nix' -print0 | xargs -0 nixfmt --check
          touch $out
        '';

        deadnix = pkgs.runCommand "dotfiles-deadnix" { nativeBuildInputs = [ pkgs.deadnix ]; } ''
          deadnix --no-lambda-pattern-names --fail ${../.}
          touch $out
        '';

        statix = pkgs.runCommand "dotfiles-statix" { nativeBuildInputs = [ pkgs.statix ]; } ''
          statix check ${../.}
          touch $out
        '';

        architecture = pkgs.runCommand "dotfiles-den-architecture" { } ''
          test ! -e ${../.}/registry
          test ! -e ${../.}/lib/registry
          test ! -e ${../.}/inventory
          test ! -e ${./core}/dispatch.nix
          test ! -e ${./core}/entities.nix
          test ! -e ${./core}/composition.nix
          ! grep -R --include='*.nix' -E '__scopeHandlers|constantHandler|resolveHost|homeManagerMode|entityLib|mutual-provider|host\.user|den\.aspects\.sops' \
            ${../hosts} ${../lib} ${./aspects} ${./core} ${./entities}
          ! grep -R --include='*.nix' -E 'sopsFile[[:space:]]*=' ${./aspects}
          touch $out
        '';

      }
      // contractChecks
      // lib.optionalAttrs (system == "x86_64-linux") {
        homelab-nixos-eval = self.nixosConfigurations.homelab.config.system.build.toplevel;
        ideapad-nixos-eval = self.nixosConfigurations.ideapad.config.system.build.toplevel;
        laptop-nixos-eval = self.nixosConfigurations.laptop.config.system.build.toplevel;
        laptop-hm-eval = home.home.activationPackage;
      }
      // lib.optionalAttrs (system == "aarch64-linux") {
        netcup-nixos-eval = self.nixosConfigurations.netcup.config.system.build.toplevel;
        capri-nixos-eval = self.nixosConfigurations.capri.config.system.build.toplevel;
        lemonades-nixos-eval = self.nixosConfigurations.lemonades.config.system.build.toplevel;
      };
    };
}
