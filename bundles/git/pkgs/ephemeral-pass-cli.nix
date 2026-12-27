{
  writeShellApplication,
  coreutils,
  proton-pass-cli,
  lib,
}:
writeShellApplication {
  name = "ephemeral-pass-cli";

  runtimeInputs = [
    coreutils
    proton-pass-cli
  ];

  text = lib.strings.removeSuffix "\n" ''
    pass_cli="''${EPHEMERAL_PASS_CLI_BIN:-pass-cli}"
    portable_dir=""
    public_key=""
    watchdog_pid=""
    command_pid=""

    cleanup() {
      local exit_status="''${1:-$?}"
      trap - EXIT
      if [[ -n "$command_pid" ]]; then
        kill "$command_pid" >/dev/null 2>&1 || true
      fi
      if [[ -n "$watchdog_pid" ]]; then
        pkill -KILL -P "$watchdog_pid" >/dev/null 2>&1 || true
        kill "$watchdog_pid" >/dev/null 2>&1 || true
      fi
      if [[ -n "''${portable_dir:-}" && -d "$portable_dir" ]]; then
        if [[ -n "''${PORTABLE_PAT:-}" ]]; then
          env PROTON_PASS_PERSONAL_ACCESS_TOKEN="$PORTABLE_PAT" PROTON_PASS_SESSION_DIR="$portable_dir" "$pass_cli" logout --force >/dev/null 2>&1 || true
        fi
        rm -rf "$portable_dir" || true
      fi
      exit "$exit_status"
    }
    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    trap 'exit 129' HUP

    run_with_timeout() {
      local seconds="$1"
      local command_status=0
      local stdin_fd

      # Bash redirects stdin to /dev/null for background commands in a
      # non-interactive shell. Duplicate stdin first so pass-cli can still
      # read from the terminal for login prompts.
      if exec {stdin_fd}<&0; then
        run_pass_cli <&"$stdin_fd" {stdin_fd}>&- &
        command_pid=$!
        exec {stdin_fd}<&-
      else
        run_pass_cli &
        command_pid=$!
      fi
      (
        sleep "$seconds"
        kill -TERM "$command_pid" >/dev/null 2>&1 || true
        sleep 10
        pkill -KILL -P "$command_pid" >/dev/null 2>&1 || true
        kill -KILL "$command_pid" >/dev/null 2>&1 || true
      ) >/dev/null 2>&1 &
      watchdog_pid=$!
      disown "$watchdog_pid"

      wait "$command_pid" || command_status=$?
      command_pid=""
      pkill -KILL -P "$watchdog_pid" >/dev/null 2>&1 || true
      kill "$watchdog_pid" >/dev/null 2>&1 || true
      return "$command_status"
    }

    run_pass_cli() {
      if [[ -n "''${PORTABLE_PAT:-}" ]]; then
        if ! env PROTON_PASS_PERSONAL_ACCESS_TOKEN="$PORTABLE_PAT" PROTON_PASS_SESSION_DIR="$portable_dir" "$pass_cli" login >&2; then
          echo "ephemeral-pass-cli: unable to log in to Proton Pass" >&2
          return 1
        fi
        if ! public_key="$(env PROTON_PASS_PERSONAL_ACCESS_TOKEN="$PORTABLE_PAT" PROTON_PASS_SESSION_DIR="$portable_dir" "$pass_cli" item view "pass://Portable/SSH :: Portable/Public key")"; then
          echo "ephemeral-pass-cli: unable to read the portable SSH public key" >&2
          return 1
        fi
      else
        # The no-PAT branch keeps the existing persistent login. Use the
        # required item lookup as the session check, not `pass-cli info`.
        if ! public_key="$(env -u PROTON_PASS_PERSONAL_ACCESS_TOKEN "$pass_cli" item view "pass://Portable/SSH :: Portable/Public key")"; then
          if ! env -u PROTON_PASS_PERSONAL_ACCESS_TOKEN "$pass_cli" login >&2; then
            echo "ephemeral-pass-cli: unable to log in to Proton Pass" >&2
            return 1
          fi
          if ! public_key="$(env -u PROTON_PASS_PERSONAL_ACCESS_TOKEN "$pass_cli" item view "pass://Portable/SSH :: Portable/Public key")"; then
            echo "ephemeral-pass-cli: unable to read the portable SSH public key" >&2
            return 1
          fi
        fi
      fi

      if [[ -z "$public_key" ]] || [[ "$public_key" == *$'\n'* ]]; then
        echo "ephemeral-pass-cli: Proton Pass returned an invalid SSH public key" >&2
        return 1
      fi

      if [[ -n "''${PORTABLE_PAT:-}" ]]; then
        if ! env PROTON_PASS_PERSONAL_ACCESS_TOKEN="$PORTABLE_PAT" PROTON_PASS_SESSION_DIR="$portable_dir" "$pass_cli" ssh-agent load --vault-name Portable >&2; then
          echo "ephemeral-pass-cli: unable to load the portable SSH key" >&2
          return 1
        fi
        env PROTON_PASS_PERSONAL_ACCESS_TOKEN="$PORTABLE_PAT" PROTON_PASS_SESSION_DIR="$portable_dir" "$pass_cli" logout --force >&2 || true
        rm -rf "$portable_dir"
        portable_dir=""
      else
        if ! env -u PROTON_PASS_PERSONAL_ACCESS_TOKEN "$pass_cli" ssh-agent load --vault-name Portable >&2; then
          echo "ephemeral-pass-cli: unable to load the portable SSH key" >&2
          return 1
        fi
      fi

      printf '%s\n' "$public_key"
    }

    if [[ -z "''${EPHEMERAL_GIT_SESSION:-}" ]]; then
      echo "ephemeral-pass-cli: run this helper inside ephemeral-ssh-agent" >&2
      exit 1
    fi
    if [[ -n "''${PORTABLE_PAT:-}" ]]; then
      portable_dir="$(mktemp -d)"
      # The kernel-keyring key provider is broken on this host. pass-cli links
      # the persistent keyring into the session keyring, and the exe.dev kernel
      # then rejects the following KEYCTL_SEARCH with EACCES, so login fails
      # with NoStorageAccess(AccessDenied). Store the database key on the
      # filesystem instead. It lands in PROTON_PASS_SESSION_DIR, which here is
      # the mktemp portable_dir that cleanup() deletes after use, so the key
      # does not persist.
      export PROTON_PASS_KEY_PROVIDER=fs
    fi

    command_status=0
    run_with_timeout "''${EPHEMERAL_PASS_CLI_TIMEOUT:-300}" || command_status=$?
    cleanup "$command_status"
  '';
}
