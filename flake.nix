{
  description = "KitchenOwl flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs =
    inputs@{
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
        inherit (nixpkgs) lib;
      in
      {
        packages = {
          default = import ./pkgs/backend {
            inherit pkgs;
          };
          backend = self.packages.${system}.default;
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
              inputs
              system
              ;
          };
      }
    );
}
