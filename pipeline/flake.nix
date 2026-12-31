{
  description = "chartta pipeline: Dart tools that turn official map data into the app's archives";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        packages = [
          pkgs.dart
          # bin/crawl.dart runs `pmtiles convert` on its MBTiles output.
          pkgs.pmtiles
          # bin/contours.dart traces the lines with gdal_contour and tiles them.
          pkgs.gdal
          pkgs.tippecanoe
          # See LD_LIBRARY_PATH.
          pkgs.sqlite
        ];
        # The sqlite3 package loads the system libsqlite3.so by bare name
        # (pubspec.yaml's hook setting), which Nix never puts on the loader path.
        LD_LIBRARY_PATH = "${pkgs.sqlite.out}/lib";
      };
    };
}
