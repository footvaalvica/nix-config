{
  description = "KitchenOwl flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-unstable,
      flake-utils,
      treefmt-nix,
      ...
    }:
    let
      # Upstream KitchenOwl version.
      version = "0.8.1";
      # Flake-only releases on top of this upstream version; 0 is the first one.
      revision = 0;
      flakeVersion = if revision == 0 then version else "${version}-${toString revision}";
    in
    {
      # Release metadata; tags are v${flakeVersion}. See `just release`.
      releaseInfo = {
        inherit
          version
          revision
          flakeVersion
          ;
      };
    }
    // flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = import nixpkgs { inherit system; };
        pkgsUnstable = import nixpkgs-unstable { inherit system; };

        src = pkgs.fetchFromGitHub {
          owner = "TomBursch";
          repo = "kitchenowl";
          rev = "v${version}";
          hash = "sha256-pDFao2qVwUxXwdmo0aViTZvMZxUofiwNUkEuosWsyQA=";
        };

        inherit (nixpkgs) lib;
        pkgsInputs = {
          inherit
            pkgs
            lib
            src
            version
            ;
          flutter = import ./pkgs/flutter { inherit pkgsUnstable; };
        };

        backend = import ./pkgs/backend pkgsInputs;
        web = import ./pkgs/frontend pkgsInputs;
        treefmtEval = treefmt-nix.lib.evalModule pkgs ./treefmt.nix;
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
        # for `nix fmt`
        formatter = treefmtEval.config.build.wrapper;
        # for `nix flake check`
        checks = {
          formatting = treefmtEval.config.build.check self;
          kitchenowlTests = pkgs.callPackage ./tests.nix { inherit self; };
        };
      }
    );
}
