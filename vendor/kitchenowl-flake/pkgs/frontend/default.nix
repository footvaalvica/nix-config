# modified from https://cyberchaos.dev/kloenk/nix/-/blob/main/pkgs/kitchenowl/flutter.nix
{
  pkgs,
  lib,
  flutter,
  targetFlutterPlatform ? "web",
  src,
  version,
  ...
}:
let
  pubspecLockData = lib.importJSON ./pubspec.lock.json;

  # Upstream records its SDK requirement in pubspec.lock. Fail with a readable
  # error instead of a multi-thousand-line dart2js trace when the Flutter from
  # the consuming flake's nixpkgs-unstable is too old.
  flutterConstraint = pubspecLockData.sdks.flutter or "";
  flutterMinimum =
    if lib.hasPrefix ">=" flutterConstraint then lib.removePrefix ">=" flutterConstraint else null;
  flutterSatisfied = flutterMinimum == null || lib.versionAtLeast flutter.version flutterMinimum;
in
if !flutterSatisfied then
  throw ''
    kitchenowl-web ${version} requires Flutter ${flutterConstraint}, but the Flutter
    supplied by nixpkgs-unstable is ${flutter.version}.

    If your flake shares its nixpkgs-unstable revision with this input, update it
    (e.g. `nix flake update nixpkgs-unstable`) so it ships a Flutter that satisfies
    the requirement, or point kitchenowl.inputs.nixpkgs-unstable at a nixpkgs
    revision that does.
  ''
else
  flutter.buildFlutterApplication (
    rec {
      pname = "kitchenowl-${targetFlutterPlatform}";
      inherit version src targetFlutterPlatform;

      postPatch = ''
        cd kitchenowl
      '';

      # Convert with `cat pubspec.lock | nix run nixpkgs#yj > pubspec.lock.json`.
      pubspecLock = pubspecLockData;

    }
    // lib.optionalAttrs (targetFlutterPlatform == "linux") {
      nativeBuildInputs = [ pkgs.imagemagick ];
      runtimeDependencies = [ pkgs.util-linux ];
    }
    // lib.optionalAttrs (targetFlutterPlatform == "web") { }
  )
