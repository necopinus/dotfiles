{
  alsa-lib,
  autoPatchelfHook,
  darwin,
  fetchurl,
  lib,
  libpulseaudio,
  libxcb,
  makeBinaryWrapper,
  opencode,
  ripgrep,
  stdenv,
  sysctl,
  unzip,
  wayland,
}: let
  version = "2.7.0";

  # Official release assets from https://github.com/anomalyco/opencode/releases.
  # Keep the version in sync with nixpkgs `opencode` so the schema in passthru
  # matches the binary; check-updates.sh reports new upstream releases.
  releases = {
    x86_64-linux = {
      asset = "opencode-linux-x64.tar.gz";
      hash = "sha256-2jB5rQqA+ixMdRrFoU4db3h38lKcvEF6A5/lY+cXHGA=";
    };
    aarch64-linux = {
      asset = "opencode-linux-arm64.tar.gz";
      hash = "sha256-Fe006/aCVqhrgIzL2Z0y6atlQYZIfAbYGZrLZi7bSYo=";
    };
    aarch64-darwin = {
      asset = "opencode-darwin-arm64.zip";
      hash = "sha256-JBuEajAIxrXKCR9Q2c7c/OvSGymNUem4PEUbsoIaBVw=";
    };
  };
in
  stdenv.mkDerivation {
    pname = "opencode-full";
    inherit version;

    # Nixpkgs builds opencode with --skip-web-ui, so its server returns 404 for
    # the browser UI at `/`. The official release binary embeds those assets.
    # Upstream report: https://github.com/NixOS/nixpkgs/issues/607511
    src = fetchurl {
      url = "https://github.com/anomalyco/opencode/releases/download/v${version}/${releases.${stdenv.hostPlatform.system}.asset}";
      inherit (releases.${stdenv.hostPlatform.system}) hash;
    };

    nativeBuildInputs =
      [
        makeBinaryWrapper
        unzip
      ]
      ++ lib.optional stdenv.hostPlatform.isLinux autoPatchelfHook
      ++ lib.optional stdenv.hostPlatform.isDarwin darwin.autoSignDarwinBinariesHook;

    buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
      alsa-lib
      libpulseaudio
      libxcb
      stdenv.cc.cc.lib
      wayland
    ];

    sourceRoot = ".";

    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 opencode $out/bin/opencode
      runHook postInstall
    '';

    postFixup = ''
      wrapProgram $out/bin/opencode \
        --set OPENCODE_DISABLE_AUTOUPDATE true \
        --suffix PATH : ${lib.makeBinPath ([ripgrep] ++ lib.optional stdenv.hostPlatform.isDarwin sysctl)} ${
        lib.optionalString stdenv.hostPlatform.isLinux ''
          --prefix LD_LIBRARY_PATH : ${
            lib.makeLibraryPath [
              alsa-lib
              libpulseaudio
              libxcb
              stdenv.cc.cc.lib
              wayland
            ]
          }
        ''
      }
    '';

    inherit (opencode) passthru;

    meta =
      opencode.meta
      // {
        description = "OpenCode AI coding agent with embedded web UI assets";
        sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      };
  }
