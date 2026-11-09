# KitchenOwl 0.8.1 requires Flutter >= 3.47.5, but nixpkgs-unstable only ships
# Flutter 3.47.4. The version data in ./3_47_8.json is taken from the green
# nixpkgs update PR https://github.com/NixOS/nixpkgs/pull/567033.
#
# Drop this overlay and use `pkgsUnstable.flutter` once nixpkgs-unstable ships
# Flutter >= 3.47.5.
{ pkgsUnstable }:
let
  flutterSrc = "${pkgsUnstable.path}/pkgs/development/compilers/flutter";

  getPatches =
    dir:
    if builtins.pathExists dir then
      map (name: dir + "/${name}") (builtins.attrNames (builtins.readDir dir))
    else
      [ ];
in
pkgsUnstable.flutterPackages-bin.wrapFlutter (
  pkgsUnstable.flutterPackages-bin.mkFlutter (
    (builtins.fromJSON (builtins.readFile ./3_47_8.json))
    // {
      patches = getPatches "${flutterSrc}/patches" ++ getPatches "${flutterSrc}/versions/3_47/patches";
    }
  )
)
