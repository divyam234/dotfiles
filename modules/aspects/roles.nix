{ den, ... }:
{
  den.aspects = {
    base.includes = with den.aspects; [
      common
      iets
      boot-policy
      facter
      security-base
      tailscale
    ];

    workstation.includes = with den.aspects; [
      desktop
      umbriel
      security-workstation
    ];

    server.includes = with den.aspects; [
      development
      fail2ban
      security-server
    ];

    infra-host.includes = with den.aspects; [
      base
      server
      oci-service
      requires-domain
      requires-secrets
      caddy
      cloudflare-dns
    ];
  };
}
