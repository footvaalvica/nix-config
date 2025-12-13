{
  description = "KitchenOwl flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs =
    {
      nixpkgs,
      flake-utils,
      ...
    }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = import nixpkgs {
          inherit system;
          overlays = [
            (self: super: {
              python312Packages = super.python312Packages // {
                pyjwt = super.python312Packages.pyjwt.overridePythonAttrs (old: {
                  src = pkgs.fetchFromGitHub {
                    owner = "jpadilla";
                    repo = "pyjwt";
                    tag = "2.9.0";
                    hash = "sha256-z1sqaSeign0ZDFcg94cli0fIVBxcK14VUlgP+mSaxRA=";
                  };
                });
              };
            })
          ];
        };
        python = pkgs.python312;
        setuptools = python.pkgs.setuptools;

        dbscan1d = import ./deps/dbscan1d.nix { inherit pkgs python setuptools; };
        flaskApScheduler = import ./deps/flaskApScheduler.nix { inherit pkgs python setuptools; };
        flaskBasicauth = import ./deps/flaskBasicauth.nix { inherit pkgs python setuptools; };
        mlxtend = import ./deps/mlxtend.nix { inherit pkgs python setuptools; };
        sqliteIcu = import ./deps/sqliteIcu.nix { inherit pkgs python setuptools; };
        uwsgi = import ./deps/uwsgi.nix { inherit pkgs python setuptools; };
        uwsgiTools = import ./deps/uwsgiTools.nix { inherit pkgs python setuptools; };

        pyjwt = pkgs.python312Packages.pyjwt;
        kitchenOwl = import ./derivation.nix {
          inherit
            pkgs
            python

            dbscan1d
            flaskApScheduler
            flaskBasicauth
            mlxtend
            pyjwt
            sqliteIcu
            uwsgi
            uwsgiTools
            ;
        };
      in
      {
        packages = {
          default = kitchenOwl;
          kitchenOwl-backend = kitchenOwl;
        };
      }
    );
}
