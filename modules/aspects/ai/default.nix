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

        ompTheme =
          let
            colors = config.lib.stylix.colors.withHashtag;
          in
          {
            name = "stylix";
            colors = {
              accent = colors.base0D;
              border = colors.base03;
              borderAccent = colors.base0D;
              borderMuted = colors.base02;
              success = colors.base0B;
              error = colors.base08;
              warning = colors.base0A;
              muted = colors.base04;
              dim = colors.base03;
              text = colors.base05;
              thinkingText = colors.base04;
              selectedBg = colors.base02;
              userMessageBg = colors.base01;
              userMessageText = colors.base05;
              customMessageBg = colors.base01;
              customMessageText = colors.base05;
              customMessageLabel = colors.base0E;
              toolPendingBg = colors.base01;
              toolSuccessBg = colors.base01;
              toolErrorBg = colors.base01;
              toolTitle = colors.base05;
              toolOutput = colors.base05;
              mdHeading = colors.base0D;
              mdLink = colors.base0D;
              mdLinkUrl = colors.base04;
              mdCode = colors.base0B;
              mdCodeBlock = colors.base05;
              mdCodeBlockBorder = colors.base03;
              mdQuote = colors.base04;
              mdQuoteBorder = colors.base03;
              mdHr = colors.base03;
              mdListBullet = colors.base0D;
              toolDiffAdded = colors.base0B;
              toolDiffRemoved = colors.base08;
              toolDiffContext = colors.base04;
              syntaxComment = colors.base03;
              syntaxKeyword = colors.base0E;
              syntaxFunction = colors.base0D;
              syntaxVariable = colors.base05;
              syntaxString = colors.base0B;
              syntaxNumber = colors.base09;
              syntaxType = colors.base0A;
              syntaxOperator = colors.base0C;
              syntaxPunctuation = colors.base05;
              thinkingOff = colors.base03;
              thinkingMinimal = colors.base04;
              thinkingLow = colors.base0D;
              thinkingMedium = colors.base0C;
              thinkingHigh = colors.base0E;
              thinkingXhigh = colors.base09;
              thinkingMax = colors.base08;
              bashMode = colors.base0C;
              pythonMode = colors.base0E;
              statusLineBg = colors.base00;
              statusLineSep = colors.base03;
              statusLineModel = colors.base0E;
              statusLinePath = colors.base0D;
              statusLineGitClean = colors.base0B;
              statusLineGitDirty = colors.base0A;
              statusLineContext = colors.base0C;
              statusLineSpend = colors.base0C;
              statusLineStaged = colors.base0B;
              statusLineDirty = colors.base0A;
              statusLineUntracked = colors.base08;
              statusLineOutput = colors.base05;
              statusLineCost = colors.base09;
              statusLineSubagents = colors.base0E;
            };
          };

        ompConfig = {
          symbolPreset = "nerd";
          completion.notify = "off";
          error.notify = "off";
          ask.notify = "off";
          theme = {
            dark = "stylix";
            light = "stylix";
          };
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
          pkgs.antigravity-cli
          ocs
        ];

        programs = {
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
            ".omp/agent/config.yml".source = yaml.generate "omp-config.yml" ompConfig;
            ".omp/agent/models.yml".source = yaml.generate "omp-models.yml" ompModels;
            ".omp/agent/extensions/gproxy-codex.ts".text =
              builtins.replaceStrings [ "@GPROXY_BASE_URL@" ] [ gproxyBaseUrl ]
                (builtins.readFile ./gproxy-codex.ts);

            ".omp/agent/mcp.json".text = builtins.toJSON ompMcp;
            ".omp/agent/themes/stylix.json".source = json.generate "omp-stylix.json" ompTheme;

            ".config/opencode/oh-my-opencode-slim.json".source =
              json.generate "oh-my-opencode-slim.json" omoSlimConfig;
          };
        };
      };
  };
}
