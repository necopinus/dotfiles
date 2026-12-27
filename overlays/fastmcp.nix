# fastmcp 3.4.7: test_storage_data_structure compares the stored OAuth
# client against a snapshot that predates the `issuer` field added by the
# mcp SDK 2.x, so it fails with "Left contains 1 more item: {'issuer': None}".
# The library is fine; only the test snapshot is stale. mcp-nixos depends on
# fastmcp, so it (and the exedev and hermes targets) cannot build either.
#
# Upstream report: https://github.com/NixOS/nixpkgs/issues/607352
#
# TODO: remove once the pinned nixpkgs builds fastmcp without this failure
# (a release with the issuer-aware test, or an upstream disabledTests entry).
_final: prev: {
  python314 = prev.python314.override (old: {
    packageOverrides =
      prev.lib.composeExtensions (old.packageOverrides or (_: _: {}))
      (_pyFinal: pyPrev: {
        fastmcp = pyPrev.fastmcp.overridePythonAttrs (old: {
          disabledTests =
            (old.disabledTests or [])
            ++ [
              "test_storage_data_structure"
            ];
        });
      });
  });
}
