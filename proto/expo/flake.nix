{
  description = "chartta Expo prototype";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };

      # Only the standalone-APK shell needs the (unfree) Android SDK.
      pkgsAndroid = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
        config.android_sdk.accept_license = true;
      };
      # Versions from node_modules/react-native/gradle/libs.versions.toml
      # (compileSdk, buildTools, ndkVersion) and ReactAndroid/build.gradle.kts (cmake).
      androidComposition = pkgsAndroid.androidenv.composeAndroidPackages {
        platformVersions = [ "37" ];
        # 36.0.0: Expo's library modules leave buildToolsVersion unset and get AGP 9.2's default
        buildToolsVersions = [ "36.0.0" "37.0.0" ];
        includeNDK = true;
        ndkVersions = [ "27.1.12297006" ];
        # 3.22.1: AGP's default for modules that pin none (expo-modules-core); 3.30.5: ReactAndroid's pin
        cmakeVersions = [ "3.22.1" "3.30.5" ];
      };
      androidSdk = androidComposition.androidsdk;
      androidHome = "${androidSdk}/libexec/android-sdk";

      jsTools = [
        pkgs.nodejs_22
        # Metro falls back to node's fs.watch without it, which misses edits on large trees
        pkgs.watchman
      ];
    in
    {
      devShells.${system} = {
        # Expo Go loop: no Android SDK needed.
        default = pkgs.mkShell {
          packages = jsTools;
        };

        # Local standalone APK: `npx expo prebuild` + Gradle. See README.
        android = pkgsAndroid.mkShell {
          packages = jsTools ++ [
            pkgsAndroid.jdk17
            androidSdk
          ];
          ANDROID_HOME = androidHome;
          ANDROID_SDK_ROOT = androidHome;
          JAVA_HOME = pkgsAndroid.jdk17.home;
          # Gradle's Maven-fetched aapt2 is dynamically linked and cannot run on NixOS; use the SDK's.
          GRADLE_OPTS = "-Dorg.gradle.project.android.aapt2FromMavenOverride=${androidHome}/build-tools/37.0.0/aapt2";
        };
      };
    };
}
