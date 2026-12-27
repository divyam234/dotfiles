{ den, ... }:
{
  den.aspects.siyuan = { user, host, ... }: {
    caddyRoutes = {
      siyuan = {
        host = "notes.${host.domain}";
        access = "tailnet";
        upstreams = [ "siyuan:6806" ];
      };
    };

    nixos =
      {
        containers,
        ...
      }:
      {
        virtualisation.quadlet.containers.siyuan = {
          ensureDirs = [
            {
              path = "${containers.dataRoot}/siyuan";
              owner = user.userName;
            }
          ];
          containerConfig = {
            image = "docker.io/b3log/siyuan";
            exec = [
              "serve"
              "--workspace=/siyuan/workspace"
            ];
            environments = {
              RUN_IN_CONTAINER = "true";
              SIYUAN_ACCESS_AUTH_CODE_BYPASS = "true";
              TZ = "UTC";
            };
            volumes = [ "${containers.dataRoot}/siyuan:/siyuan/workspace" ];
          };
          serviceConfig = {
            MemoryMax = "1G";
            CPUQuota = "100%";
          };
        };
      };
  };
}
