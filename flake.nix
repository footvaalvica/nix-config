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
        inherit (nixpkgs) config lib;
      in
      {
        packages = {
          default = import ./pkgs/backend {
            inherit pkgs;
          };
          backend = self.packages.${system}.default;
        };
        nixosModules.default = import ./services {
          inherit
            lib
            config
            pkgs
            inputs
            system
            ;
        };
        nixosModules.kitchenowl = import ./services {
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
