{ den, ... }:
{
  den.aspects.stash = { host, user, ... }: {
    nixosSecrets = [
      "camofox/api_key"
      "postgres/user"
      "postgres/password"
      "stash/secret_key"
    ];

    postgresSchemas.stash = { };

    caddyRoutes.stash = {
      host = "stash.${host.domain}";
      access = "tailnet";
      upstreams = [ "stash:8080" ];
    };

    nixos =
      {
        config,
        containers,
        lib,
        pkgs,
        secrets,
        ...
      }:
      let
        quadlet = config.virtualisation.quadlet;
        downloadsDir = "${config.users.users.${user.userName}.home}/downloads";
        cacheDir = "/var/cache/stash";
        mkStash =
          command:
          let
            dependencies = [
              quadlet.containers.pgdog.ref
              "postgres-provision.service"
            ]
            ++ lib.optionals (command == "worker") [ quadlet.containers.camofox-browser.ref ];
          in
          {
            secretEnvironment = {
              STASH_DATABASE_URL = "postgres://${secrets.postgres.user}:${secrets.postgres.password}@pgdog:6432/postgres?sslmode=disable";
              STASH_SECRET_KEY = secrets.stash.secret_key;
              RCLONE_CONFIG = "postgres://${secrets.postgres.user}:${secrets.postgres.password}@pgdog:6432/postgres?schema=rclone&init_schema=false";
            }
            // lib.optionalAttrs (command == "worker") {
              STASH_CAMOFOX_API_KEY = secrets.camofox.api_key;
            };
            containerConfig = {
              image = "ghcr.io/elevatedai/stash:latest";
              exec = [ command ];
              networkAliases = [ (if command == "serve" then "stash" else "stash-worker") ];
              environments =
                lib.optionalAttrs (command == "serve") {
                  RCLONE_VFS_CACHE_MODE = "full";
                  RCLONE_VFS_CACHE_MAX_AGE = "8670h";
                  RCLONE_VFS_CACHE_MAX_SIZE = "50G";
                  RCLONE_POLL_INTERVAL = "1s";
                }
                // lib.optionalAttrs (command == "worker") {
                  STASH_CAMOFOX_URL = "http://camofox-browser:9377";
                  STASH_EMBEDDING_URL = "http://host.containers.internal:8081/v1";
                };
              volumes =
                if command == "serve" then
                  [
                    "${cacheDir}/images:/home/nonroot/.cache/stash/images"
                    "${cacheDir}/rclone/${command}:/home/nonroot/.cache/rclone"
                  ]
                else
                  [
                    "${downloadsDir}:/downloads"
                  ];
            };
            unitConfig = {
              After = dependencies;
              Requires = dependencies;
            };
            serviceConfig = {
              ExecStartPre =
                "${pkgs.coreutils}/bin/install -d -m 0750 -o 1000 -g 100 "
                + (if command == "serve" then "${cacheDir}/images ${cacheDir}/rclone/${command}" else downloadsDir);
            };
          };
      in
      {
        virtualisation.quadlet.containers = {
          stash = mkStash "serve";
          stash-worker = mkStash "worker";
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
              "10.89.0.1"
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
}
