{ den, ... }:

{
  den.aspects.ai = {
    homeSecrets = [
      "openai/api_key"
      "camofox/api_key"
      "opencode/server_password"
    ];

    homeManager =
      {
        lib,
        pkgs,
        config,
        secrets,
        host,
        ...
      }:

      let
        json = pkgs.formats.json { };
        yaml = pkgs.formats.yaml { };

        gproxyBaseUrl = "https://gproxy.${host.domain}/codex/v1";
        deepseekBaseUrl = "https://gproxy.${host.domain}/deepseek/v1";
        opencodeEnvFile = "${config.xdg.configHome}/opencode/opencode.env";

        ocs = pkgs.writeShellScriptBin "ocs" ''
          password_file=${lib.escapeShellArg secrets.opencode.server_password.path}
          if [ ! -r "$password_file" ]; then
            echo "ocs: OpenCode server password is unavailable" >&2
            exit 1
          fi
          export OPENCODE_SERVER_PASSWORD="$(${pkgs.coreutils}/bin/cat "$password_file")"
          if [ -z "$OPENCODE_SERVER_PASSWORD" ]; then
            echo "ocs: OpenCode server password is empty" >&2
            exit 1
          fi
          exec ${lib.getExe pkgs.opencode} --server http://netcup:4095 "$@"
        '';

        mkAgent =
          {
            model,
            variant ? null,
            skills ? [ ],
            mcps ? [ ],
          }:
          {
            inherit model skills mcps;
          }
          // lib.optionalAttrs (variant != null) {
            inherit variant;
          };

        models = {
          openaiStrong = "gpt-6.2-sol";
          openaiFast = "gpt-6-luna";
        };

        ompModels = {
          providers = {
            deepseek = {
              baseUrl = deepseekBaseUrl;
              api = "openai-completions";
              apiKey = "OPENAI_API_KEY";
            };
            openai-codex = {
              baseUrl = gproxyBaseUrl;
              api = "openai-responses";
              apiKey = "OPENAI_API_KEY";
              modelOverrides = builtins.listToAttrs (
                map
                  (model: {
                    name = model;
                    value = {
                      remoteCompaction = {
                        api = "openai-responses";
                        v2StreamingEnabled = true;
                      };
                    };
                  })
                  [
                    models.openaiStrong
                    models.openaiFast
                    "gpt-6.1-terra"
                  ]
              );
            };
          };

        };

        ompMcp = {
          mcpServers.camofox = {
            type = "http";
            url = "http://netcup:9377/mcp";
            headers.Authorization = "Bearer \${MCP_CAMOUFOX_API_KEY}";
          };
        };

        ompConfig = {
          symbolPreset = "nerd";
          completion.notify = "off";
          error.notify = "off";
          ask.notify = "off";
          enabledModels = [
            "openai-codex/${models.openaiStrong}"
            "openai-codex/${models.openaiFast}"
            "openai-codex/gpt-6.1-terra"
          ];
          modelRoles = {
            default = "openai-codex/${models.openaiStrong}:low";
            smol = "openai-codex/gpt-6.1-terra:low";
            slow = "openai-codex/${models.openaiStrong}:high";
            plan = "@slow";
          };
          modelPreset = "codex";
          modelPresets = {
            codex = {
              modelRoles = {
                default = "openai-codex/${models.openaiStrong}:low";
                smol = "openai-codex/gpt-6.1-terra:low";
                slow = "openai-codex/${models.openaiStrong}:high";
                plan = "openai-codex/${models.openaiStrong}:high";
              };
              defaultThinkingLevel = "low";
            };
          };
          defaultThinkingLevel = "low";
          hideThinkingBlock = false;
          statusLine.compactThinkingLevel = false;
          tui.renderMermaid = true;
          readLineNumbers = true;
          compaction.enabled = true;
          memory.backend = "local";
          browser.enabled = false;
          startup = {
            quiet = true;
            showSplash = false;
            setupWizard = false;
            checkUpdate = false;
          };
        };

        opencodeConfig = {
          "$schema" = "https://opencode.ai/config.json";
          update = "disable";
          compaction = {
            auto = true;
          };
          providers = {
            openai = {
              settings = {
                baseURL = gproxyBaseUrl;
                apiKey = "{env:OPENAI_API_KEY}";
              };
            };

            deepseek.settings = {
              baseURL = deepseekBaseUrl;
              apiKey = "{env:OPENAI_API_KEY}";
            };

          };

          plugins = [
            {
              package = "${config.xdg.configHome}/opencode/gproxy-models";
              options.baseURL = gproxyBaseUrl;
            }
            "oh-my-opencode-slim"
          ];

          agents = {
            explore.disabled = true;
            general.disabled = true;
          };
        };

        omoSlimConfig = {
          preset = "openai";
          presets = {
            openai = {
              orchestrator = mkAgent {
                model = "openai/${models.openaiStrong}";
                variant = "medium";
                skills = [ "*" ];
                mcps = [
                  "*"
                  "!context7"
                ];
              };
              oracle = mkAgent {
                model = "openai/${models.openaiStrong}";
                variant = "high";
                skills = [ "simplify" ];
              };

              librarian = mkAgent {
                model = "openai/${models.openaiFast}";
                variant = "low";
                mcps = [
                  "context7"
                  "gh_grep"
                ];
              };

              explorer = mkAgent {
                model = "openai/gpt-6.1-terra";
                variant = "low";
              };

              designer = mkAgent {
                model = "openai/gpt-6.1-terra";
                variant = "medium";
              };

              fixer = mkAgent {
                model = "openai/${models.openaiStrong}";
                variant = "low";
              };
            };

          };
          balanceProviderUsage = false;
        };
      in
      {
        home.packages = [
          ocs
        ];

        programs = {
          omp.settings = ompConfig;
          opencode = {
            enable = true;
            package = pkgs.opencode;
            settings = opencodeConfig;
            cli = {
              theme = {
                name = "stylix";
                mode = "system";
              };
              session.sidebar = "hide";
            };
            # The pinned Stylix target still selects its theme through the OpenCode 1 option.
            tui = lib.mkForce { };
          };

          fish.interactiveShellInit = lib.mkAfter ''
            if test -f "${opencodeEnvFile}"
              envsource "${opencodeEnvFile}"
            end
          '';

          bash.initExtra = lib.mkAfter ''
            if [ -f "${opencodeEnvFile}" ]; then
              set -a
              . "${opencodeEnvFile}"
              set +a
            fi
          '';

          bunGlobalCli = {
            enable = true;
            cachePruneScopes = [ "@oh-my-pi" ];
            packages = lib.mkAfter [
              "@oh-my-pi/pi-coding-agent"
            ];
            timer = {
              enable = true;
              calendar = "daily";
            };
          };
        };

        imports = [
          {
            options.programs.omp.settings = lib.mkOption {
              inherit (yaml) type;
              description = "Settings written to the Oh My Pi agent configuration.";
            };
            config.home.file.".omp/agent/config.yml".source =
              yaml.generate "omp-config.yml" config.programs.omp.settings;
          }
        ];

        stylix.targets.opencode.enable = true;

        sops.templates."opencode.env" = secrets.mkTemplate {
          name = "opencode.env";
          path = opencodeEnvFile;
          mode = "0400";
          content = ''
            OPENAI_API_KEY=${secrets.openai.api_key}
          '';
        };

        # OMP loads this natively, including outside interactive shells.
        sops.templates."omp.env" = secrets.mkTemplate {
          name = "omp.env";
          path = "${config.home.homeDirectory}/.omp/agent/.env";
          mode = "0400";
          content = ''
            OPENAI_API_KEY=${secrets.openai.api_key}
            MCP_CAMOUFOX_API_KEY=${secrets.camofox.api_key}
          '';
        };

        home = {
          # Declarative settings: use project config or --config for overrides.
          file = {
            ".config/opencode/gproxy-models".source = ./gproxy-models;
            ".omp/agent/models.yml".source = yaml.generate "omp-models.yml" ompModels;
            ".omp/agent/extensions/gproxy-codex.ts".text =
              builtins.replaceStrings [ "@GPROXY_BASE_URL@" ] [ gproxyBaseUrl ]
                (builtins.readFile ./gproxy-codex.ts);

            ".omp/agent/mcp.json".text = builtins.toJSON ompMcp;

            ".config/opencode/oh-my-opencode-slim.json".source =
              json.generate "oh-my-opencode-slim.json" omoSlimConfig;
          };
        };
      };
  };
}
