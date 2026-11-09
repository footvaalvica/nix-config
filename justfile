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
    # A new upstream version starts a new release line.
    sed -i 's/^\( *\)revision = [0-9]\+;/\1revision = 0;/' flake.nix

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

# Tag the current commit as a release and push the tag
release:
    #!/usr/bin/env bash
    set -euo pipefail

    if [[ -n "$(git status --porcelain)" ]]; then
      echo "error: working tree is dirty; commit or stash your changes first" >&2
      exit 1
    fi

    git fetch --quiet origin --tags
    if [[ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]]; then
      echo "error: HEAD is not at origin/main; push or pull first" >&2
      exit 1
    fi

    VERSION=$(nix eval --raw .#releaseInfo.flakeVersion)
    TAG="v$VERSION"

    if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
      echo "error: tag $TAG already exists; run 'just release-bump' first" >&2
      exit 1
    fi

    UPSTREAM=$(nix eval --raw .#releaseInfo.version)
    REVISION=$(nix eval --json .#releaseInfo.revision)

    git tag -a "$TAG" -m "KitchenOwl v$UPSTREAM (flake revision $REVISION)"
    git push origin "$TAG"
    echo "✓ Tagged and pushed $TAG"

# Bump the packaging revision for the next flake-only release
release-bump:
    #!/usr/bin/env bash
    set -euo pipefail

    REVISION=$(nix eval --json .#releaseInfo.revision)
    sed -i "s/^\( *\)revision = $REVISION;/\1revision = $((REVISION + 1));/" flake.nix
    nix fmt

    VERSION=$(nix eval --raw .#releaseInfo.flakeVersion)
    git add flake.nix
    git commit -m "chore(release): v$VERSION"
    echo "✓ Prepared v$VERSION; run 'just release' to tag and push it"
