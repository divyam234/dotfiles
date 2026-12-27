{ den, ... }:
{
  den.aspects.container-network = {
    nixos =
      { containers, pkgs, ... }:
      let
        inherit (containers) networkName;
      in
      {
        virtualisation.quadlet.networks.${networkName} = {
          networkConfig = {
            name = networkName;
            driver = "bridge";
            interfaceName = "br-${networkName}";
            ipv6 = true;
            subnets = [
              "10.89.0.0/24"
              "fd89:ca91::/64"
            ];
          };
          serviceConfig.ExecStop = "-${pkgs.podman}/bin/podman network rm ${networkName}";
        };

        networking.firewall.interfaces."br-${networkName}".allowedUDPPorts = [ 53 ];
      };
  };
}
