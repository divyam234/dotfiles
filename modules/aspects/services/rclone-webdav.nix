{ den, inputs, ... }:
{
  den.schema.host =
    { lib, ... }:
    {
      options.rcloneWebdav = lib.mkOption {
        type = lib.types.submodule {
          options = {
            remote = lib.mkOption {
              type = lib.types.str;
              default = "drive:";
              description = "Rclone remote served over WebDAV.";
            };
            port = lib.mkOption {
              type = lib.types.port;
              default = 9000;
              description = "Port the WebDAV server listens on.";
            };
            cacheDir = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Directory rclone uses for VFS caching; defaults to rclone-webdav under the user's XDG cache directory.";
            };
            teldriveApiHost = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Host of the teldrive API the WebDAV server serves; unset leaves the upstream remote untouched.";
            };
          };
        };
        default = { };
        description = "Host-specific rclone WebDAV settings.";
      };
    };

  den.aspects.rclone-webdav = { host, ... }: {
    homeSecrets = [
      "postgres/user"
      "postgres/password"
    ];

    nixos =
      { containers, ... }:
      {
        networking.firewall.interfaces."br-${containers.networkName}".allowedTCPPorts = [
          host.rcloneWebdav.port
        ];
      };

    homeManager =
      {
        config,
        lib,
        secrets,
        ...
      }:
      let
        cfg = host.rcloneWebdav;
        rcloneEnv = "${config.xdg.configHome}/rclone/rclone-webdav.env";
        endpoint = "${host.postgres.proxyHost}:6432/postgres?schema=rclone&init_schema=false";
      in
      {
        imports = [ inputs.nix-pkgs.homeManagerModules.rclone ];

        sops.templates."rclone-webdav.env" = secrets.mkTemplate {
          name = "rclone-webdav.env";
          path = rcloneEnv;
          mode = "0400";
          content = ''
            RCLONE_CONFIG=postgres://${secrets.postgres.user}:${secrets.postgres.password}@${endpoint}
          '';
        };

        programs.rclone.enable = true;

        services.rclone.serve.webdav = {
          enable = true;
          protocol = "webdav";
          inherit (cfg) remote;
          environmentFile = rcloneEnv;
          settings = {
            addr = [ "0.0.0.0:${toString cfg.port}" ];
            cache-dir = if cfg.cacheDir == null then "${config.xdg.cacheHome}/rclone-webdav" else cfg.cacheDir;
            vfs-cache-mode = "full";
            vfs-cache-max-age = "8670h";
            dir-cache-time = "24h";
            fast-list = true;
            allow-origin = "*";
            poll-interval = "1s";
            vfs-read-ahead = "384Mi";
          }
          // lib.optionalAttrs (cfg.teldriveApiHost != null) {
            teldrive-api-host = cfg.teldriveApiHost;
          };
        };
      };
  };
}
