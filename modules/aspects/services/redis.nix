{ den, ... }:
{
  den.aspects.redis = {
    nixosSecrets = [ "redis/password" ];

    nixos =
      {
        containers,
        secrets,
        ...
      }:
      {
        virtualisation.quadlet.containers.redis = {
          secretEnvironment.REDIS_PASSWORD = secrets.redis.password;
          ensureDirs = [
            {
              path = "${containers.dataRoot}/redis";
              owner = "1001";
              group = "0";
            }
          ];
          containerConfig = {
            image = "docker.io/bitnami/redis";
            volumes = [ "${containers.dataRoot}/redis:/bitnami/redis/data" ];
            healthCmd = "redis-cli -a $REDIS_PASSWORD ping | grep -q PONG";
          };
          serviceConfig = {
            MemoryMax = "512M";
            CPUQuota = "100%";
          };
        };
      };
  };
}
