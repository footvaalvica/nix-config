# Create fetchFromGitHub function for the given version of KitchenOwl
fetch-src version:
    @nix run nixpkgs#nurl -- https://github.com/TomBursch/kitchenowl v{{ version }} 2>/dev/null

# Build KitchenOwl package
build pkgs='':
    git add .
    nix build .#{{ pkgs }}
    @echo OK

test:
    git add .
    nix flake check
