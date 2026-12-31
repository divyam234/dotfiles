{ den, ... }:
{
  den.schema.host =
    { lib, ... }:
    {
      options.gluetun = lib.mkOption {
        type = lib.types.submodule {
          options.serverCountries = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Comma-separated Gluetun SERVER_COUNTRIES value; overrides SERVER_HOSTNAMES when set.";
          };
        };
        default = { };
        description = "Host-specific Gluetun VPN settings.";
      };
    };

  den.aspects.gluetun = { host, user, ... }: {
    nixosSecrets = [ "nordvpn/private_key" ];

    nixos =
      {
        containers,
        secrets,
        ...
      }:
      {
        virtualisation.quadlet.containers.gluetun = {
          secretEnvironment.WIREGUARD_PRIVATE_KEY = secrets.nordvpn.private_key;
          ensureDirs = [
            {
              path = "${containers.dataRoot}/gluetun";
              owner = user.userName;
            }
          ];
          containerConfig = {
            image = "docker.io/qmcgaw/gluetun";
            environments = {
              VPN_SERVICE_PROVIDER = "nordvpn";
              VPN_TYPE = "wireguard";
              FIREWALL_INPUT_PORTS = "3128,8080";
              # 100.64.0.0/10: tailnet; 10.89.0.0/24: local svc bridge for containers sharing this namespace.
              FIREWALL_OUTBOUND_SUBNETS = "100.64.0.0/10,10.89.0.0/24";
            }
            // (
              if host.gluetun.serverCountries != null then
                { SERVER_COUNTRIES = host.gluetun.serverCountries; }
              else
                { SERVER_HOSTNAMES = "nl1259.nordvpn.com,nl1300.nordvpn.com"; }
            );
            addCapabilities = [ "NET_ADMIN" ];
            devices = [ "/dev/net/tun:/dev/net/tun" ];
            sysctl = {
              "net.ipv4.conf.all.src_valid_mark" = "1";
              "net.ipv6.conf.all.disable_ipv6" = "1";
            };
            publishPorts = [
              "3128:3128"
              "3129:3129"
              "1081:1081"
            ];
            volumes = [ "${containers.dataRoot}/gluetun:/gluetun" ];
          };
        };
      };
  };
}
