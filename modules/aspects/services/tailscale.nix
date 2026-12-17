{ den, ... }:
{
  den.schema.host =
    { config, lib, ... }:
    let
      hostConfig = config;
    in
    {
      options.tailscale = lib.mkOption {
        type = lib.types.submodule (
          { config, ... }:
          {
            options = {
              autoconnect = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = "Authenticate automatically using the configured SOPS OAuth client secret.";
              };
              exitNode = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Advertise this host as a Tailscale exit node.";
              };
              dnsSuffix = lib.mkOption {
                type = lib.types.str;
                default = "tail69fe7a.ts.net";
                description = "MagicDNS suffix of this tailnet; a host's full MagicDNS name is <host>.${"$"}{dnsSuffix}. Short names are shadowed by the /etc/hosts self-entry inside containers.";
              };
              fqdn = lib.mkOption {
                type = lib.types.str;
                readOnly = true;
                default = "${hostConfig.name}.${config.dnsSuffix}";
                description = "Full MagicDNS hostname for this host on the tailnet.";
              };
            };
          }
        );
        default = { };
        description = "Host-specific Tailscale settings.";
      };
    };

  den.aspects.tailscale = {
    nixosSecrets = [ "tailscale/oauth_client_secret" ];

    nixos =
      {
        config,
        host,
        lib,
        pkgs,
        secrets,
        ...
      }:
      let
        cfg = {
          enable = true;
          package = pkgs.tailscale;
          ssh = true;
          hostname = config.networking.hostName or null;
          exitNode = false;
          advertiseRoutes = [ ];
          acceptRoutes = false;
          advertiseTags = [ "tag:nixos" ];
          acceptRisk = null;
          authSecret = secrets.tailscale.oauth_client_secret;
          ephemeral = false;
          preauthorized = true;
        }
        // (host.tailscale or { });
        authSecretPath = cfg.authSecret.path;
        boolString = value: if value then "true" else "false";
        joinComma = lib.concatStringsSep ",";
        upArgs =
          lib.optionals cfg.ssh [ "--ssh" ]
          ++ lib.optionals (cfg.hostname != null && cfg.hostname != "") [ "--hostname=${cfg.hostname}" ]
          ++ lib.optionals cfg.exitNode [ "--advertise-exit-node" ]
          ++ lib.optionals cfg.acceptRoutes [ "--accept-routes" ]
          ++ lib.optionals (cfg.advertiseRoutes != [ ]) [
            "--advertise-routes=${joinComma cfg.advertiseRoutes}"
          ]
          ++ lib.optionals (cfg.advertiseTags != [ ]) [ "--advertise-tags=${joinComma cfg.advertiseTags}" ]
          ++ lib.optionals (cfg.acceptRisk != null) [ "--accept-risk=${cfg.acceptRisk}" ];
        upArgsText = lib.concatMapStringsSep " " lib.escapeShellArg upArgs;
      in
      {
        config = lib.mkIf cfg.enable {
          assertions = [
            {
              assertion = !cfg.autoconnect || builtins.pathExists secrets.commonSopsFile;
              message = "Host ${host.name} enables Tailscale autoconnect but ${toString secrets.commonSopsFile} does not exist.";
            }
          ];

          services.tailscale = {
            enable = true;
            inherit (cfg) package;
            useRoutingFeatures = "server";
          };

          networking.firewall = {
            checkReversePath = "loose";
            trustedInterfaces = [ "tailscale0" ];
            allowedUDPPorts = [ 41641 ];
          };

          systemd.services.tailscale-autoconnect = lib.mkIf cfg.autoconnect {
            description = "Automatic connection to Tailscale";
            after = [
              "network-online.target"
              "tailscaled.service"
            ];
            wants = [
              "network-online.target"
              "tailscaled.service"
            ];
            wantedBy = [ "multi-user.target" ];
            unitConfig.StartLimitIntervalSec = 0;
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              Restart = "on-failure";
              RestartSec = "30s";
            };
            script = ''
              if ${cfg.package}/bin/tailscale status --json | ${pkgs.jq}/bin/jq -e '.BackendState == "Running"' >/dev/null; then
                exit 0
              fi

              secret="$(${pkgs.coreutils}/bin/tr -d '[:space:]' < '${authSecretPath}')"

              ${cfg.package}/bin/tailscale up \
                --auth-key="$secret?ephemeral=${boolString cfg.ephemeral}&preauthorized=${boolString cfg.preauthorized}" \
                ${upArgsText}
            '';
          };
        };
      };
  };
}
