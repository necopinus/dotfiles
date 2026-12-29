# Maple Research local proxy: a user-level systemd service plus OpenCode
# integration. The proxy listens on loopback only and holds no API key;
# every client authenticates per request with its own Maple key.
#
# The OpenCode integration applies only when the opencode bundle is imported
# (it checks `programs.opencode.enable`), and targets without OpenCode still
# get the proxy service. Importing the shared wrapper option declaration
# keeps the `opencode.wrapper` definition below valid even when the opencode
# bundle is absent.
{
  config,
  lib,
  pkgs,
  ...
}: let
  # Loopback port for the proxy. The provider baseURL below must match.
  port = 8080;

  localPkgs = {
    maple-proxy = pkgs.callPackage ./pkgs/maple-proxy {};
    maple-pass-key = pkgs.callPackage ./pkgs/maple-pass-key.nix {};
    opencode-maple = pkgs.callPackage ./pkgs/opencode-maple.nix {
      opencode = config.programs.opencode.package;
      inherit (localPkgs) maple-pass-key;
      # The wrapper execs the raw opencode build (home-manager's wrapped
      # package is not exposed as an option), so it must carry extraPackages
      # itself; see the comment in opencode-maple.nix.
      inherit (config.programs.opencode) extraPackages;
    };
  };
in {
  imports = [../opencode/wrapper-option.nix];

  home.packages =
    [
      localPkgs.maple-proxy
      localPkgs.maple-pass-key
    ]
    ++ lib.optionals config.programs.opencode.enable [
      localPkgs.opencode-maple
    ];

  systemd.user.services.maple-proxy = {
    Unit = {
      Description = "Maple Research local proxy (OpenAI-compatible API on loopback)";
      StartLimitIntervalSec = 0;
    };
    Service = {
      Type = "simple";
      ExecStart = "${localPkgs.maple-proxy}/bin/maple-proxy --host 127.0.0.1 --port ${toString port}";
      Restart = "on-failure";
      RestartSec = 5;
      StandardOutput = "journal";
      StandardError = "journal";

      # No MAPLE_API_KEY here by design: clients send their own key in the
      # Authorization header, so the service never holds a secret.
      NoNewPrivileges = true;
      PrivateTmp = true;
      PrivateDevices = true;
      ProtectSystem = "strict";
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      RestrictAddressFamilies = ["AF_INET" "AF_INET6" "AF_UNIX"];
      RestrictNamespaces = true;
      RestrictRealtime = true;
      RestrictSUIDSGID = true;
      LockPersonality = true;
      MemoryDenyWriteExecute = true;
      CapabilityBoundingSet = "";
      SystemCallFilter = ["@system-service"];
      SystemCallArchitectures = "native";
    };
    Install.WantedBy = ["default.target"];
  };

  # OpenCode integration. These merge additively into the opencode bundle's
  # config (the same pattern as the herdr bundle's skill), so removing this
  # bundle from a target removes the provider and restores the plain alias.
  programs.opencode.settings.providers.maple-local = lib.mkIf config.programs.opencode.enable {
    name = "Maple (local proxy)";
    env = ["MAPLE_API_KEY"];
    package = "@opencode/ai/providers/openai-compatible";
    settings.baseURL = "http://127.0.0.1:${toString port}/v1";
    # Model catalog reconciled against the live /v1/models endpoint and
    # https://maple.ai/docs/proxy/models on 2026-12-27. models.json is the
    # single source of truth; the package's check-updates.sh diffs it
    # against the live catalog when a key and the running proxy are
    # reachable. Notes:
    # - Output limits are 32000 (a sane coding cap); the catalog's
    #   max_completion_tokens is an upper bound, often the full window.
    # - The docs list `ergo`, but this account's live catalog omits it.
    #   Re-add it when check-updates.sh reports it as available.
    # - gpt-oss-safeguard-120b is excluded: it cannot call tools.
    models = builtins.fromJSON (builtins.readFile ./models.json);
  };

  opencode.wrapper = lib.mkIf config.programs.opencode.enable localPkgs.opencode-maple;
}
