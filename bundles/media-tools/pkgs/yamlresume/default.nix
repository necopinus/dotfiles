{
  lib,
  buildNpmPackage,
  fetchurl,
  makeFontsConf,
  makeWrapper,
  fontconfig,
  libertine,
  noto-fonts-cjk-sans-static,
  noto-fonts-cjk-serif-static,
  texliveSmall,
  typst,
}: let
  # TeX environment for PDF output. yamlresume shells out to xelatex
  # (tectonic is only probed as a fallback), and scheme-small covers the
  # common packages (fontspec, geometry, hyperref, ...). The extras are
  # the moderncv class, the jake template's latex-extra packages, ctex
  # for CJK resumes, both fontawesome versions the templates probe for,
  # and the babel packs for every non-English locale yamlresume supports
  # (es, fr, nb, nl, de, id, it, pt-BR). Dependencies between TeX packages
  # resolve automatically here.
  texlive = texliveSmall.withPackages (
    ps: [
      ps.moderncv
      ps.changepage
      ps.enumitem
      ps.titlesec
      ps.ctex
      ps.fontawesome5
      ps.fontawesome7
      ps.babel-spanish
      ps.babel-french
      ps.babel-norsk
      ps.babel-dutch
      ps.babel-german
      ps.babel-indonesian
      ps.babel-italian
      ps.babel-portuges
    ]
  );

  # Fonts the LaTeX renderer probes for by name (\IfFontExistsTF): Linux
  # Libertine O as the main font, Noto Serif/Sans CJK SC for CJK resumes.
  # The static Noto CJK packages are required: the variable-font TTCs in
  # noto-fonts-cjk-{sans,serif} make xdvipdfmx fail with "Invalid TTC
  # index number" when embedding them. makeFontsConf extends the stock
  # fontconfig config with these store paths while keeping the host's
  # font directories visible, so resumes using other installed fonts
  # still render.
  fontsConf = makeFontsConf {
    fontDirectories = [
      libertine
      noto-fonts-cjk-sans-static
      noto-fonts-cjk-serif-static
    ];
  };
in
  buildNpmPackage (finalAttrs: {
    pname = "yamlresume";
    version = "0.20.0";

    # The npm registry tarball ships a prebuilt dist/, which avoids
    # vendoring the upstream pnpm monorepo (cli + 4 workspace deps).
    src = fetchurl {
      url = "https://registry.npmjs.org/yamlresume/-/yamlresume-${finalAttrs.version}.tgz";
      hash = "sha256-1DBOsX4sQJvQGUC5dWcIMd7jaQJY8DAvFe2E44ieWmk=";
    };

    # The tarball has no lockfile, and its devDependencies reference the
    # unpublished workspace package @yamlresume/testing. Both vendored
    # files are generated from the tarball's manifest with devDependencies
    # and scripts removed (dist/ is prebuilt, so neither is used); see
    # check-updates.sh for the regeneration steps.
    #
    # The vendored manifest carries npm overrides for two transitive
    # security floors that js-beautify and editorconfig do not yet accept.
    # Keep these at or above when regenerating, and drop the overrides once
    # upstream's dependency tree resolves the fixed versions without them:
    #
    #   minimatch >= 11.0.25 (GHSA-g3hv-75wg-m249, GHSA-3924-r96c-gp9w,
    #                         GHSA-2mvf-44v5-7m6v, GHSA-49wm-jrhm-7jr8,
    #                         GHSA-p9q2-3w37-w9wr)
    #   glob      >= 15.0.5  (GHSA-3g3m-2fjr-6pw4, GHSA-qxr8-q827-836c,
    #                         GHSA-c6wh-w8c3-cv3g, GHSA-hp5p-9wvv-f553,
    #                         GHSA-c2rc-mfgr-7g6v, GHSA-ph72-6qx5-m2gq)
    postPatch = ''
      cp ${./package.json} package.json
      cp ${./package-lock.json} package-lock.json
    '';

    npmDepsHash = "sha256-oW/lJgRYqxSVNWvF9lQ0BIy2Zm6+bj7H+e6M1PFg6zI=";

    dontNpmBuild = true;

    nativeBuildInputs = [makeWrapper];

    # Fold the runtime environment into the wrapper so the binary is
    # self-contained: xelatex + fc-list + typst on PATH, and a fontconfig
    # file that makes the required fonts resolvable (both xelatex and typst
    # discover fonts through fontconfig). @yamlresume/node rejects typst
    # older than 0.13.0; the pinned nixpkgs provides 0.15.1. HTML,
    # Markdown, and DOCX output are pure JavaScript and need nothing extra.
    postInstall = ''
      wrapProgram $out/bin/yamlresume \
        --prefix PATH : ${lib.makeBinPath [texlive fontconfig typst]} \
        --set FONTCONFIG_FILE ${fontsConf}
      $out/bin/yamlresume --version | grep -qx '${finalAttrs.version}'
    '';

    meta = {
      description = "Resumes as code in YAML";
      homepage = "https://yamlresume.dev";
      license = lib.licenses.mit;
      mainProgram = "yamlresume";
      platforms = with lib.platforms; ["x86_64-linux" "aarch64-linux" "aarch64-darwin"];
    };
  })
