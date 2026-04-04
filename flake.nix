{
  description = "KitchenOwl flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-utils,
      ...
    }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = import nixpkgs {
          inherit system;
        };

        version = "0.7.7";
        src = pkgs.fetchFromGitHub {
          owner = "TomBursch";
          repo = "kitchenowl";
          rev = "v${version}";
          hash = "sha256-XdBlfjQxSBlct5HN4X5VbvLrxDwNWWNdI+ppgbZcaaw=";
        };

        inherit (nixpkgs) lib;
        pkgsInputs = {
          inherit
            pkgs
            lib
            src
            version
            ;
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
