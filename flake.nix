{
  description = "chartta: the Haskell core and the native shells around it";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  # Holds what no public cache does, the GHC that cross-compiles to Android
  # above all; bin/cache-push fills it.
  nixConfig = {
    extra-substituters = [ "https://chartta.cachix.org" ];
    extra-trusted-public-keys = [ "chartta.cachix.org-1:ilrXGZihck8C7S5kP3F6UWBuGurs2tWb2mpBt2THslw=" ];
  };

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        # The Android SDK and NDK and their license are unfree; a flake does
        # not inherit the user's nixpkgs config.
        config.allowUnfree = true;
        config.android_sdk.accept_license = true;
      };
      haskellPackages = pkgs.haskellPackages;
      core = haskellPackages.callCabal2nix "chartta-core" ./core { };

      android = import ./android/core.nix { inherit pkgs; };

      # Must match compileSdk and buildToolsVersion in android/app/build.gradle.kts;
      # AGP cannot install missing pieces into the Nix store.
      platformVersion = "37.2";
      buildToolsVersion = "37.0.0";
      androidSdk =
        (pkgs.androidenv.composeAndroidPackages {
          platformVersions = [ platformVersion ];
          buildToolsVersions = [ buildToolsVersion ];
          platformToolsVersion = "latest";
          cmdLineToolsVersion = "latest";
          includeSystemImages = false;
          includeEmulator = false;
          includeNDK = false;
        }).androidsdk;
      sdkRoot = "${androidSdk}/libexec/android-sdk";
    in
    {
      packages.${system} = {
        inherit core;
        # libchartta-core.so for the phone; android/link-core.sh puts it
        # where Gradle looks.
        core-android = android.coreLibrary;
      };

      devShells.${system}.default = haskellPackages.shellFor {
        packages = _: [ core ];
        nativeBuildInputs = [
          pkgs.cabal-install
          # For ../bin/cache-push
          pkgs.cachix
          androidSdk
          pkgs.jdk17
          pkgs.gradle_9
        ];

        ANDROID_HOME = sdkRoot;
        ANDROID_SDK_ROOT = sdkRoot;
        JAVA_HOME = pkgs.jdk17.home;
        # The aapt2 Gradle downloads from Maven is dynamically linked and cannot
        # run on NixOS; point it at the Nix-patched one from build-tools.
        GRADLE_OPTS = "-Dorg.gradle.project.android.aapt2FromMavenOverride=${sdkRoot}/build-tools/${buildToolsVersion}/aapt2";
      };
    };
}
