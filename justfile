# List available recipes
list:
    @just --list

# Create fetchFromGitHub function for the given version of KitchenOwl
fetch-src version:
    @nix run nixpkgs#nurl -- https://github.com/TomBursch/kitchenowl v{{ version }} 2>/dev/null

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
