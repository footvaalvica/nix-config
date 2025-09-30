{
  pkgs,
  config,
  lib,
  ...
}:
let
  cfg = config.services.kitchenowl;
in
{
  options = {
    services.kitchenowl = {
      enable = lib.mkEnableOption "Enable kitchenowl frontend and backend";
      package = lib.mkOption {
        description = "kitchenowl package to use";
        type = lib.types.package;
      };
    };
  };

  # Create a new service for the server
  config = lib.mkIf cfg.enable {
    systemd.services.kitchenowl = {
      description = "kitchenowl at the user on the console";
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${cfg.package}/bin/kitchenowl";
        StandardOutput = "journal+console";
      };
      wantedBy = [ "multi-user.target" ];
    };
  };
}
