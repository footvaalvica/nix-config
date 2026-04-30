# AGENTS.md — kitchenowl-flake

This is a pure **Nix flake** that packages the [KitchenOwl](https://github.com/TomBursch/kitchenowl)
self-hosted grocery/recipe app and provides a NixOS service module. There is no application source
code here — only Nix packaging and module code.

---

## Repository Layout

```
flake.nix                  # Flake entrypoint: inputs, outputs, package wiring
flake.lock                 # Pinned input hashes (do not edit by hand)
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

---

## Build / Lint / Test Commands

**All commands require `just` (task runner) and `nix` with flakes enabled.**

```bash
# List available recipes
just

# Build all packages (default = backend)
just build

# Build a specific package by flake output name
just build kitchenowl-web
just build kitchenowl-backend

# Run the full NixOS VM integration test suite
just test

# Generate a fetchFromGitHub block for a new KitchenOwl upstream version
just fetch-src 0.7.9
```

> **Important:** Both `just build` and `just test` automatically run `git add .` before the Nix
> command. This is intentional — Nix flakes only see files tracked by git, so untracked changes
> would be silently ignored. Always stage your changes before building/testing.

### Running checks directly (without `just`)

```bash
# Build a specific flake output (must stage first)
git add . && nix build .#kitchenowl-backend
git add . && nix build .#kitchenowl-web

# Run all checks (including VM test)
git add . && nix flake check

# Evaluate flake outputs without building (fast validation)
nix flake show
```

### Running a single test

There is only one test suite (`checks.kitchenowlTests` in `tests.nix`). There is no mechanism to
run an individual test case in isolation — the entire VM test runs as a unit:

```bash
git add . && nix build .#checks.x86_64-linux.kitchenowlTests
```

The test boots a NixOS VM, enables the `kitchenowl` module, and asserts that
`kitchenowl-backend.socket`, `postgresql.service`, and `kitchenowl-backend.service` all become
active.

---

## Code Style Guidelines

### General Formatting

- **Indent with 2 spaces.** No tabs.
- **Opening braces on the same line** as the expression they belong to.
- Trailing semicolons on all attribute set entries and `let` bindings.
- Lines should be kept reasonably short; break long attribute sets and lists vertically.
- No trailing whitespace.

The repo does not yet have an automated formatter configured (no `treefmt.toml`, `nixfmt`, or
`.editorconfig`). Follow the style of existing files.

### `let ... in` Blocks

Always use `let ... in` for local bindings. Place `let` at the start of an expression and `in` on
its own line at the same indentation level:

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

Use `inherit` to avoid `foo = foo;` repetition. When inheriting multiple names, format vertically
with a trailing semicolon on its own line:

```nix
pkgsInputs = {
  inherit
    pkgs
    lib
    src
    version
    ;
};
```

For `inherit (attrset)` destructuring at the top of `let` blocks:

```nix
let
  inherit (lib)
    mkEnableOption
    mkOption
    types
    mkIf
    ;
```

### Imports

Sub-files are imported as **functions** called with an attribute set:

```nix
backend = import ./pkgs/backend pkgsInputs;
```

Each sub-file accepts a destructured attrset as its argument with `...` to absorb unknown keys:

```nix
{ pkgs, lib, src, version, ... }:
let
  ...
in
...
```

The NixOS module receives extra arguments beyond `pkgsInputs`:

```nix
import ./services {
  inherit lib config pkgs backend web;
  inputs = pkgsInputs;
};
```

### Naming Conventions

| Context | Convention | Examples |
|---|---|---|
| Nix attribute / option names | **kebab-case** | `data-dir`, `extra-settings`, `open-registration`, `settings-file` |
| Local `let` bindings | **camelCase** | `pkgsInputs`, `packageOverrides`, `python3Packages`, `unixPath` |
| Package/derivation names | **camelCase** | `backend`, `web`, `python3'` (prime suffix for overridden variant) |
| Systemd unit names | **kebab-case** | `kitchenowl-backend.service`, `kitchenowl-backend.socket` |
| Python `pname` values | **kebab-case** | `flask-basicauth`, `sqlite-icu`, `ingredient-parser-nlp` |
| File and directory names | **kebab-case** | `pkgs/backend/`, `pkgs/frontend/`, `services/` |
| NixOS `cfg` alias | always `cfg` | `cfg = config.services.kitchenowl;` (standard nixpkgs idiom) |
| `http.*` sub-options | **camelCase** | `listenAddress`, following nixpkgs conventions for network options |

### NixOS Module Structure

Follow standard nixpkgs module conventions:

1. Top-level argument: destructure `{ lib, config, pkgs, ... }:`
2. `let` block with `inherit (lib) ...;` and `cfg = config.services.<name>;`
3. `options.services.<name>` attrset with `mkEnableOption` / `mkOption` definitions
4. `config = mkIf cfg.enable { ... };` for all config activation

```nix
{ lib, config, pkgs, ... }:
let
  inherit (lib) mkEnableOption mkOption types mkIf;
  cfg = config.services.kitchenowl;
in
{
  options.services.kitchenowl = {
    enable = mkEnableOption "KitchenOwl";
    ...
  };
  config = mkIf cfg.enable {
    ...
  };
}
```

### Python Package Overrides

Custom/missing Python packages are defined as a `packageOverrides` overlay inside
`pkgs/backend/default.nix`. Each package follows this pattern:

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

- Use `rec` when `src` refers to `version` (e.g., `rev = version`).
- Use `with final;` for `propagatedBuildInputs` lists; use explicit `final.foo` for single items.
- Use `pkgs.fetchFromGitHub` for GitHub sources; `pkgs.fetchPypi` for PyPI.
- Always include `pyproject = true;` for modern packaging.
- Set `doCheck = false;` only when tests are genuinely broken/irrelevant.

### Source Hashes

Always use `sha256-<base64>` format (SRI hashes):

```nix
hash = "sha256-WVF0Wmjd4kxEzVzbZxUM6HasS7ddywVNZ6mwziEaNbA=";
```

Never use the legacy `sha256 = "0..."` format.

### Comments

- Use `#` for inline comments.
- Use `# NOTE:` or `# TODO:` prefixes for notable remarks or future work.
- Attribute-level comments go on the line **above** the attribute, not inline, unless very short.

### `with` Usage

Use `with pkgs;` / `with final;` only inside list contexts (e.g., `buildInputs`, `propagatedBuildInputs`).
Do **not** use `with` at the top level of a `let` block — use `inherit` instead.

---

## Updating the Flake

To upgrade KitchenOwl to a new upstream version:

1. Run `just fetch-src <new-version>` to get the new `fetchFromGitHub` block.
2. Update `version` and `src.hash` in `flake.nix`.
3. Check the Flutter SDK requirement in the new upstream source:
   ```bash
   cat <kitchenowl-src>/kitchenowl/pubspec.yaml | grep -A3 'environment:'
   ```
   The `flutter:` line (e.g. `">=3.41.2"`) tells you which Flutter SDK is needed. The frontend
   derivation receives Flutter via the `flutter` argument in `pkgsInputs` (currently
   `pkgsUnstable.flutter341` from `nixpkgs-unstable`). If the requirement has jumped to a newer
   major version, find the matching `flutterXYZ` package in `nixpkgs-unstable` and update
   `flake.nix` accordingly. Check available versions with:
   ```bash
   nix search github:NixOS/nixpkgs/nixos-unstable flutter 2>/dev/null | grep 'flutter[0-9]'
   ```
4. Update Python dependency hashes in `pkgs/backend/default.nix` as needed.
5. Regenerate `pkgs/frontend/pubspec.lock.json` from the new upstream source:
   ```bash
   cat <kitchenowl-src>/kitchenowl/pubspec.lock | nix run nixpkgs#yj > pkgs/frontend/pubspec.lock.json
   ```
6. Run `just build` and `just test` to verify.

Renovate bot runs weekly to update `flake.lock` automatically (see `renovate.json`).
