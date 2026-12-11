{ lib, ... }:
let
  stackSize = "2048";
in
{
  services.teldrive.settings.http.address = lib.mkForce "0.0.0.0:8090";

  systemd.globalEnvironment.IETS_MAIN_STACK_MB = stackSize;
  environment.variables.IETS_MAIN_STACK_MB = stackSize;

  virtualisation.quadlet.networks.svc.networkConfig = {
    ipv6 = true;
    subnets = [ "fd89:ca91::/64" ];
  };
}
