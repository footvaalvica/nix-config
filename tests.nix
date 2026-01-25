{ self, pkgs }:

pkgs.testers.runNixOSTest {
  name = "Service starts";
  nodes.machine =
    { ... }:
    {
      imports = [
        self.nixosModules.${pkgs.stdenv.hostPlatform.system}.kitchenowl
      ];
      services.kitchenowl = {
        enable = true;
        settings.db.type = "postgresql";
      };

      system.stateVersion = "25.11";
    };

  testScript = ''
    machine.wait_for_unit("kitchenowl-backend.socket")
    machine.wait_for_unit("postgresql.service")
    machine.wait_for_unit("kitchenowl-backend.service")
  '';
}
