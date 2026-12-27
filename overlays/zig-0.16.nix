# zig 0.16.0: the C backend emits calls such as
# zig_subo_u64(&t.f0, ...) where t.f0 is uintptr_t on Darwin (unsigned long)
# but the helper expects uint64_t (unsigned long long). Clang 23 treats
# -Wincompatible-pointer-types as an error by default, so the bootstrap
# stage fails to compile zig2.c on aarch64-darwin. The types have the same
# size and ABI on macOS, so keep the diagnostic as a warning for this build.
#
# Upstream cause: https://github.com/ziglang/zig/issues/14455
#
# TODO: remove once the pinned nixpkgs builds zig 0.16.0 on Clang 23 without
# this workaround (upstream C backend type fix or nixpkgs-supplied flag).
_final: prev: {
  zig_0_16 =
    if prev.stdenv.hostPlatform.isDarwin
    then
      prev.zig_0_16.overrideAttrs (old: {
        cmakeFlags =
          (old.cmakeFlags or [])
          ++ [
            (prev.lib.cmakeFeature "CMAKE_C_FLAGS" "-Wno-error=incompatible-pointer-types")
          ];
      })
    else prev.zig_0_16;
}
