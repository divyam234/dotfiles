{ den, ... }:
{
  den.aspects.lemonades = {
    includes = with den.aspects; [
      base
      phone
      desktop
      security-workstation
      oci-base
      teldrive-native
      postgres-replica
      pgdog-replica
      stash-serve
      caddy
      cloudflare-dns
    ];

    nixos = { containers, ... }: {
      imports = [
        ./hardware.nix
        ./storage.nix
        ./firmware.nix
        ./audio.nix
        ./power-profiles.nix
        ./desktop.nix
      ];

      zramSwap.algorithm = "lz4";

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
        '';
      };
    };
  };
}
