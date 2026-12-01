# AGENTS.md — kitchenowl-flake

This is a pure **Nix flake** that packages the [KitchenOwl](https://github.com/TomBursch/kitchenowl)
self-hosted grocery/recipe app and provides a NixOS service module. There is no application source
code here — only Nix packaging and module code.

______________________________________________________________________

## Repository Layout

```
flake.nix                  # Flake entrypoint: inputs, outputs, package wiring
flake.lock                 # Pinned input hashes (do not edit by hand)
treefmt.nix                # Formatter config (nixfmt, deadnix, biome, mdformat, just)
justfile                   # Task runner — primary interface for all operations
tests.nix                  # NixOS VM integration test
pkgs/
  backend/default.nix      # Python (Flask/gunicorn) backend derivation
  frontend/
    default.nix            # Flutter web frontend derivation
    pubspec.lock.json      # Flutter dep lockfile (JSON-converted from pubspec.lock)
services/
  default.nix              # NixOS service module (systemd, nginx, postgresql)
```

______________________________________________________________________

## Build / Lint / Test Commands

**All commands require `just` and `nix` with flakes enabled.**

> **Important:** `just build` and `just test` automatically run `git add .` first. Nix flakes only
> see git-tracked files — always stage changes before building or testing.

```bash
just              # list available recipes
just build        # build default package (backend)
just build kitchenowl-web
just build kitchenowl-backend
just test         # run NixOS VM integration tests
just fetch-src 0.7.9  # generate fetchFromGitHub block for a new version
```

### Formatting

```bash
nix fmt           # format all files (nixfmt, deadnix, biome, mdformat, just)
```

Formatting is enforced as `checks.formatting` in `nix flake check`. Always run `nix fmt` before
committing.

### Running checks directly

```bash
git add . && nix build .#kitchenowl-backend
git add . && nix build .#kitchenowl-web
git add . && nix flake check   # runs formatting check + VM test
nix flake show                 # evaluate outputs without building (fast)
```

### Running a single test

There is only one test suite. There is no way to run an individual test case in isolation:

```bash
git add . && nix build .#checks.x86_64-linux.kitchenowlTests
```

The test boots a NixOS VM, enables the `kitchenowl` module, and asserts that
`kitchenowl-backend.socket`, `postgresql.service`, and `kitchenowl-backend.service` all become
active.

______________________________________________________________________

## Code Style Guidelines

### Formatting (automated)

`treefmt.nix` configures the following formatters — run `nix fmt` and do not override them manually:

| Tool | Scope |
|---|---|
| `nixfmt` | `.nix` files |
| `deadnix` | `.nix` files (removes unused bindings) |
| `biome` | JSON files (2-space indent, no trailing commas) |
| `mdformat` | Markdown files (numbered lists) |
| `just` | `justfile` |

### `let ... in` Blocks

```nix
let
  foo = bar;
  baz = qux;
in
{
  ...
}
```

### `inherit` Usage

Multi-name `inherit` and `inherit (attrset)` blocks use vertical formatting with a trailing
semicolon on its own line:

```nix
pkgsInputs = {
  inherit
    pkgs
    lib
    src
    version
    ;
};

let
  inherit (lib)
    mkEnableOption
    mkOption
    types
    mkIf
    ;
```

### Imports

Sub-files are imported as functions called with an attribute set:

```nix
backend = import ./pkgs/backend pkgsInputs;
```

Each sub-file accepts a destructured attrset with `...` to absorb unknown keys:

```nix
{ pkgs, lib, src, version, ... }:
```

### Naming Conventions

| Context | Convention | Examples |
|---|---|---|
| Nix attribute / option names | **kebab-case** | `data-dir`, `open-registration` |
| Local `let` bindings | **camelCase** | `pkgsInputs`, `python3Packages` |
| Package/derivation names | **camelCase** | `backend`, `web`, `python3'` |
| Systemd unit names | **kebab-case** | `kitchenowl-backend.service` |
| Python `pname` values | **kebab-case** | `flask-basicauth`, `sqlite-icu` |
| NixOS `cfg` alias | always `cfg` | `cfg = config.services.kitchenowl;` |

### NixOS Module Structure

```nix
{ lib, config, pkgs, ... }:
let
  inherit (lib) mkEnableOption mkOption types mkIf;
  cfg = config.services.kitchenowl;
in
{
  options.services.kitchenowl = {
    enable = mkEnableOption "KitchenOwl";
  };
  config = mkIf cfg.enable { ... };
}
```

### Python Package Overrides

```nix
packageOverrides = final: prev: {
  my-package = final.buildPythonPackage rec {
    pname = "my-package";
    version = "1.2.3";
    pyproject = true;
    src = pkgs.fetchPypi { inherit pname version; hash = "sha256-..."; };
    nativeBuildInputs = [ final.setuptools ];
    propagatedBuildInputs = with final; [ dep1 dep2 ];
  };
};
```

- Use `rec` when `src` references `version`.
- Use `with final;` for multi-item input lists; `final.foo` for single items.
- Always `pyproject = true;` for modern packaging.
- `doCheck = false;` only when tests are genuinely broken.

### Source Hashes

Always use SRI format — never the legacy `sha256 = "0..."` form:

```nix
hash = "sha256-WVF0Wmjd4kxEzVzbZxUM6HasS7ddywVNZ6mwziEaNbA=";
```

### `with` Usage

Use `with pkgs;` / `with final;` only inside list contexts (`buildInputs`, `propagatedBuildInputs`).
Never use `with` at the top level of a `let` block — use `inherit` instead.

______________________________________________________________________

## Updating the Flake

1. Run `just fetch-src <new-version>` to get the new `fetchFromGitHub` block.
2. Update `version` and `src.hash` in `flake.nix`.
3. Check the Flutter SDK requirement: `cat <src>/kitchenowl/pubspec.yaml | grep -A3 'environment:'`
   The `flutter:` constraint (e.g. `">=3.50.1"`) must be satisfied by `pkgsUnstable.flutter`
   (configured in `flake.nix`). If it is not, run `nix flake update nixpkgs-unstable` and check
   `nix eval --raw github:NixOS/nixpkgs/nixos-unstable#flutter.version`. Only add a versioned
   overlay under `pkgs/flutter/` if nixpkgs-unstable cannot satisfy the constraint.
4. Update Python dependencies in `pkgs/backend/default.nix` to match `backend/pyproject.toml`
   upstream, adding overrides and hashes for packages nixpkgs does not ship at the required
   version.
5. Regenerate `pkgs/frontend/pubspec.lock.json`:
   `cat <src>/kitchenowl/pubspec.lock | nix run nixpkgs#yj > pkgs/frontend/pubspec.lock.json`
6. Run `nix fmt && just build && just test` to verify.

Renovate bot runs weekly to update `flake.lock` automatically (see `renovate.json`).
