{
  description = "Whether MapLibre's Android library draws chartta's map fast enough: a trial, not a part of chartta";

  # Without katdroid's cache, GHC is built anew.
  nixConfig = {
    extra-substituters = [ "https://katdroid.cachix.org" ];
    extra-trusted-public-keys = [ "katdroid.cachix.org-1:yoH55WQfq+OknjbmG/+jgN0qVg1RlIxcDyFGjhad55w=" ];
  };

  inputs.katdroid.url = "github:chreekat/katdroid/trial-rts";
  inputs.nixpkgs.follows = "katdroid/nixpkgs";

  outputs =
    { nixpkgs, katdroid, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      inherit (pkgs) lib;
      charttaMono = pkgs.runCommand "chartta-mono" { nativeBuildInputs = [ (pkgs.python3.withPackages (ps: [ ps.fonttools ])) ]; } ''
        mkdir -p $out
        python3 ${../app/tool/chartta_mono.py} ${pkgs.noto-fonts}/share/fonts/noto/NotoSansMono.ttf $out/CharttaMono-Bold.ttf
      '';
      app = katdroid.lib.${system}.haskellApp {
        name = "chartta-map-trial";
        manifest = ./AndroidManifest.xml;
        java = ./java;
        haskell = ./haskell;
        packages = packages: [ packages.directory ];
        appResources = ./resources;
        appAssets = pkgs.runCommand "assets" { } ''
          cp -r --no-preserve=mode ${./assets} $out
          cp ${charttaMono}/CharttaMono-Bold.ttf $out
          mkdir -p $out/glyphs
          cp -r --no-preserve=mode ${../app/assets/glyphs/NotoSansRegular} $out/glyphs/NotoSansRegular
          # Else MapLibre draws nothing of a tile that needs one of them.
          for i in $(seq 0 255); do
            range=$out/glyphs/NotoSansRegular/$((i * 256))-$((i * 256 + 255)).pbf
            [ -e "$range" ] || touch "$range"
          done
        '';
        androidLibraries = map (
          { url, hash }:
          pkgs.fetchurl {
            urls = [
              (builtins.replaceStrings [ "https://repo1.maven.org/" ] [ "https://maven-central.storage-download.googleapis.com/" ] url)
              url
            ];
            inherit hash;
          }
        ) (lib.importJSON "${katdroid}/test/map/libraries.json");
      };
    in
    {
      packages.${system} = {
        inherit (app) release development;
        moves = pkgs.runCommand "moves" { } ''
          mkdir -p $out/bin
          ${katdroid.packages.${system}.cc}/bin/aarch64-unknown-linux-android-cc -O2 -Wall ${./moves.c} -o $out/bin/moves
        '';
      };
    };
}
