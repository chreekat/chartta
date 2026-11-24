{
  description = "chartta flutter_map prototype: Android dev shell";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        # The Android SDK and its license are unfree; a flake does not inherit
        # the user's nixpkgs config.
        config.allowUnfree = true;
        config.android_sdk.accept_license = true;
      };

      # Must match the defaults of the Flutter Gradle plugin (FlutterExtension.kt
      # in the SDK), which android/app/build.gradle.kts uses as compileSdk and
      # ndkVersion; AGP cannot install missing pieces into the Nix store.
      platformVersion = "36";
      buildToolsVersion = "36.0.0";
      ndkVersion = "28.2.13676358";

      androidComposition = pkgs.androidenv.composeAndroidPackages {
        platformVersions = [
          platformVersion
          # The jni plugin (via path_provider_android 2.3) compiles against SDK 35.
          "35"
        ];
        buildToolsVersions = [ buildToolsVersion ];
        # platform-tools provides adb; "latest" is pinned by flake.lock.
        platformToolsVersion = "latest";
        cmdLineToolsVersion = "latest";
        # Only system images care about ABIs; none are included.
        includeSystemImages = false;
        includeEmulator = false;
        includeNDK = true;
        inherit ndkVersion;
        # The jni plugin builds its C++ side with CMake and pins this version.
        includeCmake = true;
        cmakeVersions = [ "3.22.1" ];
        # Accept every license the SDK repository carries, not just the ones the
        # included packages need: the store is read-only, so `sdkmanager --licenses`
        # can never record an acceptance itself.
        extraLicenses = [
          "android-googletv-license"
          "android-googlexr-license"
          "android-sdk-arm-dbt-license"
          "android-sdk-preview-license"
          "google-gdk-license"
          "intel-android-extra-license"
          "intel-android-sysimage-license"
          "microxr-sysimage-license"
          "mips-android-sysimage-license"
        ];
      };
      androidSdk = androidComposition.androidsdk;
      sdkRoot = "${androidSdk}/libexec/android-sdk";

      # Drop the Linux-desktop and web engine artifacts; only Android is targeted.
      flutter = pkgs.flutter.override {
        supportedTargetFlutterPlatforms = [
          "universal"
          "android"
        ];
      };
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        packages = [
          flutter
          androidSdk
          pkgs.jdk17
          # For run-hot.sh
          pkgs.watchexec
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
