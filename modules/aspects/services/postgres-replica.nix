{ den, ... }:
{
  den.aspects.postgres-replica = { host, ... }: {
    nixosSecrets = [
      "postgres/user"
      "postgres/replication_password"
    ];

    nixos =
      {
        containers,
        pkgs,
        secrets,
        ...
      }:
      let
        replicaHba = pkgs.writeText "postgres-replica-hba.conf" ''
          local all all trust
          host replication all all reject
          host all replicator all reject
          host all all all scram-sha-256
        '';
        bootstrap = pkgs.writeText "postgres-replica.sh" ''
          set -eu

          if [ "$(id -u)" = 0 ]; then
            exec gosu postgres bash "$0"
          fi

          # Keep credentials out of primary_conninfo and the persistent data directory.
          umask 077
          PGPASSFILE=$(mktemp /tmp/postgres-replica.XXXXXX)
          export PGPASSFILE
          printf '%s:%s:replication:%s:%s\n' "$POSTGRES_PRIMARY_HOST" 5432 replicator "$POSTGRES_REPLICATION_PASSWORD" > "$PGPASSFILE"
          unset POSTGRES_REPLICATION_PASSWORD
          conninfo="host=$POSTGRES_PRIMARY_HOST port=5432 user=replicator application_name=lemonades sslmode=disable connect_timeout=10 passfile=$PGPASSFILE"

          if [ ! -e "$PGDATA" ] && [ ! -L "$PGDATA" ]; then
            mkdir -p "$(dirname "$PGDATA")"
            stage=$(mktemp -d "$(dirname "$PGDATA")/.basebackup.XXXXXX")
            trap 'rm -rf -- "$stage"' EXIT
            trap 'exit 1' HUP INT TERM

            pg_basebackup --no-password --progress --wal-method=stream \
              --slot=lemonades --dbname="$conninfo" --pgdata="$stage"
            test "$(cat "$stage/PG_VERSION")" = 18
            touch "$stage/standby.signal"
            mv -T "$stage" "$PGDATA"
            trap - EXIT HUP INT TERM
          fi

          # Never initialize, overwrite or start a writable cluster here.
          if [ ! -f "$PGDATA/standby.signal" ] || [ "$(cat "$PGDATA/PG_VERSION")" != 18 ]; then
            echo "Refusing to start: PGDATA is not a PostgreSQL 18 standby" >&2
            exit 1
          fi

          exec postgres \
            -c cron.database_name=postgres \
            -c shared_preload_libraries=pg_cron,vchord.so \
            -c logging_collector=on \
            -c hot_standby=on \
            -c hba_file=/etc/postgresql/replica-hba.conf \
            -c max_wal_senders=10 \
            -c max_replication_slots=10 \
            -c primary_slot_name=lemonades \
            -c "primary_conninfo=$conninfo"
        '';
      in
      {
        virtualisation.quadlet.containers.postgres-replica = {
          secretEnvironment = {
            POSTGRES_USER = secrets.postgres.user;
            POSTGRES_REPLICATION_PASSWORD = secrets.postgres.replication_password;
          };
          ensureDirs = [
            {
              path = "${containers.dataRoot}/postgres";
              owner = "999";
              group = "999";
            }
          ];
          containerConfig = {
            image = "ghcr.io/tgdrive/postgres:18";
            publishPorts = [ "5432:5432" ];
            environments = {
              PGDATA = "/var/lib/postgresql/18/docker";
              POSTGRES_PRIMARY_HOST = "${host.postgres.primaryHost}.${host.tailscale.dnsSuffix}";
            };
            volumes = [
              "${containers.dataRoot}/postgres:/var/lib/postgresql"
              "${bootstrap}:/usr/local/bin/postgres-replica:ro"
              "${replicaHba}:/etc/postgresql/replica-hba.conf:ro"
            ];
            exec = [
              "bash"
              "/usr/local/bin/postgres-replica"
            ];
            healthCmd = "pg_isready -U $POSTGRES_USER -d postgres || exit 1";
          };
          unitConfig = {
            After = [ "tailscale-autoconnect.service" ];
            Wants = [ "tailscale-autoconnect.service" ];
          };
          serviceConfig = {
            MemoryMax = "2G";
            CPUQuota = "200%";
          };
        };
      };
  };
}
