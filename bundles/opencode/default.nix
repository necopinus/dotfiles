{
  config,
  pkgs,
  ...
}: let
  localPkgs = {
    context-mode = pkgs.callPackage ./pkgs/context-mode {};
    no-ai-slop = pkgs.callPackage ./pkgs/no-ai-slop {};
    simple-english = pkgs.callPackage ./pkgs/simple-english {};
    ephemeral-git = pkgs.callPackage ../git/pkgs/ephemeral-git.nix {};
  };

  # The maple-proxy bundle sets opencode.wrapper to inject MAPLE_API_KEY
  # from Proton Pass at launch. Without it, launch opencode directly.
  # --standalone lives here, not in the wrapper, so opencode can still be
  # called without it when desired.
  launcher =
    if config.opencode.wrapper == null
    then "${config.programs.opencode.package}/bin/opencode --standalone"
    else "${config.opencode.wrapper}/bin/opencode-maple --standalone";
in {
  imports = [./wrapper-option.nix];

  programs.opencode = {
    enable = true;

    extraPackages = with pkgs; [
      #### Helper tools ####
      localPkgs.ephemeral-git
      localPkgs.context-mode # CLI for `context-mode doctor`; the plugin loads via cli.plugins
      nodejs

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
    ];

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
      mcp = {
        # context-mode is absent here on purpose: it runs as an in-process
        # plugin (see cli.plugins below) that registers its ctx_* tools
        # itself. An MCP entry would duplicate them.
        nix = {
          type = "local";
          command = ["${pkgs.mcp-nixos}/bin/mcp-nixos"];
          enabled = true;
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
  };

  # OpenCode accesses repos using an access token stored in the
  # credential store. Because this is a user-level ("classic") access
  # token, as opposed to a fine-grained access token, useHttpPath must
  # be false.
  #
  programs.git.settings = {
    credential = {
      helper = "store";
      useHttpPath = false;
    };
  };

  # Launch OpenCode in stand-alone mode to prevent surprises
  #
  xdg.configFile."bash/rc.d/opencode.sh" = {
    enable = config.programs.bash.enable;
    text = ''
      alias opencode="${launcher}"
    '';
  };
  xdg.configFile."zsh/rc.d/opencode.zsh" = {
    enable = config.programs.zsh.enable;
    text = ''
      alias opencode="${launcher}"
    '';
  };
  xdg.configFile."fish/rc.d/opencode.fish" = {
    enable = config.programs.fish.enable;
    text = ''
      alias opencode "${launcher}"
    '';
  };
}
