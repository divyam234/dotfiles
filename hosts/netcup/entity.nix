_: {
  den.hosts.aarch64-linux.netcup = {
    secretsFile = ./secrets.yaml;
    dns.publicTarget.ipv4.source = "local";
    tailscale.exitNode = true;
    postgres.replicationPeerHost = "lemonades.tail69fe7a.ts.net";
    users.bhunter = { };
  };
}
