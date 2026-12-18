{
  pkgs,
  config,
  lib,
  ...
}: let
  localPkgs = {
    yamlresume = pkgs.callPackage ./pkgs/yamlresume {};
  };
in {
  home.packages = with pkgs;
    [
      #### Installed on both Linux and macOS ####
      wrtag # REQUIRES: rsgain
      localPkgs.yamlresume
    ]
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      libgourou # Broken on macOS as of 2026-06-09
    ]
    ++ lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
      xld # No longer available through Homebrew as of 2026-09-01

      #### Installed at the system level on Linux ####
      ffmpeg
      flac
      imagemagick
      libjpeg
      optipng
      pdftk
      poppler-utils
      rsgain
    ];

  # We don't use the system version of yt-dlp on Linux, as having an
  # up-to-date package is *really* important!
  #
  programs.yt-dlp.enable = true;

  # Convenience aliases
  #
  xdg.configFile."bash/rc.d/media-tools.sh" = {
    enable = config.programs.bash.enable;
    text = ''
      alias wrtag="${pkgs.wrtag}/bin/wrtag -addon replaygain -path-format '${config.home.homeDirectory}/_wrtag/{{ .Release.Title | safepathUnicode }}{{ with disambiguation .Release }} ({{ . | safepathUnicode }}){{ end }} ({{ .Release.ReleaseGroup.FirstReleaseDate.Year }})/{{ pad0 2 .Track.Position }} {{ if isCompilation .Release.ReleaseGroup }}{{ artistsString .Track.Artists | safepathUnicode }} - {{ end }}{{ .Track.Title | safepathUnicode }}{{ .Ext }}'"
    '';
  };
  xdg.configFile."zsh/rc.d/media-tools.zsh" = {
    enable = config.programs.zsh.enable;
    text = ''
      alias wrtag="${pkgs.wrtag}/bin/wrtag -addon replaygain -path-format '${config.home.homeDirectory}/_wrtag/{{ .Release.Title | safepathUnicode }}{{ with disambiguation .Release }} ({{ . | safepathUnicode }}){{ end }} ({{ .Release.ReleaseGroup.FirstReleaseDate.Year }})/{{ pad0 2 .Track.Position }} {{ if isCompilation .Release.ReleaseGroup }}{{ artistsString .Track.Artists | safepathUnicode }} - {{ end }}{{ .Track.Title | safepathUnicode }}{{ .Ext }}'"
    '';
  };
  xdg.configFile."fish/rc.d/media-tools.fish" = {
    enable = config.programs.fish.enable;
    text = ''
      alias wrtag "${pkgs.wrtag}/bin/wrtag -addon replaygain -path-format '${config.home.homeDirectory}/_wrtag/{{ .Release.Title | safepathUnicode }}{{ with disambiguation .Release }} ({{ . | safepathUnicode }}){{ end }} ({{ .Release.ReleaseGroup.FirstReleaseDate.Year }})/{{ pad0 2 .Track.Position }} {{ if isCompilation .Release.ReleaseGroup }}{{ artistsString .Track.Artists | safepathUnicode }} - {{ end }}{{ .Track.Title | safepathUnicode }}{{ .Ext }}'"
    '';
  };
}
