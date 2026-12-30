{
  capri,
  home,
  homelab,
  ideapad,
  laptop,
  lemonades,
  netcup,
}:
let
  expectedLaptop = [
    "tailscale/oauth_client_secret"
    "users/bhunter/password"
  ];
  expectedHomelab = [
    "cloudflare/api_token"
    "tailscale/oauth_client_secret"
    "users/bhunter/password"
  ];
  expectedNetcup = [
    "camofox/api_key"
    "cloudflare/api_token"
    "gateauth/admin_email"
    "gateauth/admin_password"
    "gateauth/better_auth_secret"
    "gproxy/admin_password"
    "gproxy/master_key"
    "nordvpn/private_key"
    "postgres/password"
    "postgres/replication_password"
    "postgres/user"
    "redis/password"
    "restic/password"
    "restic/rclone_conf"
    "restic/repository"
    "stash/secret_key"
    "streamweave/admin_token"
    "streamweave/master_key"
    "tailscale/oauth_client_secret"
    "teldrive/data_key"
    "teldrive/encryption_key"
    "teldrive/signing_key"
    "users/bhunter/password"
    "vaultwarden/admin_token"
  ];
  expectedLemonades = [
    "cloudflare/api_token"
    "nordvpn/private_key"
    "postgres/password"
    "postgres/replication_password"
    "postgres/user"
    "stash/secret_key"
    "tailscale/oauth_client_secret"
    "teldrive/data_key"
    "teldrive/encryption_key"
    "teldrive/signing_key"
    "users/bhunter/password"
  ];
  expectedLaptopHome = [
    "camofox/api_key"
    "github/token"
    "nordvpn/token"
    "openai/api_key"
    "opencode/server_password"
    "postgres/password"
    "postgres/user"
    "ssh/private_key"
  ];
  expectedIdeapadHome = [
    "camofox/api_key"
    "github/token"
    "nordvpn/token"
    "openai/api_key"
    "opencode/server_password"
    "postgres/password"
    "postgres/user"
    "ssh/private_key"
  ];
  expectedHomelabHome = [
    "camofox/api_key"
    "github/token"
    "openai/api_key"
    "opencode/server_password"
    "postgres/password"
    "postgres/user"
    "ssh/private_key"
  ];
  expectedNetcupHome = [
    "camofox/api_key"
    "codeforge/gemini_client_id"
    "codeforge/gemini_client_secret"
    "codeforge/gemini_redirect_uri"
    "codeforge/token"
    "github/token"
    "openai/api_key"
    "opencode/server_password"
    "postgres/password"
    "postgres/user"
    "ssh/private_key"
  ];
  capriHome = capri.home-manager.users.bhunter;
  lemonadesHome = lemonades.home-manager.users.bhunter;
  homelabHome = homelab.home-manager.users.bhunter;
  ideapadHome = ideapad.home-manager.users.bhunter;
  netcupHome = netcup.home-manager.users.bhunter;
  hasPackage =
    name: homeConfig:
    builtins.any (package: (package.pname or package.name) == name) homeConfig.home.packages;
  expectedTemplates = [
    "caddy.env"
    "camofox-browser.env"
    "cloudflare-dns.env"
    "forgejo.env"
    "gateauth.env"
    "gluetun.env"
    "gproxy.env"
    "postgres.env"
    "redis.env"
    "stash-worker.env"
    "streamweave.env"
    "teldrive.env"
    "vaultwarden.env"
  ];
  expectedLemonadesTemplates = [
    "caddy.env"
    "cloudflare-dns.env"
    "gluetun.env"
    "postgres-replica.env"
    "stash.env"
    "teldrive.env"
  ];
in
assert builtins.attrNames laptop.sops.secrets == expectedLaptop;
assert builtins.attrNames ideapad.sops.secrets == expectedLaptop;
assert builtins.attrNames homelab.sops.secrets == builtins.sort builtins.lessThan expectedHomelab;
assert builtins.attrNames netcup.sops.secrets == expectedNetcup;
assert builtins.attrNames capri.sops.secrets == expectedLaptop;
assert builtins.attrNames lemonades.sops.secrets == expectedLemonades;
assert builtins.attrNames home.sops.secrets == expectedLaptopHome;
assert builtins.attrNames homelabHome.sops.secrets == expectedHomelabHome;
assert builtins.attrNames ideapadHome.sops.secrets == expectedIdeapadHome;
assert builtins.attrNames netcupHome.sops.secrets == expectedNetcupHome;
assert builtins.attrNames capriHome.sops.secrets == expectedHomelabHome;
assert builtins.attrNames lemonadesHome.sops.secrets == expectedLaptopHome;
assert builtins.all (homeConfig: hasPackage "rclone" homeConfig) [
  home
  ideapadHome
  homelabHome
  netcupHome
  capriHome
  lemonadesHome
];
assert
  builtins.attrNames netcup.sops.templates == builtins.sort builtins.lessThan expectedTemplates;
assert
  builtins.attrNames lemonades.sops.templates
  == builtins.sort builtins.lessThan expectedLemonadesTemplates;
assert netcupHome.sops.age.keyFile == "/var/lib/sops-nix/key.txt";
assert ideapadHome.sops.age.keyFile == "/var/lib/sops-nix/key.txt";
assert builtins.hasAttr "sops-nix" netcupHome.systemd.user.services;
assert builtins.hasAttr "sops-nix" ideapadHome.systemd.user.services;
assert home.sops.age.keyFile == "/var/lib/sops-nix/key.txt";
assert builtins.hasAttr "sops-nix" home.systemd.user.services;
assert capriHome.sops.age.keyFile == "/var/lib/sops-nix/key.txt";
assert lemonadesHome.sops.age.keyFile == "/var/lib/sops-nix/key.txt";
assert builtins.hasAttr "sops-nix" capriHome.systemd.user.services;
assert builtins.hasAttr "sops-nix" lemonadesHome.systemd.user.services;
true
