{ den, ... }:
{
  den.aspects.adguard = { user, ... }: {
    nixos =
      {
        config,
        containers,
        ...
      }:
      {
        virtualisation.quadlet.containers.adguard-cli = {
          dependsOn = [ config.virtualisation.quadlet.containers.gluetun.ref ];
          ensureDirs = [
            {
              path = "${containers.dataRoot}/adguard-cli";
              owner = user.userName;
            }
          ];
          containerConfig = {
            image = "ghcr.io/tgdrive/adguard-cli";
            networks = [ "container:gluetun" ];
            addCapabilities = [ "NET_ADMIN" ];
            exec = [
              "adguard-cli"
              "start"
              "--no-fork"
            ];
            volumes = [ "${containers.dataRoot}/adguard-cli:/root/.local/share/adguard-cli" ];
          };
          serviceConfig = {
            MemoryMax = "512M";
            CPUQuota = "50%";
          };
        };
      };
  };
}
