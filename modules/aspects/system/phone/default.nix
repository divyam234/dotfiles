{
  den,
  ...
}:
{
  # Shared platform settings for the Qualcomm handsets.
  #
  # The devices boot NixOS through U-Boot and extlinux, so /boot lives on the
  # root filesystem: no EFI partition and no Android GPT changes. The root
  # filesystem grows inside the existing userdata partition and never
  # rewrites/extends the partition table.
  den.aspects.phone.includes = [
    den.aspects.phone-console
    den.aspects.phone-usb
  ];

  den.aspects.phone.nixos =
    { config, lib, ... }:
    {
      boot = {
        loader = {
          grub.enable = lib.mkForce false;
          systemd-boot.enable = lib.mkForce false;
          generic-extlinux-compatible = {
            enable = true;
            configurationLimit = 5;
          };
          efi.canTouchEfiVariables = false;
        };
        # Handset kernels are built with their drivers built in.
        initrd = {
          includeDefaultModules = false;
          systemd.tpm2.enable = false;
        };
        growPartition = false;
      };

      hardware.bluetooth = {
        enable = true;
        powerOnBoot = true;
      };
      zramSwap.enable = true;

      fileSystems."/".autoResize = true;

      # Follow NixOS's image initialization convention. Keep the marker until
      # both the store database and the initial system profile are established.
      systemd.services.register-nix-paths = {
        description = "Register initial Nix store paths";
        unitConfig = {
          DefaultDependencies = false;
          ConditionPathExists = "/nix-path-registration";
        };
        wantedBy = [ "sysinit.target" ];
        before = [
          "sysinit.target"
          "shutdown.target"
          "nix-daemon.socket"
          "nix-daemon.service"
        ];
        after = [ "local-fs.target" ];
        conflicts = [ "shutdown.target" ];
        restartIfChanged = false;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          ${config.nix.package.out}/bin/nix-store --load-db < /nix-path-registration
          touch /etc/NIXOS
          ${config.nix.package.out}/bin/nix-env -p /nix/var/nix/profiles/system --set /run/current-system
          rm /nix-path-registration
        '';
      };
    };
}
