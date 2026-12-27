# tables (PyTables) 3.11.1: the Blosc2 HDF5 filter reports a precomputed
# buffer-size guess instead of the real size of the compressed frame.
# HDF5 >= 2.2.0 (nixpkgs ships 2.3.0) validates the pipeline and rejects
# writes whose frame is larger than the guess, so 44 Blosc2 tests fail with
# "np.False_ is not true". This is a real data-corruption bug, not a stale
# test, so apply the upstream fix rather than disabling tests. The patch is
# the blosc2_filter.c hunk of the upstream commit below, restricted with
# `includes` to skip the unrelated CI changes.
#
# Upstream fix: https://github.com/NixOS/nixpkgs/pull/607424
# (merged to nixpkgs master; not yet in the pinned revision)
#
# TODO: remove once the pinned nixpkgs carries PR #607424.
_final: prev: {
  python314 = prev.python314.override (old: {
    packageOverrides =
      prev.lib.composeExtensions (old.packageOverrides or (_: _: {}))
      (_pyFinal: pyPrev: {
        tables = pyPrev.tables.overridePythonAttrs (old: {
          patches =
            (old.patches or [])
            ++ [
              (prev.fetchpatch {
                name = "blosc2-filter-buffer-size.patch";
                url = "https://github.com/PyTables/PyTables/commit/ff91a0d31b3906f3b9001dfb822c33eca7d575b0.patch";
                includes = ["hdf5-blosc2/src/blosc2_filter.c"];
                hash = "sha256-Ks5lBVo3rKMiU5yAfVG2e4yXfH7XJpk1dKJ1zDXykdg=";
              })
            ];
        });
      });
  });
}
