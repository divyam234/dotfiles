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
              description = "Host directory holding Stash rclone cache.";
            };
            options.imageCacheDir = lib.mkOption {
              type = lib.types.str;
              default = "/var/cache/stash/images";
              description = "Host directory holding Stash resized image cache (defaults to root storage).";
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
              secrets,
              ...
            }:
            let
              cacheDir = host.stash.cacheDir;
              imageCacheDir = host.stash.imageCacheDir;
            in
            {
              virtualisation.quadlet.containers.stash = {
                secretEnvironment = {
                  STASH_DATABASE_URL = "postgres://${secrets.postgres.user}:${secrets.postgres.password}@pgdog:6432/postgres?sslmode=disable";
                  STASH_SECRET_KEY = secrets.stash.secret_key;
                  RCLONE_CONFIG = "postgres://${secrets.postgres.user}:${secrets.postgres.password}@pgdog:6432/postgres?schema=rclone&init_schema=false";
                };
                dependsOn = [
                  config.virtualisation.quadlet.containers.pgdog.ref
                  config.virtualisation.quadlet.containers.teldrive.ref
                ];
                ensureDirs =
                  map
                    (path: {
                      inherit path;
                      owner = "1000";
                      group = "100";
                    })
                    [
                      cacheDir
                      "${cacheDir}/rclone"
                      imageCacheDir
                    ];
                containerConfig = {
                  image = "ghcr.io/elevatedai/stash:latest";
                  exec = [ "serve" ];
                  # Bound the VFS cache size while retaining long-lived entries.
                  environments = {
                    RCLONE_VFS_CACHE_MODE = "full";
                    RCLONE_VFS_CACHE_MAX_SIZE = "600G";
                    RCLONE_VFS_CACHE_MAX_AGE = "8670h";
                    RCLONE_DIR_CACHE_TIME = "24h";
                    RCLONE_VFS_READ_AHEAD = "384Mi";
                    RCLONE_TELDRIVE_API_HOST =
                      if host.teldrive.useGluetunNetwork then "http://gluetun:8080" else "http://teldrive:8080";
                    RCLONE_POLL_INTERVAL = "1s";
                  };
                  volumes = [
                    "${imageCacheDir}:/home/nonroot/.cache/stash/images"
                    "${cacheDir}/rclone:/home/nonroot/.cache/rclone"
                  ];
                };
                unitConfig.RequiresMountsFor = [ cacheDir ];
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
              secrets,
              ...
            }:
            let
              downloadsDir = "${config.users.users.${user.userName}.home}/downloads";
            in
            {
              virtualisation.quadlet.containers.stash-worker = {
                secretEnvironment = {
                  STASH_DATABASE_URL = "postgres://${secrets.postgres.user}:${secrets.postgres.password}@pgdog:6432/postgres?sslmode=disable";
                  STASH_SECRET_KEY = secrets.stash.secret_key;
                  RCLONE_CONFIG = "postgres://${secrets.postgres.user}:${secrets.postgres.password}@pgdog:6432/postgres?schema=rclone&init_schema=false";
                  STASH_CAMOFOX_API_KEY = secrets.camofox.api_key;
                };
                dependsOn = [
                  config.virtualisation.quadlet.containers.pgdog.ref
                  "postgres-provision.service"
                  config.virtualisation.quadlet.containers.camofox-browser.ref
                ];
                ensureDirs = [
                  {
                    path = downloadsDir;
                    owner = "1000";
                    group = "100";
                  }
                ];
                containerConfig = {
                  image = "ghcr.io/elevatedai/stash:latest";
                  exec = [ "worker" ];
                  environments = {
                    STASH_CAMOFOX_URL = "http://camofox-browser:9377";
                    STASH_EMBEDDING_URL = "http://${host.tailscale.fqdn}:8081/v1";
                    RCLONE_TELDRIVE_API_HOST = "http://teldrive:8080";
                  };
                  volumes = [
                    "${downloadsDir}:/downloads"
                  ];
                };
              };

              networking.firewall.interfaces."br-${containers.networkName}".allowedTCPPorts = [ 8081 ];
            };

          homeManager =
            { lib, pkgs, ... }:
            let
              # Keep the benchmarked weights fixed across llama.cpp updates.
              embeddingModel = pkgs.fetchurl {
                name = "stash-embeddinggemma-2-Q8_0.gguf";
                url = "https://huggingface.co/ggml-org/embeddinggemma-2-GGUF/resolve/6ea3e3a309d12a4779cfda98b8c19800d2d5da71/embeddinggemma-2-Q8_0.gguf";
                hash = "sha256-IYisHeykt33/79YDwndqnXbZ107AGEE5KYLruECwkTU=";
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
