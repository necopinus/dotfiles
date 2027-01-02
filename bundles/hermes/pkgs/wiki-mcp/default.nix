{
  lib,
  buildNpmPackage,
  fetchFromGitHub,
  nodejs,
}:
buildNpmPackage {
  pname = "wiki-mcp";
  version = "1.0.0-unstable-2026-04-12";

  src = fetchFromGitHub {
    owner = "Mohan-Kumar-Swamynathan";
    repo = "wiki-mcp";
    rev = "f38566cedecc16392ffdcdb192fae5a7c82de167";
    hash = "sha256-Tvgo4U1GqprCOHNPfIHZUoRj6zpz46BYQomqhE8aKyw=";
  };

  # The published npm tarball omits `dist` entirely (its `files` allowlist
  # excludes it), so the build has to be fixed up locally. The lockfile is
  # vendored from the pinned revision (upstream commits one; npm confirms it
  # satisfies the patched manifest) so npmDepsHash and the security floors
  # below only move on a deliberate refresh.
  #
  # 1. Vendor a package-lock.json generated from the pinned commit with
  #    `npm install --package-lock-only`, so npmDepsHash stays reproducible.
  #
  # 2. Add `dist` to package.json `files`, otherwise buildNpmPackage's
  #    install phase (which copies only what `npm pack` would include)
  #    produces a package with no compiled code.
  #
  # 3. Inject a shebang into the entry point so the bin npm wires up is
  #    actually executable; esbuild preserves it through the tsup build.
  #
  # Security patches against the pinned commit. Each names the advisory it
  # fixes and the condition that makes it obsolete; check both on every
  # upstream dependency bump (see check-updates.sh):
  #
  # - 0001-security-readability-0.6.0.patch:
  #   @mozilla/readability ^0.5.0 -> ^0.6.0 (CVE-2025-2792);
  #   drop once upstream requires @mozilla/readability >= 0.6.0.
  #
  # - 0002-security-vitest4-tsup8-esbuild-override.patch:
  #   vitest ^2.0.0 -> ^4.1.12 (CVE-2026-47429, CVE-2026-84373, and the
  #   @vitest/mocker advisories GHSA-qxg6-89mg-rqv8 and GHSA-xp26-3454-mjgp),
  #   tsup ^8.0.0 -> ^8.5.1 (fixes the vulnerable vite and esbuild chains:
  #   CVE-2026-53571, CVE-2026-53632, GHSA-67mh-4wv8-2f99),
  #   plus an npm overrides entry forcing esbuild >= 0.28.1
  #   (GHSA-g7r4-m6w7-qqqr, a build-time-only concern);
  #   drop once upstream requires vitest >= 4.1.12 and tsup >= 8.5.1 with
  #   esbuild >= 0.28.1 reachable in its dependency tree.
  #
  # - 0003-security-minimatch-11.0.25.patch:
  #   @typescript-eslint/typescript-estree minimatch ^10.2.2 -> ^11.0.25
  #   (GHSA-g3hv-75wg-m249, GHSA-3924-r96c-gp9w, GHSA-2mvf-44v5-7m6v,
  #   GHSA-49wm-jrhm-7jr8, GHSA-p9q2-3w37-w9wr), without changing ESLint's
  #   unaffected minimatch 3.x dependencies; drop once upstream's dependency
  #   tree resolves minimatch >= 11.0.25 without an override.
  #
  # - 0004-security-parse5-8.1.1.patch:
  #   overrides.parse5 ^8.1.1 (GHSA-wp8c-jm64-5g84, CVE-2026-133245).
  #   jsdom 25 declares parse5 ^7.1.2, so the fix is out of range and needs
  #   an override. parse5 8 is ESM-only; jsdom 25 loads it via require(esm),
  #   which needs Node ^20.19 || ^22.12 || >=24. The pinned nodejs satisfies
  #   this, and postBuild smoke-tests the jsdom path because htmlToText's
  #   silent regex fallback would otherwise mask a broken parser. Drop once
  #   upstream's tree resolves parse5 >= 8.1.1 without an override
  #   (jsdom >= 31.1.0 declares parse5 ^8.1.1).
  #
  # The patches touch only package.json; the vendored lockfile below is
  # regenerated from the patched manifest.
  #
  # The lockfile also carries security floors for transitive deps that no
  # patch names. Each floor already fits inside its parent's declared
  # semver range, so nothing is overridden: the pin only holds until the
  # lockfile is regenerated. Keep these at or above when regenerating:
  #
  #   body-parser       >= 2.4.0  (GHSA-27r3-jxmh-p828)
  #   zod               >= 4.6.6   (GHSA-mrhx-c7xc-m3w5)
  #   fast-uri          >= 3.1.9   (GHSA-w74x-v6f9-j3xg, GHSA-xhq7-xmqj-769h,
  #                                 GHSA-wjr9-j795-jxcr, GHSA-333x-w4r6-6crp)
  #   ip-address        >= 10.7.4  (GHSA-rxp7-6hxx-x8q5)
  #   hono              >= 4.13.26 (GHSA-4m76-xfj5-7975, GHSA-h7mg-cq63-vhpq,
  #                                 GHSA-3gg2-335m-rxc6, GHSA-46wx-v44x-9hh2,
  #                                 GHSA-4h7h-rv7c-7m2v, GHSA-fchq-xxfc-3c5m)
  #   @hono/node-server >= 2.1.6   (GHSA-qv5m-9pm6-hqp3, GHSA-jpvv-r467-5p4w)
  #   cross-spawn       >= 7.1.1   (GHSA-ghv9-86vm-4v8m, GHSA-m6qr-m48x-3xhh,
  #                                 GHSA-w3gc-668g-rf8f)
  #   minimatch         >= 11.0.25 (GHSA-3924-r96c-gp9w, GHSA-2mvf-44v5-7m6v,
  #                                 GHSA-49wm-jrhm-7jr8, GHSA-p9q2-3w37-w9wr)
  #   ws                >= 8.23.2  (GHSA-w7p6-25gg-jppr, GHSA-rx28-c24h-x234)
  patches = [
    ./0001-security-readability-0.6.0.patch
    ./0002-security-vitest4-tsup8-esbuild-override.patch
    ./0003-security-minimatch-11.0.25.patch
    ./0004-security-parse5-8.1.1.patch
  ];

  postPatch = ''
    cp ${./package-lock.json} package-lock.json
    # npm-deps runs this phase without Node.js on PATH.
    ${nodejs}/bin/node -e '
      const fs = require("fs");
      const manifest = JSON.parse(fs.readFileSync("package.json", "utf8"));
      manifest.files = Array.isArray(manifest.files) ? manifest.files : [];
      if (!manifest.files.includes("dist")) manifest.files.push("dist");
      fs.writeFileSync("package.json", JSON.stringify(manifest, null, 2));
      const entry = "src/index.ts";
      const source = fs.readFileSync(entry, "utf8");
      if (!source.startsWith("#!")) {
        fs.writeFileSync(entry, "#!/usr/bin/env node\n" + source);
      }
    '
    head -1 src/index.ts | grep -q '^#!/usr/bin/env node'
  '';

  postBuild = ''
    test -f dist/index.js
    # Prove the real jsdom/parse5 path works under the build's Node.
    # htmlToText's silent regex fallback would otherwise mask a broken
    # parse5 (see patch 0004: parse5 8 is ESM-only, loaded via require(esm)).
    ${nodejs}/bin/node -e '
      const { JSDOM } = require("jsdom");
      const dom = new JSDOM("<p>Hello <strong>parse5</strong></p>");
      const text = dom.window.document.body.textContent;
      if (text !== "Hello parse5") {
        throw new Error("jsdom/parse5 smoke test failed: " + text);
      }
      dom.serialize();
    '
  '';

  postInstall = ''
    test -x $out/bin/wiki-mcp
  '';

  npmDepsHash = "sha256-GHaG2qCDpM74CD3hOjcySnDROV2l2mvLhTnsI/UCq0Y=";

  meta = {
    description = "MCP server for Wikipedia and Wikidata APIs";
    homepage = "https://github.com/Mohan-Kumar-Swamynathan/wiki-mcp";
    license = lib.licenses.mit;
    mainProgram = "wiki-mcp";
    platforms = with lib.platforms; ["x86_64-linux" "aarch64-linux" "aarch64-darwin"];
  };
}
