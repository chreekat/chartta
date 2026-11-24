{
  description = "chartta MapLibre prototype: Android toolchain dev shell";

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
      # The jni package (pulled in by maplibre_native) compiles against API 35.
      jniPlatformVersion = "35";
      buildToolsVersion = "36.0.0";
      ndkVersion = "28.2.13676358";
      cmakeVersion = "3.22.1";

      androidComposition = pkgs.androidenv.composeAndroidPackages {
        platformVersions = [ platformVersion jniPlatformVersion ];
        buildToolsVersions = [ buildToolsVersion ];
        # platform-tools provides adb; "latest" is pinned by flake.lock.
        platformToolsVersion = "latest";
        cmdLineToolsVersion = "latest";
        # Only system images care about ABIs; none are included.
        includeSystemImages = false;
        includeEmulator = false;
        includeNDK = true;
        inherit ndkVersion;
        # The jni package builds its dartjni library with CMake; AGP picks this
        # version when a module pins none.
        includeCmake = true;
        cmakeVersions = [ cmakeVersion ];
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
          # For tool/crawl.dart, see sqliteLibrary below
          pkgs.sqlite
        ];

        ANDROID_HOME = sdkRoot;
        ANDROID_SDK_ROOT = sdkRoot;
        JAVA_HOME = pkgs.jdk17.home;
        # tool/ loads the system libsqlite3.so by bare name (its pubspec's
        # sqlite3 hook setting), which Nix never puts on the loader path.
        LD_LIBRARY_PATH = "${pkgs.sqlite.out}/lib";
        # The aapt2 Gradle downloads from Maven is dynamically linked and cannot
        # run on NixOS; point it at the Nix-patched one from build-tools.
        GRADLE_OPTS = "-Dorg.gradle.project.android.aapt2FromMavenOverride=${sdkRoot}/build-tools/${buildToolsVersion}/aapt2";
      };
    };
}
