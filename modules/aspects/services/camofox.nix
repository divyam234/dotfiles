{ den, ... }:
{
  den.aspects.camofox = { host, ... }: {
    nixosSecrets = [ "camofox/api_key" ];

    caddyRoutes.camofox = {
      host = "browse.${host.domain}";
      access = "tailnet";
      upstreams = [ "camofox-browser:6080" ];
      extraConfig = ''
        # Require the exact desktop origin for both upgrades and extended CONNECT.
        @badWebSocket expression `({http.request.header.Upgrade} != "" || {http.request.method} == "CONNECT") && {http.request.header.Origin} != "https://browse.${host.domain}"`
        respond @badWebSocket 403

        redir / /vnc.html?autoconnect=true 302
      '';
    };

    nixos =
      {
        containers,
        secrets,
        ...
      }:
      let
        stateDir = "${containers.dataRoot}/camofox";
      in
      {
        virtualisation.quadlet.containers.camofox-browser = {
          secretEnvironment.MCP_CAMOUFOX_API_KEY = secrets.camofox.api_key;
          ensureDirs = [
            {
              path = stateDir;
              owner = "1000";
              group = "1000";
              mode = "0700";
            }
          ];
          containerConfig = {
            image = "ghcr.io/tgdrive/camofox-browser:latest";
            healthCmd = "none";
            environments = {
              MCP_CAMOUFOX_HOST = "0.0.0.0";
              MCP_CAMOUFOX_PORT = "9377";
              MCP_CAMOUFOX_DESKTOP_HOME = "/state/desktop";
              CAMOFOX_NOVNC_PORT = "6080";
              # The bundled fontconfig references fonts relative to the browser's
              # working directory. Use the container's installed fonts instead.
              FONTCONFIG_PATH = "/etc/fonts";
              FONTCONFIG_FILE = "/etc/fonts/fonts.conf";
            };
            publishPorts = [ "9377:9377" ];
            volumes = [ "${stateDir}:/state" ];
            podmanArgs = [ "--shm-size=1g" ];
          };
          serviceConfig = {
            MemoryMax = "4G";
            CPUQuota = "200%";
          };
        };

        networking.firewall.interfaces."br-${containers.networkName}".allowedTCPPorts = [ 9377 ];
        networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 9377 ];
      };
  };
}
