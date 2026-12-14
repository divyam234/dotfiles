{ den, ... }:
{
  den.schema.host = { lib, ... }: {
    options.postgres.replicationPeerHost = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "[A-Za-z0-9][A-Za-z0-9.-]*");
      default = null;
      description = "Fully qualified MagicDNS hostname of the permitted PostgreSQL standby.";
    };
    options.postgres.primaryHost = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "[A-Za-z0-9][A-Za-z0-9.-]*");
      default = null;
      description = "MagicDNS hostname of the upstream PostgreSQL primary.";
    };
  };

  den.aspects.postgres = { host, ... }: {
    nixosSecrets = [
      "postgres/user"
      "postgres/password"
      "postgres/replication_password"
    ];

    nixos =
      {
        config,
        containers,
        pkgs,
        secrets,
        ...
      }:
      let
        provisionSql = pkgs.writeText "postgres-provision.sql" ''
          \getenv replication_password POSTGRES_REPLICATION_PASSWORD
          SELECT 'CREATE ROLE replicator' WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'replicator')\gexec
          ALTER ROLE replicator WITH LOGIN REPLICATION NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT PASSWORD :'replication_password';
          SELECT pg_create_physical_replication_slot('lemonades') WHERE NOT EXISTS (SELECT FROM pg_replication_slots WHERE slot_name = 'lemonades');
        '';
      in
      {
        # Preserve the existing primary authentication rules, with a dedicated
        # replication-only allowance for the configured peer.
        environment.etc."postgresql/primary-hba.conf".text = ''
          local all all trust
          host replication replicator ${host.postgres.replicationPeerHost} scram-sha-256
          host replication replicator all reject
          host all replicator all reject
          host all all ${host.postgres.replicationPeerHost} reject
          host all all 127.0.0.1/32 trust
          host all all ::1/128 trust
          local replication all trust
          host replication all 127.0.0.1/32 trust
          host replication all ::1/128 trust
          host all all all scram-sha-256
        '';

        virtualisation.quadlet.containers.postgres = {
          secretEnvironment = {
            POSTGRES_USER = secrets.postgres.user;
            POSTGRES_PASSWORD = secrets.postgres.password;
            POSTGRES_REPLICATION_PASSWORD = secrets.postgres.replication_password;
          };
          containerConfig = {
            image = "ghcr.io/tgdrive/postgres:18";
            networkAliases = [ "postgres" ];
            publishPorts = [ "5432:5432" ];
            # Preserve the custom image's default server options.
            exec = [
              "postgres"
              "-c"
              "cron.database_name=postgres"
              "-c"
              "shared_preload_libraries=pg_cron,vchord.so"
              "-c"
              "logging_collector=on"
              "-c"
              "wal_level=replica"
              "-c"
              "max_wal_senders=10"
              "-c"
              "max_replication_slots=10"
              "-c"
              "max_slot_wal_keep_size=2GB"
              "-c"
              "hba_file=/etc/postgresql/primary-hba.conf"
            ];
            environments.POSTGRES_DB = "postgres";
            volumes = [
              "${containers.dataRoot}/postgres:/var/lib/postgresql"
              "${config.environment.etc."postgresql/primary-hba.conf".source}:/etc/postgresql/primary-hba.conf:ro"
            ];
            healthCmd = "pg_isready -U $POSTGRES_USER -d postgres || exit 1";
          };
          serviceConfig = {
            ExecStartPre = "${pkgs.coreutils}/bin/install -d -m 0750 -o 999 -g 999 ${containers.dataRoot}/postgres";
            MemoryMax = "2G";
            CPUQuota = "200%";
          };
        };

        systemd.services.postgres-provision = {
          description = "Provision PostgreSQL replication";
          after = [ "postgres.service" ];
          requires = [ "postgres.service" ];
          partOf = [ "postgres.service" ];
          wantedBy = [ "multi-user.target" ];
          path = [
            pkgs.coreutils
            pkgs.podman
          ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          script = ''
            for _ in {1..60}; do
              if podman exec postgres sh -c 'pg_isready -U "$POSTGRES_USER" -d postgres'; then
                break
              fi
              sleep 2
            done

            podman exec postgres sh -c 'pg_isready -U "$POSTGRES_USER" -d postgres'
            podman exec -i postgres sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d postgres' < ${provisionSql}
          '';
        };
      };
  };
}
