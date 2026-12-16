{ den, ... }:
{
  den.aspects = {
    base.includes = [
      den.aspects.common
      den.aspects.iets
      den.aspects.boot-policy
      den.aspects.facter
      den.aspects.security-base
      den.aspects.tailscale
    ];

    workstation.includes = [
      den.aspects.desktop
      den.aspects.umbriel
      den.aspects.security-workstation
    ];

    server.includes = [
      den.aspects.development
      den.aspects.fail2ban
      den.aspects.security-server
    ];

    infra-host.includes = [
      den.aspects.base
      den.aspects.server
      den.aspects.home-manager-policy
      den.aspects.oci-service
      den.aspects.requires-domain
      den.aspects.requires-secrets
      den.aspects.caddy
      den.aspects.cloudflare-dns
    ];
  };
}
