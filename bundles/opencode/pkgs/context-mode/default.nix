{
  lib,
  stdenvNoCC,
  fetchurl,
  makeWrapper,
  nodejs_24,
}:
stdenvNoCC.mkDerivation {
  pname = "context-mode";
  version = "2.2.20";

  src = fetchurl {
    url = "https://registry.npmjs.org/context-mode/-/context-mode-2.2.20.tgz";
    hash = "sha256-J7/RB1yBDtXGsQWGvITw7SHx9A4/U65lV1UOnlpzINM=";
  };

  # Unlike wiki-mcp (whose npm tarball is broken), context-mode's tarball is
  # the complete official release artifact: prebuilt esbuild bundles with
  # zero runtime dependencies, plus SHA256SUMS. Building from source would
  # add an esbuild toolchain for no benefit, so the tarball is installed
  # as-is and only the CLI entry point is wrapped.
  #
  # v2 requires Node >= 24.15 (it uses node:sqlite); nodejs_24 satisfies
  # this. The sandbox runner resolves its own runtime via process.execPath,
  # so the profile's older `node` is never used for context-mode work.
  #
  # OpenCode loads opencode/plugin.js as an in-process plugin (wired in
  # bundles/opencode/default.nix via cli.plugins). The plugin locates its
  # sibling bundles (server.mjs, run.mjs, search.mjs, hook.mjs) and
  # package.json relative to its own path, so the full tarball layout must
  # be preserved under lib/context-mode.
  #
  # v2 ships only three command skills (ctx-doctor, ctx-stats, ctx-upgrade).
  # Upstream ADR-0004 deleted the routing skill: routing text now ships in
  # the server instructions and tool descriptions. Re-check the skill mix
  # on every version bump (see check-updates.sh).
  sourceRoot = "package";

  nativeBuildInputs = [makeWrapper];

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib/context-mode $out/bin
    cp -r . $out/lib/context-mode/

    # CLI wrapper for `context-mode doctor` and friends. The OpenCode plugin
    # runs inside OpenCode's own runtime and does not use this wrapper.
    # nodejs_24 goes on PATH so CLI subprocesses also see a compatible Node.
    makeWrapper ${nodejs_24}/bin/node $out/bin/context-mode \
      --add-flags "$out/lib/context-mode/cli.mjs" \
      --prefix PATH : ${lib.makeBinPath [nodejs_24]}

    runHook postInstall
  '';

  postInstall = ''
    test -f $out/lib/context-mode/opencode/plugin.js
    test -f $out/lib/context-mode/server.mjs
    test -f $out/lib/context-mode/skills/ctx-doctor/SKILL.md
    test -f $out/lib/context-mode/skills/ctx-stats/SKILL.md
    test -f $out/lib/context-mode/skills/ctx-upgrade/SKILL.md
    $out/bin/context-mode --version | grep -q "$version"
  '';

  meta = {
    description = "Context window optimization plugin and MCP server for AI coding agents";
    homepage = "https://github.com/mksglu/context-mode";
    license = lib.licenses.elastic20;
    mainProgram = "context-mode";
    platforms = with lib.platforms; ["x86_64-linux" "aarch64-linux" "aarch64-darwin"];
  };
}
