# The formatter for the Haskell here, which nixpkgs does not have yet.
{ haskellPackages, haskell }:
let
  hackage =
    pkg: ver: sha256: arguments:
    haskell.lib.overrideCabal (haskellPackages.callHackageDirect { inherit pkg ver sha256; } arguments) {
      doCheck = false;
      doBenchmark = false;
      doHaddock = false;
      # Else ghc-lib-parser takes twice as long.
      enableLibraryProfiling = false;
    };
in
haskell.lib.justStaticExecutables (
  hackage "tilia" "0.3.2.0" "sha256-BvtGTv2sO36dh4ct0zhoQHEgyU4A75KfsSu/xzR6vAs=" {
    Cabal-syntax = haskellPackages.Cabal-syntax_3_16_1_0;
    # Of its benchmarks.
    lynceus = null;
    ghc-lib-parser =
      hackage "ghc-lib-parser" "9.14.1.20251220" "sha256-+ZtPe43asG2EjuRpuLU0r3Q3H3LqkkLRJQ28Y/o9nKM="
        { };
  }
)
