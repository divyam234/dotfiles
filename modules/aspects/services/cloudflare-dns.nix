{ den, ... }:
{
  den.schema.host =
    { config, lib, ... }:
    let
      addressTarget =
        enabledByDefault:
        lib.types.submodule {
          options = {
            enable = lib.mkOption {
              type = lib.types.bool;
              default = enabledByDefault;
              description = "Whether to publish this address family.";
            };
            source = lib.mkOption {
              type = lib.types.enum [
                "static"
                "local"
                "external"
              ];
              default = "external";
              description = "Whether the address is declared or discovered at runtime.";
            };
            address = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Address used when source is static.";
            };
          };
        };
      staticTargetValid = target: target.source != "static" || target.address != null;
    in
    {
      options.dns = lib.mkOption {
        type = lib.types.submodule {
          options = {
            publicTarget = {
              ipv4 = lib.mkOption {
                type = addressTarget true;
                default = { };
                description = "Public IPv4 DNS target.";
              };
              ipv6 = lib.mkOption {
                type = addressTarget false;
                default = { };
                description = "Public IPv6 DNS target.";
              };
            };
            refreshInterval = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              example = "15m";
              description = "Periodic DNS reconciliation interval, or null for boot and configuration changes only.";
            };
          };
        };
        default = { };
        description = "Host-specific DNS publication settings.";
      };

      config.assertions = [
        {
          assertion = staticTargetValid config.dns.publicTarget.ipv4;
          message = "Static public IPv4 DNS requires an address.";
        }
        {
          assertion = staticTargetValid config.dns.publicTarget.ipv6;
          message = "Static public IPv6 DNS requires an address.";
        }
      ];
    };

  den.aspects.cloudflare-dns = {
    nixosSecrets = [ "cloudflare/api_token" ];

    nixos =
      {
        caddyRoutes,
        config,
        host,
        lib,
        pkgs,
        secrets,
        ...
      }:
      let
        routes = lib.foldl' lib.recursiveUpdate { } caddyRoutes;
        enabledRoutes = lib.filterAttrs (_: route: route.enable or true) routes;
        routeList = lib.mapAttrsToList (_: route: route) enabledRoutes;
        publicRoutes = lib.filter (route: route.access == "public") routeList;
        tailnetRoutes = lib.filter (route: route.access == "tailnet") routeList;
        owner = "managed-by=nixos-dns:${host.name}";
        publicTarget = host.dns.publicTarget;
        mkPublicRecords =
          route:
          lib.optional publicTarget.ipv4.enable {
            name = route.host;
            proxied = route.proxied or false;
            type = "A";
            target = "public-ipv4";
          }
          ++ lib.optional publicTarget.ipv6.enable {
            name = route.host;
            proxied = route.proxied or false;
            type = "AAAA";
            target = "public-ipv6";
          };
        mkTailnetRecord = route: {
          name = route.host;
          proxied = false;
          type = "A";
          target = "tailscale-ipv4";
        };
        manifest = builtins.toFile "cloudflare-dns-manifest.json" (
          builtins.toJSON {
            zone = host.domain;
            ttl = 300;
            inherit owner;
            inherit publicTarget;
            records = lib.concatMap mkPublicRecords publicRoutes ++ map mkTailnetRecord tailnetRoutes;
          }
        );
        hasTailnetRoutes = tailnetRoutes != [ ];
        dnsSync = pkgs.writeShellApplication {
          name = "cloudflare-dns-sync";
          runtimeInputs = [
            pkgs.curl
            pkgs.coreutils
            pkgs.iproute2
            pkgs.jq
            pkgs.tailscale
          ];
          text = builtins.readFile ./cloudflare-dns-sync.sh;
        };
      in
      {
        assertions = [
          {
            assertion = lib.all (route: lib.hasSuffix ".${host.domain}" route.host) routeList;
            message = "Cloudflare DNS routes must be subdomains of ${host.domain}.";
          }
        ];

        environment.etc."cloudflare-dns/manifest.json".source = manifest;

        sops.templates."cloudflare-dns.env" = secrets.mkTemplate {
          name = "cloudflare-dns.env";
          path = "/run/secrets/cloudflare-dns.env";
          mode = "0400";
          content = ''
            CLOUDFLARE_API_TOKEN=${secrets.cloudflare.api_token}
          '';
        };

        systemd.services.cloudflare-dns-sync = {
          description = "Reconcile route DNS records with Cloudflare";
          after = [
            "network-online.target"
          ]
          ++ lib.optional hasTailnetRoutes "tailscale-autoconnect.service";
          wants = [
            "network-online.target"
          ]
          ++ lib.optional hasTailnetRoutes "tailscale-autoconnect.service";
          wantedBy = [ "multi-user.target" ];
          restartTriggers = [ manifest ];
          serviceConfig = {
            Type = "oneshot";
            Restart = "on-failure";
            RestartSec = "30s";
            EnvironmentFile = config.sops.templates."cloudflare-dns.env".path;
            ExecStart = "${lib.getExe dnsSync} ${manifest}";
          };
        };

        systemd.timers.cloudflare-dns-sync = lib.mkIf (host.dns.refreshInterval != null) {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "5m";
            OnUnitActiveSec = host.dns.refreshInterval;
            Persistent = true;
          };
        };
      };
  };
}
