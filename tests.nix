{ self, pkgs }:

pkgs.testers.runNixOSTest {
  name = "Services start";
  containers =
    let
      mkMachineWithService = service: {
        imports = [
          self.nixosModules.${pkgs.stdenv.hostPlatform.system}.kitchenowl
        ];

        services.kitchenowl = service;

        system.stateVersion = "25.11";
      };
    in
    {
      machine = mkMachineWithService {
        enable = true;
        settings.db.type = "postgresql";
      };

      sqlite = mkMachineWithService {
        enable = true;
        settings.db.type = "sqlite";
      };

      openreg = mkMachineWithService {
        enable = true;
        settings = {
          db.type = "postgresql";
          open-registration = true;
        };
      };

      nltk = mkMachineWithService {
        enable = true;
        settings = {
          db.type = "sqlite";
          use-natural-language = true;
        };
      };
    };
  testScript = ''
    # ── postgresql node ──────────────────────────────────────────────────────
    machine.wait_for_unit("postgresql.service")
    machine.wait_for_unit("kitchenowl-backend.socket")
    machine.wait_for_unit("kitchenowl-backend.service")
    machine.wait_for_unit("nginx.service")

    # Unix socket file is present
    machine.succeed("test -S /run/kitchenowl/gunicorn.socket")

    # Data directory and upload subdirectory are created
    machine.succeed("test -d /var/lib/kitchenowl")
    machine.succeed("test -d /var/lib/kitchenowl/upload")

    # Data directory is owned by the kitchenowl user
    machine.succeed("stat -c '%U' /var/lib/kitchenowl | grep -q kitchenowl")

    # nginx proxies the API — unauthenticated requests return 4xx (not 5xx/connection refused)
    machine.succeed(
        "curl -s -o /dev/null -w '%{http_code}' http://localhost:8080/api/v1/ | grep -qE '^(200|400|401|403|404)'"
    )

    # OPEN_REGISTRATION is not set to true on this node
    machine.succeed(
        "systemctl show kitchenowl-backend.service -p Environment | grep -q 'OPEN_REGISTRATION=false'"
    )

    # ── sqlite node ──────────────────────────────────────────────────────────
    sqlite.wait_for_unit("kitchenowl-backend.socket")
    sqlite.wait_for_unit("kitchenowl-backend.service")

    # PostgreSQL must NOT be running on the sqlite node
    sqlite.fail("systemctl is-active --quiet postgresql.service")

    # API responds through nginx on the sqlite node too
    sqlite.succeed(
        "curl -s -o /dev/null -w '%{http_code}' http://localhost:8080/api/v1/ | grep -qE '^(200|400|401|403|404)'"
    )

    # ── open-registration node ───────────────────────────────────────────────
    openreg.wait_for_unit("kitchenowl-backend.service")

    # OPEN_REGISTRATION env var is set to true
    openreg.succeed(
        "systemctl show kitchenowl-backend.service -p Environment | grep -q 'OPEN_REGISTRATION=true'"
    )

    # ── natural-language node ────────────────────────────────────────────────
    nltk.wait_for_unit("kitchenowl-backend.service")

    # NLTK_DATA env var is set in the service
    nltk.succeed(
        "systemctl show kitchenowl-backend.service -p Environment | grep -q 'NLTK_DATA='"
    )

    # The NLTK_DATA path exists and contains the averaged_perceptron_tagger corpus
    nltk.succeed(
        "nltk_dir=$(systemctl show kitchenowl-backend.service -p Environment | grep -oP 'NLTK_DATA=\\K\\S+') && "
        "test -d \"$nltk_dir\" && "
        "find \"$nltk_dir\" -name 'averaged_perceptron_tagger*' | grep -q ."
    )

    # API still responds when natural language is enabled
    nltk.succeed(
        "curl -s -o /dev/null -w '%{http_code}' http://localhost:8080/api/v1/ | grep -qE '^(200|400|401|403|404)'"
    )
  '';
}
