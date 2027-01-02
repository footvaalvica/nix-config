# nix-config
Nix config for my two servers and home-manager config for all my computers

## KitchenOwl

`vendor/kitchenowl-flake` contains the MIT-licensed flake from
[`martials/kitchenowl-flake` at `167be9a`](https://code.martials.no/Personal/kitchenowl-flake/src/commit/167be9a67fd338ec7bb0e4516185ec91cc7436ac).
GitHub-hosted runners receive HTTP 403 from the upstream Git host. To update the
KitchenOwl release, refresh the vendored flake from the desired upstream revision
and run `nix flake update kitchenowl`.
