# List available recipes
list:
    @just --list

# Create fetchFromGitHub function for the given version of KitchenOwl
fetch-src version:
    @nix run nixpkgs#nurl -- https://github.com/TomBursch/kitchenowl v{{ version }} 2>/dev/null

# Update KitchenOwl to a new version (auto-generates hash, checks Flutter SDK, builds & tests)
update-version version:
    #!/usr/bin/env bash
    set -euo pipefail
    VERSION='{{ version }}'

    echo "=== Generating source hash ==="
    HASH=$(nix run nixpkgs#nurl -- https://github.com/TomBursch/kitchenowl v$VERSION 2>/dev/null \
      | grep 'hash =' | sed 's/.*hash = "\(.*\)";/\1/')
    echo "Hash: $HASH"

    echo "=== Checking Flutter SDK requirement ==="
    FLUTTER_REQ=$(nix run nixpkgs#curl -- -sL \
      "https://raw.githubusercontent.com/TomBursch/kitchenowl/v$VERSION/kitchenowl/pubspec.yaml" \
      | grep "flutter:" | grep -oP '">=\K[^"]+')
    echo "KitchenOwl v$VERSION requires Flutter >= $FLUTTER_REQ"
    echo "⚠  Verify that pkgsUnstable.flutterXYZ satisfies this constraint"
    echo "   Update 'flutter = pkgsUnstable.flutterXYZ' in flake.nix if needed"

    echo "=== Updating flake.nix ==="
    sed -i 's/version = "[0-9.]\+";/version = "'"$VERSION"'";/' flake.nix
    sed -i "s|hash = \"sha256-[^\"]*\";|hash = \"$HASH\";|" flake.nix

    echo "=== Regenerating pubspec.lock.json ==="
    nix run nixpkgs#curl -- -sL \
      "https://raw.githubusercontent.com/TomBursch/kitchenowl/v$VERSION/kitchenowl/pubspec.lock" \
      | nix run nixpkgs#yj -- > pkgs/frontend/pubspec.lock.json

    echo "=== Updating flake inputs ==="
    nix flake update nixpkgs-unstable

    git add .
    nix fmt

    echo "=== Building ==="
    nix build .#kitchenowl-backend
    nix build .#kitchenowl-web

    echo "=== Running checks ==="
    nix flake check
    echo "✓ KitchenOwl v$VERSION update complete!"

# Build KitchenOwl package
build pkgs='':
    git add .
    nix build .#{{ pkgs }}
    @echo OK

# Run all tests
test:
    git add .
    nix flake check
    @echo OK

# Format code
fmt:
    nix fmt

# Update flake inputs
update:
    nix flake update
