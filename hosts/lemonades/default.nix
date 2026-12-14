{ den, ... }:
{
  den.aspects.lemonades = { host, ... }: {
    includes = [
      den.aspects.base
      den.aspects.home-manager-policy
      den.aspects.phone
      den.aspects.desktop-common
      den.aspects.security-workstation
      den.aspects.oci-base
      den.aspects.container-network
      den.aspects.rclone-webdav
      den.aspects.teldrive-native
      den.aspects.postgres-replica
      den.aspects.pgdog-replica
      den.aspects.caddy
      den.aspects.cloudflare-dns
    ];

    caddyRoutes.media = {
      host = "media.${host.domain}";
      access = "tailnet";
      upstreams = [ "host.containers.internal:${toString host.rcloneWebdav.port}" ];
    };

    nixos = { containers, ... }: {
      imports = [
        ./hardware.nix
        ./storage.nix
        ./firmware.nix
        ./audio.nix
        ./power-profiles.nix
        ./desktop.nix
      ];

      system.stateVersion = "26.05";
      zramSwap.algorithm = "lz4";
      users.users.bhunter.linger = true;

      systemd.services.teldrive = {
        after = [ "pgdog.service" ];
        wants = [ "pgdog.service" ];
      };

      networking.nftables.tables.container-ingress = {
        family = "inet";
        content = ''
          chain forward {
            type filter hook forward priority -10; policy accept;

            iifname != "tailscale0" oifname "br-${containers.networkName}" ct status dnat tcp dport { 80, 443 } accept
            iifname != "tailscale0" oifname "br-${containers.networkName}" ct status dnat udp dport 443 accept
            iifname != "tailscale0" oifname "br-${containers.networkName}" ct status dnat drop
          }

          chain input {
            type filter hook input priority -10; policy accept;
            iifname != { "lo", "br-${containers.networkName}" } tcp dport ${toString host.rcloneWebdav.port} drop
          }
        '';
      };
    };
  };
}
