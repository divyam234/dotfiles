{ den, ... }:
{
  den.aspects.netcup = {
    includes = with den.aspects; [
      infra-host

      adguard
      agy
      camofox
      codeforge
      forgejo
      gateauth
      gluetun
      gost
      gproxy
      openchamber
      pgdog
      postgres
      redis
      restic
      siyuan
      stash-worker
      streamweave
      teldrive
      tern-remote
      vaultwarden
    ];

    nixos =
      { ... }:
      {
        imports = [
          ./disko.nix
          ./networking.nix
        ];
        boot = {
          kernelParams = [ "console=ttyS0" ];
          loader = {
            grub.efiInstallAsRemovable = true;
            efi.canTouchEfiVariables = false;
          };
        };
        facter.reportPath = ./facter.json;
        services.qemuGuest.enable = true;
      };
  };
}
