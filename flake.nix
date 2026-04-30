{
  description = "KitchenOwl flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-unstable,
      flake-utils,
      ...
    }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = import nixpkgs { inherit system; };
        pkgsUnstable = import nixpkgs-unstable { inherit system; };

        version = "0.7.8";
        src = pkgs.fetchFromGitHub {
          owner = "TomBursch";
          repo = "kitchenowl";
          rev = "v${version}";
          hash = "sha256-WVF0Wmjd4kxEzVzbZxUM6HasS7ddywVNZ6mwziEaNbA=";
        };

        inherit (nixpkgs) lib;
        pkgsInputs = {
          inherit
            pkgs
            lib
            src
            version
            ;
          flutter = pkgsUnstable.flutter341;
        };

        backend = import ./pkgs/backend pkgsInputs;
        web = import ./pkgs/frontend pkgsInputs;
      in
      {
        packages = {
          default = backend;
          kitchenowl-web = web;
          kitchenowl-backend = backend;
        };
        nixosModules.kitchenowl =
          {
            config,
            ...
          }:
          import ./services {
            inherit
              lib
              config
              pkgs
              backend
              web
              ;
            inputs = pkgsInputs;
          };
        checks.kitchenowlTests = pkgs.callPackage ./tests.nix {
          inherit self;
        };

      }
    );
}
