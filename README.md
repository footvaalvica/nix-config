# nix-config
Nix config for my two servers and home-manager config for all my computers

## KitchenOwl

The nightly workflow fast-forwards the `kitchenowl-flake` branch to the
[upstream flake's main branch](https://code.martials.no/Personal/kitchenowl-flake)
before running `nix flake update`. If GitHub's runner cannot fetch upstream,
`omi` fetches it over its own connection and sends the Git history back via SSH.
If both fetches fail, the update uses the last mirrored revision and retries
on the next run. Deployments fetch the commit recorded in `flake.lock` from GitHub.
