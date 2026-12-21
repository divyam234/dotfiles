{ den, ... }:
{
  den.schema.host =
    { lib, ... }:
    {
      options.teldrive = {
        image = lib.mkOption {
          type = lib.types.str;
          default = "ghcr.io/tgdrive/teldrive:dev";
          description = "Teldrive container image.";
        };
        runWorkers = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Run Teldrive background job workers.";
        };
        reverseProxy = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Expose Teldrive through its tailnet Caddy route.";
        };
        useGluetunNetwork = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Share the gluetun container's network namespace for all Teldrive traffic.";
        };
      };
    };

  den.aspects.teldrive = { host, ... }: {
    nixosSecrets = [
      "postgres/user"
      "postgres/password"
      "teldrive/signing_key"
      "teldrive/data_key"
      "teldrive/encryption_key"
    ];

    caddyRoutes =
      if host.teldrive.reverseProxy then
        {
          teldrive = {
            host = "teldrive.${host.domain}";
            access = "tailnet";
            upstreams = [ "teldrive:8080" ];
          };
        }
      else
        { };

    nixos =
      {
        config,
        lib,
        secrets,
        ...
      }:
      let
        useGluetunNetwork = host.teldrive.useGluetunNetwork;
        gluetun = config.virtualisation.quadlet.containers.gluetun.ref;
        # Containers sharing gluetun's namespace do not get podman's internal DNS,
        # so reach the published pgdog port through the svc bridge gateway.
        databaseHost = if useGluetunNetwork then "10.89.0.1" else "pgdog";
      in
      {
        virtualisation.quadlet.containers.teldrive = {
          secretEnvironment = {
            TELDRIVE_DATABASE_URL = "postgres://${secrets.postgres.user}:${secrets.postgres.password}@${databaseHost}:6432/postgres";
            TELDRIVE_SECURITY_SIGNING_KEY = secrets.teldrive.signing_key;
            TELDRIVE_SECURITY_DATA_KEY = secrets.teldrive.data_key;
            TELDRIVE_ENCRYPTION_KEYS = "1:${secrets.teldrive.encryption_key}";
          };
          dependsOn = [
            config.virtualisation.quadlet.containers.pgdog.ref
          ]
          ++ lib.optionals useGluetunNetwork [ gluetun ];
          unitConfig = lib.optionalAttrs useGluetunNetwork {
            PartOf = [ gluetun ];
          };
          containerConfig = {
            image = host.teldrive.image;
            environments = {
              TELDRIVE_HTTP_ADDRESS = "0.0.0.0:8080";
              TELDRIVE_ENCRYPTION_ACTIVE_KEY_VERSION = "1";
              TELDRIVE_JOBS_RUN_WORKERS = if host.teldrive.runWorkers then "true" else "false";
              TELDRIVE_DATABASE_AUTO_MIGRATE_LEGACY = "false";
              TELDRIVE_TELEGRAM_DOWNLOAD_BOTS = "4";
              TELDRIVE_TELEGRAM_DOWNLOAD_CLIENT_POOL = "true";
              TELDRIVE_TELEGRAM_DOWNLOAD_READ_BUFFERS = "32";
              TELDRIVE_TELEGRAM_DOWNLOAD_READ_PARALLEL = "2";
              TELDRIVE_TELEGRAM_RATE_LIMIT = "false";
              TELDRIVE_TELEGRAM_MAX_RETRIES = "30";
              TELDRIVE_SECURITY_ACCESS_TOKEN_TTL = "24h";
              TELDRIVE_SECURITY_REFRESH_TOKEN_TTL = "8760h";
              TELDRIVE_LOGGING_LOG_FORMAT = "text";
            };
          }
          // lib.optionalAttrs useGluetunNetwork {
            networks = [ "container:gluetun" ];
          };
          serviceConfig = {
            MemoryMax = "2G";
            CPUQuota = "200%";
          };
        };
      };
  };
}
