{
  description = "chartta: the Haskell core and the native shells around it";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      haskellPackages = pkgs.haskellPackages;
      core = haskellPackages.callCabal2nix "chartta-core" ./core { };
    in
    {
      packages.${system}.core = core;

      devShells.${system}.default = haskellPackages.shellFor {
        packages = _: [ core ];
        nativeBuildInputs = [ pkgs.cabal-install ];
      };
    };
}
