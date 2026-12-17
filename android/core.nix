# The Haskell core built for the phone.
{ pkgs }:
let
  cross = pkgs.pkgsCross.aarch64-android-prebuilt;
  core = cross.haskellPackages.callCabal2nix "chartta-core" ../core { };
  ghc = cross.haskellPackages.ghcWithPackages (_: [ core ]);
in
{
  # One shared library holding the core, everything it depends on and GHC's
  # runtime, with the JNI entry points the shell calls. Cabal builds no
  # foreign library for Android, so GHC links it here.
  coreLibrary = pkgs.runCommand "libchartta-core" { nativeBuildInputs = [ ghc ]; } ''
    mkdir -p $out/lib build
    ${cross.stdenv.hostPlatform.config}-ghc \
      -shared -threaded -no-hs-main -O1 \
      -package chartta-core \
      -outputdir build \
      -optl-Wl,-soname,libchartta-core.so \
      -o $out/lib/libchartta-core.so \
      ${../core/cbits/jni.c}
    # GHC's integers are GMP's, which Android does not have.
    cp -L ${cross.gmp}/lib/libgmp.so $out/lib/
    chmod u+w $out/lib/libchartta-core.so
    ${cross.stdenv.cc.bintools}/bin/${cross.stdenv.cc.targetPrefix}objcopy --strip-unneeded $out/lib/libchartta-core.so
  '';
}
