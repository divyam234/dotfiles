{ den, ... }:
{
  den.aspects.gost.nixos =
    { config, pkgs, ... }:
    let
      gluetun = config.virtualisation.quadlet.containers.gluetun.ref;
      gostConfig = pkgs.writeText "gost.yaml" ''
        services:
          - name: stash-http
            addr: ":3128"
            handler:
              type: http
            listener:
              type: tcp

          - name: adguard-socks
            addr: ":1080"
            handler:
              type: tcp
            listener:
              type: tcp
            forwarder:
              nodes:
                - name: adguard-socks
                  addr: 127.0.0.1:1081

          - name: adguard-http
            addr: ":3129"
            handler:
              type: tcp
            listener:
              type: tcp
            forwarder:
              nodes:
                - name: adguard-http
                  addr: 127.0.0.1:13129
      '';
    in
    {
      virtualisation.quadlet.containers.gost = {
        containerConfig = {
          image = "docker.io/gogost/gost:latest";
          networks = [ "container:gluetun" ];
          environments.GOST_LOGGER_LEVEL = "error";
          volumes = [ "${gostConfig}:/etc/gost/gost.yaml:ro" ];
        };
        unitConfig = {
          After = [ gluetun ];
          Requires = [ gluetun ];
          PartOf = [ gluetun ];
        };
      };
    };
}
