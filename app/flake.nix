{
  description = "chartta: Android toolchain dev shell";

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

      # SQLite's single-file amalgamation, built from nixpkgs' SQLite source, so
      # the flake pins the SQLite the app bundles; see the sqlite3 hook in
      # pubspec.yaml.
      sqliteAmalgamation = pkgs.stdenv.mkDerivation {
        pname = "sqlite-amalgamation";
        inherit (pkgs.sqlite) version src;
        nativeBuildInputs = [
          pkgs.unzip
          pkgs.tcl
        ];
        configurePhase = "./configure";
        buildPhase = "make sqlite3.c";
        installPhase = "mkdir -p $out && cp sqlite3.c sqlite3.h $out/";
      };

      # The maplibre_native plugin with patches/ applied; pubspec_overrides.yaml
      # points pub at the vendor/ copy the shellHook makes of it.
      maplibreNative = pkgs.stdenvNoCC.mkDerivation {
        pname = "maplibre_native";
        version = "0.4.0";
        src = pkgs.fetchurl {
          url = "https://pub.dev/api/archives/maplibre_native-0.4.0.tar.gz";
          hash = "sha256-UXgHPxoJYDKnqz4mpVBBgcOg/4DsOsfF69R/v3zrd24=";
        };
        # pub archives have no top-level directory.
        sourceRoot = ".";
        patches = [ ./patches/maplibre_native-map-waits-for-view-metrics.patch ];
        dontBuild = true;
        installPhase = "cp -r . $out && rm $out/env-vars";
      };

      # The labels' typeface, built from nixpkgs' Noto Sans Mono; the shellHook
      # links it at vendor/fonts for pubspec.yaml.
      charttaMono = pkgs.runCommand "chartta-mono" {
        nativeBuildInputs = [ (pkgs.python3.withPackages (ps: [ ps.fonttools ])) ];
      } ''
        mkdir -p $out
        python3 ${./tool/chartta_mono.py} \
          ${pkgs.noto-fonts}/share/fonts/noto/NotoSansMono.ttf \
          $out/CharttaMono-Bold.ttf
      '';

      # Drop the Linux-desktop and web engine artifacts; only Android is targeted.
      flutter = pkgs.flutter.override {
        supportedTargetFlutterPlatforms = [
          "universal"
          "android"
        ];
      };
    in
    {
      packages.${system}.chartta-mono = charttaMono;

      devShells.${system}.default = pkgs.mkShell {
        packages = [
          flutter
          androidSdk
          pkgs.jdk17
          # For run-hot.sh
          pkgs.watchexec
          # For ../bin/phone
          pkgs.python3
          # To look inside the app's database
          pkgs.sqlite
          # Compiles SQLite for the tests on this machine; see pubspec.yaml
          pkgs.clang
        ];

        ANDROID_HOME = sdkRoot;
        ANDROID_SDK_ROOT = sdkRoot;
        JAVA_HOME = pkgs.jdk17.home;
        # The aapt2 Gradle downloads from Maven is dynamically linked and cannot
        # run on NixOS; point it at the Nix-patched one from build-tools.
        GRADLE_OPTS = "-Dorg.gradle.project.android.aapt2FromMavenOverride=${sdkRoot}/build-tools/${buildToolsVersion}/aapt2";

        # Gradle wants a plugin's project directory writable, so vendor/ holds
        # a copy of the store path, replaced when the store path changes.
        shellHook = ''
          if [ "$(cat vendor/maplibre_native/.store-path 2>/dev/null)" != "${maplibreNative}" ]; then
            rm -rf vendor/maplibre_native
            mkdir -p vendor
            cp -r ${maplibreNative} vendor/maplibre_native
            chmod -R u+w vendor/maplibre_native
            echo "${maplibreNative}" > vendor/maplibre_native/.store-path
          fi
          ln -sfn ${sqliteAmalgamation} vendor/sqlite3
          ln -sfn ${charttaMono} vendor/fonts
        '';
      };
    };
}
