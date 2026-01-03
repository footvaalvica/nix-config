# modified from https://cyberchaos.dev/kloenk/nix/-/blob/main/pkgs/kitchenowl/flutter.nix
{
  pkgs,
  lib,
  targetFlutterPlatform ? "web",
  ...
}:
pkgs.flutter.buildFlutterApplication (
  rec {
    pname = "kitchenowl-${targetFlutterPlatform}";
    version = "0.7.4";
    src = pkgs.fetchFromGitHub {
      owner = "TomBursch";
      repo = "Kitchenowl";
      rev = "v${version}";
      hash = "sha256-EyCGSbL4yiS/O31V3GkJYx6n593aPo7Elu9s3reNW1s=";
    };
    inherit targetFlutterPlatform;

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
