{
  writeShellApplication,
  coreutils,
  proton-pass-cli,
  lib,
}:
writeShellApplication {
  name = "maple-pass-key";

  runtimeInputs = [
    coreutils
    proton-pass-cli
  ];

  # Fetch the Maple Research OpenCode API key from Proton Pass and print it
  # to stdout. Callers capture it into an environment variable; the key is
  # never written to disk or the Nix store.
  #
  # With PORTABLE_PAT set (exe.dev sessions), log in with a throwaway session
  # directory and log out on exit, mirroring ephemeral-pass-cli. Without a
  # PAT, reuse the persistent pass-cli login, retrying once after `login`.
  text = lib.strings.removeSuffix "\n" ''
    pass_cli="''${MAPLE_PASS_CLI_BIN:-pass-cli}"
    item="pass://Portable/Maple Research :: OpenCode/API Key"
    timeout_secs="''${MAPLE_PASS_KEY_TIMEOUT:-120}"
    session_dir=""
    key=""

    cleanup() {
      if [[ -n "$session_dir" && -d "$session_dir" ]]; then
        if [[ -n "''${PORTABLE_PAT:-}" ]]; then
          env PROTON_PASS_PERSONAL_ACCESS_TOKEN="$PORTABLE_PAT" PROTON_PASS_SESSION_DIR="$session_dir" "$pass_cli" logout --force >/dev/null 2>&1 || true
        fi
        rm -rf "$session_dir"
      fi
    }
    trap cleanup EXIT

    run_pass_cli() {
      if [[ -n "''${PORTABLE_PAT:-}" ]]; then
        timeout "$timeout_secs" env PROTON_PASS_PERSONAL_ACCESS_TOKEN="$PORTABLE_PAT" PROTON_PASS_SESSION_DIR="$session_dir" "$pass_cli" "$@"
      else
        timeout "$timeout_secs" env -u PROTON_PASS_PERSONAL_ACCESS_TOKEN "$pass_cli" "$@"
      fi
    }

    if [[ -n "''${PORTABLE_PAT:-}" ]]; then
      session_dir="$(mktemp -d)"
      # The kernel-keyring key provider is broken on exe.dev kernels (see
      # ephemeral-pass-cli). Store the database key on the filesystem in the
      # throwaway session directory instead; cleanup() deletes it on exit.
      export PROTON_PASS_KEY_PROVIDER=fs
      if ! run_pass_cli login >&2; then
        echo "maple-pass-key: unable to log in to Proton Pass" >&2
        exit 1
      fi
    fi

    if ! key="$(run_pass_cli item view "$item")"; then
      if [[ -n "''${PORTABLE_PAT:-}" ]]; then
        echo "maple-pass-key: unable to read the Maple API key item" >&2
        exit 1
      fi
      # No-PAT mode: the item lookup doubles as the session check. Log in
      # and retry once before giving up.
      if ! run_pass_cli login >&2; then
        echo "maple-pass-key: unable to log in to Proton Pass" >&2
        exit 1
      fi
      if ! key="$(run_pass_cli item view "$item")"; then
        echo "maple-pass-key: unable to read the Maple API key item" >&2
        exit 1
      fi
    fi

    if [[ -z "$key" || "$key" == *$'\n'* ]]; then
      echo "maple-pass-key: Proton Pass returned an invalid API key" >&2
      exit 1
    fi

    printf '%s\n' "$key"
  '';
}
