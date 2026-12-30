{
  config,
  pkgs,
  ...
}: let
  localPkgs = {
    context-mode = pkgs.callPackage ./pkgs/context-mode {};
    no-ai-slop = pkgs.callPackage ./pkgs/no-ai-slop {};
    opencode-full = pkgs.callPackage ./pkgs/opencode-full {};
    simple-english = pkgs.callPackage ./pkgs/simple-english {};
  };

  webPort = 4096;
  envFile = "${config.xdg.configHome}/opencode/env";
  opencodeBin = "${config.home.profileDirectory}/bin/opencode";
  hackingPackages = import ../hacking/packages.nix {inherit pkgs;};
in {
  programs.opencode = {
    enable = true;

    # The nixpkgs package builds with --skip-web-ui, so opencode-full
    # repackages the official release binary to include the browser UI.
    package = localPkgs.opencode-full;

    # Share the hacking tool list with bundles/hacking so the two stay in sync.
    extraPackages =
      (with pkgs; [
        #### Helper tools ####
        localPkgs.context-mode # CLI for `context-mode doctor`; the plugin loads via cli.plugins
        nodejs
        sqlite

        #### Linters ####
        rslint
        ruff
        shellcheck

        #### Formatters ####
        alejandra
        ktlint
        shfmt
        texlivePackages.latexindent
        uv

        ##### Language server dependencies ####
        bash-language-server
        #biome # FIXME: build seems to be broken as of 2026-11-08
        dockerfile-language-server
        jdk
        nixd
        texlab
        ty
        yaml-language-server
      ])
      ++ hackingPackages;

    context = ./prompts/AGENTS.md;

    # home-manager accepts store paths here; each package vendors the
    # upstream skill under share/opencode/skills.
    #
    skills.no-ai-slop = "${localPkgs.no-ai-slop}/share/opencode/skills/no-ai-slop";
    skills.simple-english = "${localPkgs.simple-english}/share/opencode/skills/simple-english";

    # context-mode's companion skills. v2 ships only these three command
    # skills; upstream ADR-0004 deleted the routing skill, and routing text
    # now ships in the plugin's instructions and tool descriptions.
    #
    skills.ctx-doctor = "${localPkgs.context-mode}/lib/context-mode/skills/ctx-doctor";
    skills.ctx-stats = "${localPkgs.context-mode}/lib/context-mode/skills/ctx-stats";
    skills.ctx-upgrade = "${localPkgs.context-mode}/lib/context-mode/skills/ctx-upgrade";

    # NOTE: We use a different model here than the main orchestrator or
    # subagent in order to get a "fresh perspective" during code review
    #
    agents.code-review = ./prompts/code-review.md;

    mutableSettings = true;
    # The config schema references models.dev, which check-jsonschema cannot
    # fetch in the Nix build sandbox. The CLI schema is local and is validated.
    validateFiles = {
      config = false;
      cli = true;
    };
    settings = {
      model = "opencode-go/deepseek-v4.1-flash";
      small_model = "opencode-go/deepseek-v4.1-flash";
      shell = "bash";
      # Shadow the built-in `general` and `explore` subagents to use a
      # cheaper but still capable model for the actual grind. Only `model`
      # is specified, so opencode's per-field merge preserves each
      # subagent's built-in prompt, description, and permissions —
      # shadowing only the model future-proofs us against changes to the
      # built-in prompts. The primary agent (orchestrator/planner) and
      # `@code-review` continue to use more powerful models.
      # https://opencode.ai/docs/agents/#model
      agent = {
        general.model = "opencode-go/deepseek-v4.1-flash";
        explore.model = "opencode-go/deepseek-v4.1-flash";
      };
      # YOLO mode is intentional here: opencode is only ever deployed on
      # remote VMs hosted by Exe.dev (`exedev` and `hermes` targets).
      # The agent runs in approval-free mode, but has no path to a
      # filesystem that hasn't been purpose-built for it (and can be torn
      # down and rebuilt without any larger concerns). This is a harder
      # security boundary than approval prompts allow, by design.
      #
      permission = "allow";
      lsp = true;
      mcp.servers = {
        # context-mode is absent here on purpose: it runs as an in-process
        # plugin (see cli.plugins below) that registers its ctx_* tools
        # itself. An MCP entry would duplicate them.
        nix = {
          type = "local";
          command = ["${pkgs.mcp-nixos}/bin/mcp-nixos"];
        };
        markitdown = {
          type = "local";
          command = ["${pkgs.markitdown-mcp}/bin/markitdown-mcp"];
        };
        wolfram = {
          type = "remote";
          url = "https://agenttools.wolfram.com/mcp";
          oauth = false;
        };
      };
      formatter = {
        # Defensive: opencode's default Nix formatter is nixfmt. We
        # prefer alejandra (configured below) for consistency with the
        # rest of the dotfiles repo and with Helix's auto-formatter.
        nixfmt = {
          disabled = true;
        };
        alejandra = {
          command = [
            "${pkgs.alejandra}/bin/alejandra"
            "--quiet"
            "$FILE"
          ];
          extensions = [".nix"];
        };
      };
    };
    cli = {
      theme = {
        name = "gruvbox";
        mode = "light";
      };
      plugins = [
        "${config.programs.herdr.package}/share/herdr/integrations/opencode/herdr-tui-session.js"
        # context-mode v2: registers the ctx_* tools in-process and hooks
        # tool execution to intercept large outputs automatically.
        "${localPkgs.context-mode}/lib/context-mode/opencode/plugin.js"
      ];
    };

    # Long-running web/API server for the local harness, web UI, and mobile
    # app. The environment file supplies OPENCODE_PASSWORD and MAPLE_API_KEY.
    web = {
      enable = true;
      environmentFile = envFile;
      extraArgs = [
        "--hostname"
        "0.0.0.0"
        "--port"
        (toString webPort)
        "--cors"
        "http://trashpanda.tailf702ce.ts.net:${toString webPort}"
      ];
    };
  };

  # OpenCode accesses repos using an access token stored in the
  # credential store. Because this is a user-level ("classic") access
  # token, as opposed to a fine-grained access token, useHttpPath must
  # be false. Rewrite GitHub SSH remotes to HTTPS so plain Git uses the
  # stored token instead of an SSH authentication key.
  #
  programs.git.settings = {
    credential = {
      helper = "store";
      useHttpPath = false;
    };
    url."https://github.com/".insteadOf = [
      "git@github.com:"
      "ssh://git@github.com/"
    ];
  };

  # Load the server environment for each local OpenCode client invocation,
  # then connect to the local server instead of starting a standalone one.
  #
  xdg.configFile."bash/rc.d/opencode.sh" = {
    enable = config.programs.bash.enable;
    text = ''
      opencode() {
        (
          if [[ -r "${envFile}" ]]; then
            set -a
            source "${envFile}"
            set +a
          fi

          exec "${opencodeBin}" --server http://127.0.0.1:${toString webPort} "$@"
        )
      }
    '';
  };
  xdg.configFile."zsh/rc.d/opencode.zsh" = {
    enable = config.programs.zsh.enable;
    text = ''
      opencode() {
        (
          if [[ -r "${envFile}" ]]; then
            set -a
            source "${envFile}"
            set +a
          fi

          exec "${opencodeBin}" --server http://127.0.0.1:${toString webPort} "$@"
        )
      }
    '';
  };

  # Read the env file on each invocation, translate its KEY=VALUE lines as
  # simple bash exports with babelfish, and keep them local to this function.
  #
  programs.fish.functions.opencode = ''
    set -l env_assignments
    if test -r "${envFile}"
      set env_assignments (${pkgs.gnused}/bin/sed \
        -e '/^[[:space:]]*#/d' \
        -e '/^[[:space:]]*$/d' \
        -e 's/^/export /' \
        "${envFile}" |
        ${pkgs.babelfish}/bin/babelfish |
        ${pkgs.gnused}/bin/sed 's/^set -gx /set -lx /')
    end
    eval (string join '; ' $env_assignments)

    command "${opencodeBin}" --server http://127.0.0.1:${toString webPort} $argv
  '';
}
