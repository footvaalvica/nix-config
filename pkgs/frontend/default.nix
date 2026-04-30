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
flutter.buildFlutterApplication (
  rec {
    pname = "kitchenowl-${targetFlutterPlatform}";
    inherit version src targetFlutterPlatform;

    postPatch = ''
      cd kitchenowl
    '';

    pubspecLock = lib.importJSON ./pubspec.lock.json; # convert available 'pubspec.lock.json' using `cat pubspec.lock | nix run nixpkgs#yj`

  }
  // lib.optionalAttrs (targetFlutterPlatform == "linux") {
    nativeBuildInputs = [ pkgs.imagemagick ];
    runtimeDependencies = [ pkgs.util-linux ];
  }
  // lib.optionalAttrs (targetFlutterPlatform == "web") { }
)
