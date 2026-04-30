{
  projectRootFile = "flake.nix";
  programs = {
    biome = {
      enable = true;
      settings = {
        formatter = {
          enabled = true;
          indentStyle = "space";
        };
        linter.enabled = false;
        vcs = {
          enabled = true;
          clientKind = "git";
          useIgnoreFile = false;
        };
        json.formatter.trailingCommas = "none";
      };
    };
    deadnix.enable = true;
    just.enable = true;
    mdformat = {
      enable = true;
      settings.number = true;
    };
    nixfmt.enable = true;
  };
}
