{ den, ... }:
{
  den.aspects.vaultwarden = { user, host, ... }: {
    nixosSecrets = [
      "vaultwarden/admin_token"
      "postgres/user"
      "postgres/password"
    ];

    caddyRoutes = {
      vaultwarden = {
        host = "vault.${host.domain}";
        access = "public";
        proxied = true;
        upstreams = [ "vaultwarden:80" ];
        encode = false;
        cacheStatic = false;
        extraConfig = ''
          request_body {
            max_size 128MB
          }
        '';
      };
    };

    nixos =
      {
        config,
        containers,
        secrets,
        ...
      }:
      {
        virtualisation.quadlet.containers.vaultwarden = {
          secretEnvironment = {
            ADMIN_TOKEN = secrets.vaultwarden.admin_token;
            DATABASE_URL = "postgres://${secrets.postgres.user}:${secrets.postgres.password}@postgres/postgres?application_name=bitwarden&options=-c%20search_path%3Dbitwarden";
          };
          dependsOn = [ config.virtualisation.quadlet.containers.postgres.ref ];
          ensureDirs = [
            {
              path = "${containers.dataRoot}/vaultwarden";
              owner = user.userName;
            }
          ];
          containerConfig = {
            image = "docker.io/vaultwarden/server:latest-alpine";
            environments.DOMAIN = "https://vault.${host.domain}";
            volumes = [ "${containers.dataRoot}/vaultwarden:/data" ];
          };
          serviceConfig = {
            MemoryMax = "512M";
            CPUQuota = "100%";
          };
        };
      };
  };
}
