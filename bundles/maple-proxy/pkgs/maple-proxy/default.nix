{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
}: let
  # Release tag of the Maple app. The proxy binary inside reports its own
  # version (0.6.4 at this pin); upstream ships both under the same tag.
  version = "3.4.14";

  # Per-platform release archives with the hashes published in the
  # release's maple-proxy-release-final.sha256 checksum file.
  sources = {
    x86_64-linux = {
      arch = "x86_64";
      hash = "sha256-AE3YCJVLpgbD1ggXMvLDVJ7FB0IgwYHbynvpJdJezdQ=";
    };
    aarch64-linux = {
      arch = "aarch64";
      hash = "sha256-Ti0q+OI8YypGYwVzZ7jEUe1ZbWK1dSpnTPAbxusDnMQ=";
    };
  };
  source =
    sources.${stdenv.hostPlatform.system}
    or (throw "maple-proxy: no release binary for ${stdenv.hostPlatform.system}");
in
  stdenv.mkDerivation {
    pname = "maple-proxy";
    inherit version;

    src = fetchurl {
      url = "https://github.com/MaplePrivacyLabs/Maple/releases/download/v${version}/maple-proxy-linux-${source.arch}.tar.gz";
      inherit (source) hash;
    };

    # The archive holds a single dynamically linked Rust binary. Patch its
    # interpreter and library paths so it runs on NixOS and foreign distros.
    nativeBuildInputs = [autoPatchelfHook];
    buildInputs = [stdenv.cc.cc.lib];

    sourceRoot = ".";
    dontBuild = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 maple-proxy $out/bin/maple-proxy
      runHook postInstall
    '';

    # Smoke-test the patched binary. autoPatchelfHook registers itself in
    # postFixupHooks, and runHook evaluates the postFixup variable before
    # those hooks, so append the check to the hook list from preFixup to
    # make it run after the interpreter is rewritten.
    preFixup = ''
      postFixupHooks+=("$out/bin/maple-proxy --version")
    '';

    meta = {
      description = "OpenAI-compatible local proxy for Maple Research";
      homepage = "https://maple.ai/docs/proxy";
      license = lib.licenses.mit;
      platforms = builtins.attrNames sources;
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      mainProgram = "maple-proxy";
    };
  }
