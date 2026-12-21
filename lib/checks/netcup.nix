{
  lemonades,
  lib,
  netcup,
}:
let
  hostName = netcup.networking.hostName;
  caddyfile = netcup.environment.etc."caddy/Caddyfile".text;
  dnsManifest = builtins.fromJSON (
    builtins.readFile netcup.environment.etc."cloudflare-dns/manifest.json".source
  );
  domain = dnsManifest.zone;
  browseHost = "browse.${domain}";
  browseSite = lib.findFirst (site: lib.hasInfix "\n${browseHost} {\n" "\n${site}") "" (
    lib.splitString "\n  }\n}\n" caddyfile
  );
  camofox = netcup.virtualisation.quadlet.containers.camofox-browser.containerConfig;
  userName = builtins.head (builtins.attrNames netcup.home-manager.users);
  userHome = netcup.home-manager.users.${userName};
  containerIngress = netcup.networking.nftables.tables.container-ingress.content;
  primary = netcup.virtualisation.quadlet.containers.postgres;
  replica = lemonades.virtualisation.quadlet.containers.postgres-replica;
  stashServe = lemonades.virtualisation.quadlet.containers.stash;
  stashWorker = netcup.virtualisation.quadlet.containers.stash-worker;
  lemonadesCaddyfile = lemonades.environment.etc."caddy/Caddyfile".text;
  lemonadesDnsManifest = builtins.fromJSON (
    builtins.readFile lemonades.environment.etc."cloudflare-dns/manifest.json".source
  );
  lemonadesHome = lemonades.home-manager.users.${userName};
  lemonadesRclone = lib.findFirst (
    pkg: (pkg.pname or pkg.name) == "rclone"
  ) (throw "lemonades is missing rclone package") lemonadesHome.home.packages;
  primaryHba = netcup.environment.etc."postgresql/primary-hba.conf";
  readPgdogConfig =
    host:
    builtins.readFile (
      builtins.head (
        lib.splitString ":" (
          builtins.head host.virtualisation.quadlet.containers.pgdog.containerConfig.volumes
        )
      )
    );
  pgdogConfig = readPgdogConfig lemonades;
in
assert lib.hasInfix ''host = "netcup.tail69fe7a.ts.net"'' pgdogConfig;
assert lib.hasInfix ''role = "replica"'' pgdogConfig;
assert lib.hasInfix ''host = "postgres-replica"'' pgdogConfig;
assert lib.hasInfix ''read_write_split = "include_primary_if_replica_banned"'' pgdogConfig;
assert lib.hasInfix "write_function_list = [" pgdogConfig;
assert lib.hasInfix ''"pg_notify"'' pgdogConfig;
assert !(lib.hasInfix "write_function_list" (readPgdogConfig netcup));
assert lib.all
  (
    host:
    let
      proxyConfig = readPgdogConfig host;
    in
    host.virtualisation.quadlet.containers.pgdog.containerConfig.image == "ghcr.io/tgdrive/pgdog"
    && lib.hasInfix ''pooler_mode = "transaction"'' proxyConfig
    && lib.hasInfix "pub_sub_channel_size = 4096" proxyConfig
  )
  [
    netcup
    lemonades
  ];
assert builtins.hasAttr userName netcup.home-manager.users;
assert userHome.programs.rclone.enable;
assert lemonadesHome.programs.rclone.enable;
assert userHome.programs.rclone.remotes == { };
assert lemonadesHome.programs.rclone.remotes == { };
assert builtins.hasAttr hostName netcup.services.restic.backups;
assert !(builtins.hasAttr "opencode/tui.json" userHome.xdg.configFile);
assert builtins.hasAttr "opencode/cli.json" userHome.xdg.configFile;
assert builtins.hasAttr "opencode/themes/stylix.json" userHome.xdg.configFile;
assert builtins.hasAttr "opencode" userHome.systemd.user.services;
assert builtins.hasAttr "openchamber" userHome.systemd.user.services;
assert
  userHome.systemd.user.services.openchamber.Service.EnvironmentFile == [
    "%h/.config/opencode/opencode.env"
    "%h/.config/opencode/opencode-server.env"
  ];
assert
  userHome.systemd.user.services.opencode.Service.EnvironmentFile
  == userHome.systemd.user.services.openchamber.Service.EnvironmentFile;
assert builtins.elem "OPENCHAMBER_LAN_URL=https://ai.${domain}"
  userHome.systemd.user.services.openchamber.Service.Environment;
assert builtins.hasAttr "opencode.env" userHome.sops.templates;
assert builtins.hasAttr "opencode-server.env" userHome.sops.templates;
assert !(builtins.hasAttr "codeforge" netcup.systemd.services);
assert builtins.hasAttr "codeforge" userHome.systemd.user.services;
assert !(userHome.systemd.user.services.codeforge.Service ? NoNewPrivileges);
assert builtins.hasAttr "codeforge.env" userHome.sops.templates;
assert
  userHome.systemd.user.services.codeforge.Service.EnvironmentFile
  == "${userHome.xdg.configHome}/codeforge/codeforge.env";
assert !(builtins.hasAttr "imgresize" netcup.virtualisation.quadlet.containers);
assert !(builtins.hasAttr "mtproxy" netcup.virtualisation.quadlet.containers);
assert
  netcup.virtualisation.quadlet.containers.gateauth.containerConfig.environments.SEED_DEFAULT_APPLICATION
  == "false";
assert builtins.elem "/var/cache/caddy:/var/cache/caddy"
  netcup.virtualisation.quadlet.containers.caddy.containerConfig.volumes;
assert builtins.elem 53 netcup.networking.firewall.interfaces."br-svc".allowedUDPPorts;
assert netcup.networking.nftables.enable;
assert
  netcup.virtualisation.quadlet.containers.gluetun.containerConfig.publishPorts == [
    "3128:3128"
    "3129:3129"
    "1081:1081"
  ];
assert
  netcup.virtualisation.quadlet.containers.pgdog.containerConfig.publishPorts == [ "6432:6432" ];
assert !(lib.hasInfix "HTTPPROXY=" netcup.sops.templates."gluetun.env".content);
assert !(lib.hasInfix "HTTPPROXY_LISTENING_ADDRESS=" netcup.sops.templates."gluetun.env".content);
assert
  netcup.virtualisation.quadlet.containers.gluetun.containerConfig.environments.FIREWALL_INPUT_PORTS
  == "3128,8080";
assert primary.containerConfig.publishPorts == [ "5432:5432" ];
assert builtins.elem "max_slot_wal_keep_size=2GB" primary.containerConfig.exec;
assert builtins.elem "hba_file=/etc/postgresql/primary-hba.conf" primary.containerConfig.exec;
assert builtins.elem "${primaryHba.source}:/etc/postgresql/primary-hba.conf:ro"
  primary.containerConfig.volumes;
assert lib.hasInfix "host replication replicator 10.89.0.1/32 scram-sha-256" primaryHba.text;
assert lib.hasInfix "host replication replicator all reject" primaryHba.text;
assert lib.hasInfix "host all replicator all reject" primaryHba.text;
assert lib.hasInfix "host all all all scram-sha-256" primaryHba.text;
assert replica.containerConfig.image == primary.containerConfig.image;
assert replica.containerConfig.publishPorts == [ "5432:5432" ];
assert
  replica.containerConfig.environments.POSTGRES_PRIMARY_HOST == "${hostName}.tail69fe7a.ts.net";
assert builtins.elem "/var/lib/oci-services/postgres:/var/lib/postgresql"
  replica.containerConfig.volumes;
assert replica.secretEnvironment ? POSTGRES_REPLICATION_PASSWORD;
assert lemonades.sops.secrets ? "postgres/replication_password";
assert !(lemonades.systemd.services ? postgres-provision);
assert !(lemonades.virtualisation.quadlet.containers ? postgres);
assert builtins.hasAttr "gluetun" lemonades.virtualisation.quadlet.containers;
assert
  lemonades.virtualisation.quadlet.containers.gluetun.containerConfig.environments.SERVER_COUNTRIES
  == "India";
assert
  lemonades.virtualisation.quadlet.containers.gluetun.containerConfig.environments.FIREWALL_INPUT_PORTS
  == "3128,8080";
assert
  lemonades.virtualisation.quadlet.containers.gluetun.containerConfig.environments.FIREWALL_OUTBOUND_SUBNETS
  == "100.64.0.0/10,10.89.0.0/24";
assert
  lemonades.virtualisation.quadlet.containers.teldrive.containerConfig.networks
  == [ "container:gluetun" ];
assert builtins.elem lemonades.virtualisation.quadlet.containers.gluetun.ref
  lemonades.virtualisation.quadlet.containers.teldrive.unitConfig.Requires;
assert builtins.elem lemonades.virtualisation.quadlet.containers.gluetun.ref
  lemonades.virtualisation.quadlet.containers.teldrive.unitConfig.PartOf;
assert lib.hasInfix "@10.89.0.1:6432/postgres" lemonades.sops.templates."teldrive.env".content;
assert
  lemonades.virtualisation.quadlet.containers.teldrive.containerConfig.image
  == "ghcr.io/tgdrive/teldrive:dev";
assert
  lemonades.virtualisation.quadlet.containers.teldrive.containerConfig.environments.TELDRIVE_HTTP_ADDRESS
  == "0.0.0.0:8080";
assert
  lemonades.virtualisation.quadlet.containers.teldrive.containerConfig.environments.TELDRIVE_JOBS_RUN_WORKERS
  == "false";
assert lemonades.virtualisation.quadlet.containers.teldrive.containerConfig.publishPorts == [ ];
assert lib.hasInfix "@lemonades:6432/postgres" lemonadesRclone.text;
assert builtins.elem lemonades.virtualisation.quadlet.containers.pgdog.ref
  lemonades.virtualisation.quadlet.containers.teldrive.unitConfig.Requires;
assert builtins.elem lemonades.virtualisation.quadlet.containers.teldrive.ref
  stashServe.unitConfig.Requires;
assert
  lemonades.virtualisation.quadlet.containers.pgdog.containerConfig.publishPorts == [ "6432:6432" ];
assert lib.hasInfix
  ''iifname != "tailscale0" oifname "br-svc" ct status dnat tcp dport { 80, 443 } accept''
  lemonades.networking.nftables.tables.container-ingress.content;
assert lib.hasInfix ''iifname != "tailscale0" oifname "br-svc" ct status dnat udp dport 443 accept''
  lemonades.networking.nftables.tables.container-ingress.content;
assert lib.hasInfix ''iifname != "tailscale0" oifname "br-svc" ct status dnat drop''
  lemonades.networking.nftables.tables.container-ingress.content;
assert lemonades.virtualisation.quadlet.containers ? stash;
assert builtins.elem lemonades.virtualisation.quadlet.containers.pgdog.ref
  stashServe.unitConfig.Requires;
assert stashServe.containerConfig.environments.RCLONE_VFS_CACHE_MAX_SIZE == "600G";
assert stashServe.containerConfig.environments.RCLONE_DIR_CACHE_TIME == "24h";
assert stashServe.containerConfig.environments.RCLONE_VFS_READ_AHEAD == "512Mi";
assert stashServe.containerConfig.environments.RCLONE_TELDRIVE_API_HOST == "http://gluetun:8080";
assert builtins.elem "/mnt/drive/stash/images:/home/nonroot/.cache/stash/images"
  stashServe.containerConfig.volumes;
assert builtins.elem "/mnt/drive/stash/rclone:/home/nonroot/.cache/rclone"
  stashServe.containerConfig.volumes;
assert builtins.elem "/mnt/drive/stash" stashServe.unitConfig.RequiresMountsFor;
assert
  !(builtins.elem 8090 (lemonades.networking.firewall.interfaces."br-svc".allowedTCPPorts or [ ]));
assert stashWorker.containerConfig.environments.RCLONE_TELDRIVE_API_HOST == "http://teldrive:8080";
assert lemonades.sops.secrets ? "stash/secret_key";
assert lib.hasInfix "@pgdog:6432/postgres" lemonades.sops.templates."stash.env".content;
assert lib.hasInfix "stash.${domain}" lemonadesCaddyfile;
assert lib.hasInfix "reverse_proxy stash:8080" lemonadesCaddyfile;
assert
  builtins.filter (record: record.name == "stash.${domain}") lemonadesDnsManifest.records == [
    {
      name = "stash.${domain}";
      proxied = false;
      target = "tailscale-ipv4";
      type = "A";
    }
  ];
assert lib.hasInfix
  ''iifname != "tailscale0" oifname "br-svc" ct status dnat tcp dport { 80, 443 } accept''
  containerIngress;
assert lib.hasInfix ''iifname != "tailscale0" oifname "br-svc" ct status dnat udp dport 443 accept''
  containerIngress;
assert lib.hasInfix ''iifname != "tailscale0" oifname "br-svc" ct status dnat drop''
  containerIngress;
assert camofox.image == "ghcr.io/tgdrive/camofox-browser:latest";
assert camofox.publishPorts == [ "9377:9377" ];
assert !(camofox.environments ? CAMOFOX_VNC_SOCKET);
assert camofox.environments.MCP_CAMOUFOX_DESKTOP_HOME == "/state/desktop";
assert camofox.environments.CAMOFOX_NOVNC_PORT == "6080";
assert camofox.volumes == [ "/var/lib/oci-services/camofox:/state" ];
assert builtins.elem 9377 netcup.networking.firewall.interfaces.tailscale0.allowedTCPPorts;
assert builtins.elem 9377 netcup.networking.firewall.interfaces."br-svc".allowedTCPPorts;
assert lib.hasInfix ''{http.request.header.Origin} != "https://${browseHost}"'' browseSite;
assert lib.hasInfix "respond @badWebSocket 403" browseSite;
assert lib.hasInfix "redir / /vnc.html?autoconnect=true 302" browseSite;
assert lib.hasInfix "reverse_proxy camofox-browser:6080" browseSite;
assert
  builtins.filter (record: record.name == browseHost) dnsManifest.records == [
    {
      name = browseHost;
      proxied = false;
      target = "tailscale-ipv4";
      type = "A";
    }
  ];
assert lib.hasInfix "git.${domain}" caddyfile;
assert lib.hasInfix "reverse_proxy netcup.tail69fe7a.ts.net:18473" caddyfile;
assert builtins.elem 18473 netcup.networking.firewall.interfaces."br-svc".allowedTCPPorts;
assert builtins.elem {
  name = "codeforge.${domain}";
  proxied = true;
  target = "public-ipv4";
  type = "A";
} dnsManifest.records;
assert !(netcup.virtualisation.quadlet.containers ? gemini-fastapi);
assert !(lib.hasInfix "gemini.${domain}" caddyfile);
assert lib.hasInfix "vault.${domain}" caddyfile;
assert lib.hasInfix "auth.${domain}" caddyfile;
assert lib.hasInfix "streamweave.${domain}" caddyfile;
assert lib.hasInfix "reverse_proxy streamweave:8080" caddyfile;
assert builtins.elem {
  name = "streamweave.${domain}";
  proxied = true;
  target = "public-ipv4";
  type = "A";
} dnsManifest.records;
assert lib.hasInfix "reverse_proxy gateauth:8080" caddyfile;
assert builtins.elem {
  name = "git.${domain}";
  proxied = false;
  target = "tailscale-ipv4";
  type = "A";
} dnsManifest.records;
assert builtins.elem {
  name = "vault.${domain}";
  proxied = true;
  target = "public-ipv4";
  type = "A";
} dnsManifest.records;
assert builtins.elem {
  name = "auth.${domain}";
  proxied = true;
  target = "public-ipv4";
  type = "A";
} dnsManifest.records;
true
