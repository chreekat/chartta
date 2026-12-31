{
  description = "chartta: the app in Haskell";

  # Without katdroid's cache, GHC is built anew.
  nixConfig = {
    extra-substituters = [ "https://katdroid.cachix.org" ];
    extra-trusted-public-keys = [ "katdroid.cachix.org-1:yoH55WQfq+OknjbmG/+jgN0qVg1RlIxcDyFGjhad55w=" ];
  };

  inputs.katdroid.url = "github:chreekat/katdroid";
  # For all but what runs on the phone, which katdroid builds from its own.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

  outputs =
    { nixpkgs, katdroid, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      inherit (katdroid.lib.${system}) haskellApp maplibre;

      # As the Flutter app has it.
      charttaMono =
        pkgs.runCommand "chartta-mono"
          { nativeBuildInputs = [ (pkgs.python3.withPackages (packages: [ packages.fonttools ])) ]; }
          ''
            mkdir $out
            python3 ${../app/tool/chartta_mono.py} ${pkgs.noto-fonts}/share/fonts/noto/NotoSansMono.ttf \
              $out/CharttaMono-Bold.ttf
          '';

      # As chartta.cabal has them.
      flags = [
        "-Wall"
        "-XGHC2024"
        "-XDuplicateRecordFields"
        "-XNoFieldSelectors"
        "-XOverloadedRecordDot"
        "-XOverloadedStrings"
      ];

      # The core's packages, of either machine's.
      packages = packages: [
        packages.aeson
        packages.direct-sqlite
        packages.directory
        packages.filepath
        packages.crypton
        packages.crypton-connection
        packages.crypton-x509
        packages.crypton-x509-store
        packages.data-default
        packages.http-client
        packages.http-client-tls
        packages.http-types
        packages.zlib
      ];

      app = appWith { };

      # The app under another name, ID and version, given what the manifest
      # says of the first two. An update goes on with the data of the app that
      # has its ID, if both are signed with one key.
      as =
        { name, id, label, debuggable ? false }:
        appWith {
          inherit name;
          # The Flutter app's own, so that Android lets either replace the other.
          versionCode = 1;
          manifest = pkgs.runCommand "AndroidManifest.xml" { } ''
            sed -e 's/package="net.chreekat.chartta.haskell"/package="${id}"/' \
              -e 's/android:name="\./android:name="net.chreekat.chartta.haskell./' \
              -e 's/android:label="chartta hs"/android:label="${label}"${pkgs.lib.optionalString debuggable " android:debuggable=\"true\""}/' \
              ${./AndroidManifest.xml} > $out
          '';
        };

      # Takes the Flutter app's place. For the phone it needs the key that that
      # one is signed with: `update.sign`.
      update = as {
        name = "chartta-update";
        id = "net.chreekat.chartta";
        label = "chartta";
      };

      # The same step, tried on a copy of the data in an app of its own: adb
      # reaches the data of the first, as it does the Flutter app's.
      rehearsal = {
        before = as {
          name = "chartta-rehearsal-before";
          id = "net.chreekat.chartta.rehearsal";
          label = "rehearsal before";
          debuggable = true;
        };
        after = as {
          name = "chartta-rehearsal-after";
          id = "net.chreekat.chartta.rehearsal";
          label = "rehearsal after";
        };
      };

      appWith = changed: haskellApp ({
        name = "chartta";
        # Later than the Flutter app's, or Android wouldn't take it as an update.
        versionCode = 2;
        versionName = builtins.head (builtins.match ".*\nversion: ([0-9.]+)\n.*" (builtins.readFile ./chartta.cabal));
        manifest = ./AndroidManifest.xml;
        java = ./java;
        haskell = ./src;
        # http-client's zlib is the C library, which would come as a shared one
        # with a name that an APK can't carry.
        packages =
          these:
          packages (
            these.extend (
              _: before: {
                zlib = pkgs.haskell.lib.compose.addBuildDepend before.zlib-clib (
                  pkgs.haskell.lib.compose.enableCabalFlag "bundled-c-zlib" before.zlib
                );
              }
            )
          );
        ghcFlags = flags;
        appResources = ./resources;
        appAssets = pkgs.runCommand "assets" { } ''
          mkdir -p $out/glyphs $out/licenses
          cp ${charttaMono}/CharttaMono-Bold.ttf $out
          cp -r --no-preserve=mode ${../app/assets/glyphs/NotoSansRegular} $out/glyphs/NotoSansRegular
          # MapLibre draws nothing of a tile that needs a range without a file.
          for i in $(seq 0 255); do
            range=$out/glyphs/NotoSansRegular/$((i * 256))-$((i * 256 + 255)).pbf
            [ -e "$range" ] || touch "$range"
          done
          cp -r ${maplibre.licenses} $out/licenses/maplibre
          # Of both typefaces.
          cp ${../app/assets/glyphs/OFL.txt} $out/licenses/Noto-OFL.txt
          cp ${../LICENSE} $out/licenses/chartta.txt
        '';
        androidLibraries = maplibre.libraries;
      } // changed);

      tilia = pkgs.callPackage ./nix/tilia.nix { };

      # This machine's GHC, with what the core and its tests need.
      ghc = pkgs.haskellPackages.ghcWithPackages (
        these:
        packages these
        ++ [
          these.network
          these.tasty
          these.tasty-hunit
          these.tasty-quickcheck
        ]
      );

      check-store = pkgs.runCommand "check-store" { nativeBuildInputs = [ ghc ]; } ''
        export LANG=C.UTF-8
        mkdir -p $out/bin
        ghc -i${./src} ${pkgs.lib.escapeShellArgs flags} -outputdir . -o $out/bin/check-store ${./tool/CheckStore.hs}
      '';

      # The files of this directory that cabal knows of.
      sources = pkgs.lib.fileset.toSource {
        root = ./..;
        fileset = pkgs.lib.fileset.unions [
          ../LICENSE
          ../app/test/elevation/taivaskero.pmtiles
          ../app/test/store/corpus
          ./LICENSE
          ./chartta.cabal
          ./tilia.toml
          ./src
          ./test
          ./tool
        ];
      };
    in
    {
      packages.${system} = {
        inherit (app)
          release
          development
          ghcid
          quick
          sign
          ;
        default = app.release;
        update = update.release;
        update-sign = update.sign;
        rehearsal-before = rehearsal.before.release;
        rehearsal-after = rehearsal.after.release;
        inherit check-store;
      };

      checks.${system} = {
        tests = pkgs.runCommand "tests" { nativeBuildInputs = [ ghc pkgs.cabal-install ]; } ''
          cp -r --no-preserve=mode ${sources} sources
          cd sources/haskell
          # Empty, for a cabal that asks no package index.
          export HOME=$TMPDIR CABAL_CONFIG=$TMPDIR/config
          touch $CABAL_CONFIG
          export LANG=C.UTF-8
          cabal test --offline --ghc-options=-Werror --test-show-details=direct
          touch $out
        '';

        format = pkgs.runCommand "format" { nativeBuildInputs = [ ghc tilia ]; } ''
          cp -r --no-preserve=mode ${sources} sources
          cd sources/haskell
          export LANG=C.UTF-8
          tilia check --no-cache --no-downloads --must-not-decline
          touch $out
        '';

        # Chartta.Drawing has the typeface's measures.
        typeface =
          pkgs.runCommand "typeface"
            { nativeBuildInputs = [ (pkgs.python3.withPackages (packages: [ packages.fonttools ])) ]; }
            ''
              python3 - <<'END'
              import re
              from fontTools.ttLib import TTFont

              font = TTFont("${charttaMono}/CharttaMono-Bold.ttf")
              em, lines = font["head"].unitsPerEm, font["hhea"]
              drawing = open("${./src/Chartta/Drawing.hs}").read()
              for name, units in {
                  "letterWidth": font["hmtx"]["A"][0],
                  "lineHeight": lines.ascent - lines.descent,
                  "lineAscent": lines.ascent,
              }.items():
                  said = float(re.search(rf"^{name} = \(\* ([0-9.]+)\)", drawing, re.M).group(1))
                  assert said == units / em, f"{name} is {units / em}"
              END
              touch $out
            '';
      };

      devShells.${system}.default = pkgs.mkShell {
        packages = [
          ghc
          pkgs.cabal-install
          tilia
        ];
      };
    };
}
