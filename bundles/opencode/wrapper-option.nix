# Hook for an optional OpenCode launcher wrapper. Declared here so alias
# ownership stays in the opencode bundle; another bundle (currently
# maple-proxy) opts in by setting the option. When null, the alias launches
# the opencode package directly.
{lib, ...}: {
  options.opencode.wrapper = lib.mkOption {
    type = lib.types.nullOr lib.types.package;
    default = null;
    description = ''
      Launcher package for the opencode shell alias. When set, the alias
      runs ''${package}/bin/opencode-maple instead of the opencode binary
      directly, letting the launcher prepare the environment (for example
      inject provider API keys from Proton Pass).
    '';
  };
}
