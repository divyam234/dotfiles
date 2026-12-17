{ den, ... }:
{
  den.aspects.gproxy = { host, ... }: {
    nixosSecrets = [
      "postgres/user"
      "postgres/password"
      "gproxy/admin_password"
      "gproxy/master_key"
    ];

    caddyRoutes = {
      gproxy = {
        host = "gproxy.${host.domain}";
        access = "tailnet";
        upstreams = [ "gproxy:8787" ];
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
        virtualisation.quadlet.containers.gproxy = {
          secretEnvironment = {
            GPROXY_DSN = "postgres://${secrets.postgres.user}:${secrets.postgres.password}@pgdog:6432/postgres?application_name=gproxy&options=-c%20search_path%3Dgproxy";
            GPROXY_ADMIN_PASSWORD = secrets.gproxy.admin_password;
            GPROXY_MASTER_KEY = secrets.gproxy.master_key;
          };
          dependsOn = [
            config.virtualisation.quadlet.containers.pgdog.ref
            "postgres-provision.service"
          ];
          ensureDirs = [
            {
              path = "${containers.dataRoot}/gproxy";
              owner = "1000";
              group = "100";
            }
          ];
          containerConfig = {
            image = "ghcr.io/tgdrive/gproxy";
            environments = {
              GPROXY_HOST = "0.0.0.0";
              GPROXY_PORT = "8787";
              GPROXY_DATA_DIR = "/var/lib/gproxy";
              GPROXY_PERSISTENCE = "postgres";
            };
            volumes = [ "${containers.dataRoot}/gproxy:/var/lib/gproxy" ];
          };
          serviceConfig = {
            MemoryMax = "512M";
            CPUQuota = "100%";
          };
        };
      };
  };
}
