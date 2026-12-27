{ den, ... }:
{
  den.aspects.codeforge = { host, ... }: {
    homeSecrets = [
      "codeforge/token"
      "codeforge/gemini_client_id"
      "codeforge/gemini_client_secret"
      "codeforge/gemini_redirect_uri"
    ];

    caddyRoutes = {
      codeforge = {
        host = "codeforge.${host.domain}";
        access = "public";
        proxied = true;
        upstreams = [ "${host.tailscale.fqdn}:18473" ];
      };
    };

    homeManager =
      {
        config,
        pkgs,
        secrets,
        ...
      }:
      let
        codeforgeEnv = "${config.xdg.configHome}/codeforge/codeforge.env";
        workspaceRoot = "${config.home.homeDirectory}/repos/github";
      in
      {
        sops.templates."codeforge.env" = secrets.mkTemplate {
          name = "codeforge.env";
          path = codeforgeEnv;
          mode = "0400";
          content = ''
            CODEFORGE_API_KEY=${secrets.codeforge.token}
            CODEFORGE_GEMINI_CLIENT_ID=${secrets.codeforge.gemini_client_id}
            CODEFORGE_GEMINI_CLIENT_SECRET=${secrets.codeforge.gemini_client_secret}
            CODEFORGE_GEMINI_REDIRECT_URI=${secrets.codeforge.gemini_redirect_uri}
          '';
        };

        systemd.user.services.codeforge = {
          Unit.Description = "CodeForge Server";
          Service = {
            Type = "simple";
            EnvironmentFile = codeforgeEnv;
            Environment = [
              "CODEFORGE_WORKSPACE_ROOT=${workspaceRoot}"
              "CODEFORGE_HTTP_ADDRESS=:18473"
              "CODEFORGE_COMMAND_POLICY=unrestricted"
              "CODEFORGE_ALLOW_FULL_ACCESS=true"
              "CODEFORGE_FOREGROUND_YIELD_MS=10000"
              "CODEFORGE_PUBLIC_URL=https://codeforge.${host.domain}"
            ];
            ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p ${workspaceRoot}";
            ExecStart = "${pkgs.codeforge}/bin/codeforge";
            Restart = "always";
            RestartSec = "10s";
          };
          Install.WantedBy = [ "default.target" ];
        };
      };

    nixos =
      { containers, ... }:
      {
        networking.firewall.interfaces."br-${containers.networkName}".allowedTCPPorts = [
          18473
        ];
      };
  };
}
