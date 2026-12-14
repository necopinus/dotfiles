{
  lib,
  writeShellApplication,
  opencode,
  maple-pass-key,
}:
writeShellApplication {
  name = "opencode-maple";

  runtimeInputs = [maple-pass-key];

  # Launch OpenCode with MAPLE_API_KEY fetched from Proton Pass. The key
  # lives only in this process tree's environment. If Proton Pass is
  # unreachable, warn and continue without it: other providers keep
  # working, and maple-local requests fail until a key is available.
  #
  # All arguments pass through unchanged; flags like --standalone belong
  # to the caller (the shell alias adds it). The bundle passes
  # config.programs.opencode.package as `opencode` so the wrapper always
  # launches the same build as the plain alias.
  text = lib.strings.removeSuffix "\n" ''
    if key="$(maple-pass-key)"; then
      export MAPLE_API_KEY="$key"
    else
      echo "opencode-maple: unable to fetch MAPLE_API_KEY from Proton Pass; continuing without it" >&2
    fi

    exec ${opencode}/bin/opencode "$@"
  '';
}
