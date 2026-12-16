{ den, ... }:
{
  den = {
    schema.host =
      { lib, ... }:
      {
        options.stash = lib.mkOption {
          type = lib.types.submodule {
            options.cacheDir = lib.mkOption {
              type = lib.types.str;
              default = "/var/cache/stash";
              description = "Host directory holding Stash image and rclone caches.";
            };
          };
          default = { };
          description = "Host-specific Stash settings.";
        };
      };

    aspects = {
      stash-serve =
        { host, ... }:
        {
          nixosSecrets = [
            "postgres/user"
            "postgres/password"
            "stash/secret_key"
          ];

          caddyRoutes.stash = {
            host = "stash.${host.domain}";
            access = "tailnet";
            upstreams = [ "stash:8080" ];
          };

          nixos =
            {
              config,
              containers,
              pkgs,
              secrets,
              ...
            }:
            let
              cacheDir = host.stash.cacheDir;
            in
            {
              networking.firewall.interfaces."br-${containers.networkName}".allowedTCPPorts = [ 8090 ];

              virtualisation.quadlet.containers.stash = {
                secretEnvironment = {
                  STASH_DATABASE_URL = "postgres://${secrets.postgres.user}:${secrets.postgres.password}@pgdog:6432/postgres?sslmode=disable";
                  STASH_SECRET_KEY = secrets.stash.secret_key;
                  RCLONE_CONFIG = "postgres://${secrets.postgres.user}:${secrets.postgres.password}@pgdog:6432/postgres?schema=rclone&init_schema=false";
                };
                containerConfig = {
                  image = "ghcr.io/elevatedai/stash:latest";
                  exec = [ "serve" ];
                  networkAliases = [ "stash" ];
                  # Match rclone-webdav VFS settings, plus an explicit size cap.
                  environments = {
                    RCLONE_VFS_CACHE_MODE = "full";
                    RCLONE_VFS_CACHE_MAX_SIZE = "600G";
                    RCLONE_VFS_CACHE_MAX_AGE = "8670h";
                    RCLONE_DIR_CACHE_TIME = "24h";
                    RCLONE_VFS_READ_AHEAD = "384Mi";
                    RCLONE_TELDRIVE_API_HOST = "http://${host.name}.${host.tailscale.dnsSuffix}:8090";
                    RCLONE_POLL_INTERVAL = "1s";
                  };
                  volumes = [
                    "${cacheDir}/images:/home/nonroot/.cache/stash/images"
                    "${cacheDir}/rclone:/home/nonroot/.cache/rclone"
                  ];
                };
                unitConfig = {
                  After = [ config.virtualisation.quadlet.containers.pgdog.ref ];
                  Requires = [ config.virtualisation.quadlet.containers.pgdog.ref ];
                  RequiresMountsFor = [ cacheDir ];
                };
                serviceConfig.ExecStartPre =
                  "${pkgs.coreutils}/bin/install -d -m 0750 -o 1000 -g 100 "
                  + "${cacheDir} ${cacheDir}/images ${cacheDir}/rclone";
              };
            };
        };

      stash-worker =
        { host, user, ... }:
        {
          nixosSecrets = [
            "camofox/api_key"
            "postgres/user"
            "postgres/password"
            "stash/secret_key"
          ];

          nixos =
            {
              config,
              containers,
              pkgs,
              secrets,
              ...
            }:
            let
              downloadsDir = "${config.users.users.${user.userName}.home}/downloads";
              dependencies = [
                config.virtualisation.quadlet.containers.pgdog.ref
                "postgres-provision.service"
                config.virtualisation.quadlet.containers.camofox-browser.ref
              ];
            in
            {
              virtualisation.quadlet.containers.stash-worker = {
                secretEnvironment = {
                  STASH_DATABASE_URL = "postgres://${secrets.postgres.user}:${secrets.postgres.password}@pgdog:6432/postgres?sslmode=disable";
                  STASH_SECRET_KEY = secrets.stash.secret_key;
                  RCLONE_CONFIG = "postgres://${secrets.postgres.user}:${secrets.postgres.password}@pgdog:6432/postgres?schema=rclone&init_schema=false";
                  STASH_CAMOFOX_API_KEY = secrets.camofox.api_key;
                };
                containerConfig = {
                  image = "ghcr.io/elevatedai/stash:latest";
                  exec = [ "worker" ];
                  networkAliases = [ "stash-worker" ];
                  environments = {
                    STASH_CAMOFOX_URL = "http://camofox-browser:9377";
                    STASH_EMBEDDING_URL = "http://${host.name}.${host.tailscale.dnsSuffix}:8081/v1";
                  };
                  volumes = [
                    "${downloadsDir}:/downloads"
                  ];
                };
                unitConfig = {
                  After = dependencies;
                  Requires = dependencies;
                };
                serviceConfig.ExecStartPre =
                  "${pkgs.coreutils}/bin/install -d -m 0750 -o 1000 -g 100 " + downloadsDir;
              };

              networking.firewall.interfaces."br-${containers.networkName}".allowedTCPPorts = [ 8081 ];
            };

          homeManager =
            { lib, pkgs, ... }:
            let
              # Keep the benchmarked weights fixed across llama.cpp updates.
              embeddingModel = pkgs.fetchurl {
                name = "stash-embeddinggemma-Q8_0.gguf";
                url = "https://huggingface.co/ggml-org/embeddinggemma-300M-GGUF/resolve/0f741b5a6585bd53aeb15cd1372c56f2a0f65e12/embeddinggemma-300M-Q8_0.gguf";
                hash = "sha256-tc6dd6P8Szs5zLVkPDZ3eRHMTrRqZpYurfo/X2BJDWM=";
              };
            in
            {
              systemd.user.services.stash-embedding = {
                Unit.Description = "Stash EmbeddingGemma inference server";
                # The system-level Podman bridge may not exist when the user manager starts.
                Unit.StartLimitIntervalSec = 0;
                Service = {
                  Type = "simple";
                  ExecStart = lib.escapeShellArgs [
                    "${pkgs.llama-cpp}/bin/llama-server"
                    "--model"
                    "${embeddingModel}"
                    "--alias"
                    "embeddinggemma"
                    "--host"
                    "0.0.0.0"
                    "--port"
                    "8081"
                    "--embeddings"
                    "--pooling"
                    "mean"
                    "--gpu-layers"
                    "0"
                    "--ctx-size"
                    "32768"
                    "--parallel"
                    "32"
                    "--batch-size"
                    "4096"
                    "--ubatch-size"
                    "4096"
                  ];
                  Restart = "always";
                  RestartSec = "10s";
                  NoNewPrivileges = true;
                };
                Install.WantedBy = [ "default.target" ];
              };
            };
        };
    };
  };
}
