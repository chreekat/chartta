# The Haskell core built for the phone.
{ pkgs }:
let
  cross = pkgs.pkgsCross.aarch64-android-prebuilt;
in
{
  coreLibrary = cross.haskellPackages.callCabal2nix "chartta-core" ../core { };
}
