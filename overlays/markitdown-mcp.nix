# markitdown-mcp: the derivation is versioned after the markitdown monorepo
# tag (0.1.8), but the markitdown-mcp sub-package carries its own version
# (0.0.1a7 in src/markitdown_mcp/__about__.py). The pythonMetadataCheckPhase
# hook compares the two and aborts on the mismatch. The versions cannot be
# aligned locally, so skip the metadata check; the installed package itself
# is correct.
#
# Upstream tracking: https://github.com/NixOS/nixpkgs/issues/608011
#
# TODO: remove once nixpkgs versions markitdown-mcp after its own
# sub-package version (or otherwise satisfies the metadata check).
_final: prev: {
  markitdown-mcp = prev.markitdown-mcp.overridePythonAttrs (_old: {
    dontCheckPythonMetadata = true;
  });
}
