{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  host = "kitchenowl.footvaalvica.com";
  port = 8088;
  cfg = config.services.kitchenowl;
  secretFile = "${cfg.data-dir}/jwt-secret";
  backupDir = "/mnt/backup/kitchenowl";
  backendEnvironment = config.systemd.services.kitchenowl-backend.environment;
  manage = pkgs.writeShellScriptBin "kitchenowl-manage" ''
    ${lib.concatStringsSep "\n" (lib.mapAttrsToList (name: value: "export ${name}=${lib.escapeShellArg (toString value)}") backendEnvironment)}
    cd ${lib.escapeShellArg cfg.data-dir}
    exec ${cfg.package.python3Packages.python}/bin/python3 ${cfg.package}/opt/kitchenowl/manage.py "$@"
  '';
in {
  imports = [inputs.kitchenowl.nixosModules.x86_64-linux.kitchenowl];

  services.kitchenowl = {
    enable = true;
    web.enable = true;
    settings = {
      use-natural-language = true;
      open-registration = false;
      db.type = "sqlite";
      http = {
        domain = host;
        listenAddress = "127.0.0.1";
        inherit port;
      };
    };
    extra-settings = {
      JWT_SECRET_KEY_FILE = secretFile;
      DISABLE_ONBOARDING = "true";
    };
  };

  # The upstream module serves the bundled web app and API through Nginx.
  # Caddy remains the public HTTPS entry point.
  services.caddy.virtualHosts.${host}.extraConfig = ''
    reverse_proxy 127.0.0.1:${toString port}
    header {
      Strict-Transport-Security "max-age=31536000"
      X-Content-Type-Options "nosniff"
      X-Frame-Options "SAMEORIGIN"
      Referrer-Policy "strict-origin-when-cross-origin"
    }
  '';
  services.cloudflare-ddns.domains = [host];

  # Generate and retain the signing key on omi, outside the Nix store.
  systemd.services.kitchenowl-secret = {
    description = "Initialize KitchenOwl JWT secret";
    after = ["systemd-tmpfiles-setup.service"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      User = "kitchenowl";
      Group = "kitchenowl";
      StateDirectory = "kitchenowl";
      StateDirectoryMode = "0700";
      UMask = "0077";
    };
    script = ''
      if [ ! -s ${secretFile} ]; then
        tmp=$(mktemp ${cfg.data-dir}/.jwt.XXXXXX)
        trap 'rm -f "$tmp"' EXIT
        ${pkgs.openssl}/bin/openssl rand -hex 32 > "$tmp"
        mv "$tmp" ${secretFile}
      fi
    '';
  };
  systemd.services.kitchenowl-backend = {
    requires = ["kitchenowl-secret.service"];
    after = ["kitchenowl-secret.service"];
    serviceConfig.StateDirectoryMode = "0700";
  };

  # Create accounts using `sudo -u kitchenowl kitchenowl-manage`.
  environment.systemPackages = [manage];

  systemd.services.kitchenowl-backup = {
    description = "Back up KitchenOwl SQLite database, uploads and JWT secret";
    path = [pkgs.systemd pkgs.coreutils pkgs.gnutar pkgs.gzip pkgs.findutils];
    serviceConfig = {
      Type = "oneshot";
      UMask = "0077";
    };
    script = ''
      set -euo pipefail
      systemctl is-active --quiet kitchenowl-backend.service
      test -s ${cfg.settings.db.name}
      test -s ${secretFile}
      mkdir -p ${backupDir}
      work=$(mktemp -d)
      remote=""
      stopped=0
      cleanup() {
        if [ "$stopped" = 1 ]; then
          systemctl start kitchenowl-backend.socket kitchenowl-backend.service || true
        fi
        rm -rf "$work"
        if [ -n "$remote" ]; then rm -f "$remote"; fi
      }
      trap cleanup EXIT
      # Stop socket activation as well as the backend for a consistent snapshot.
      stopped=1
      systemctl stop kitchenowl-backend.socket kitchenowl-backend.service
      tar -czf "$work/backup.tar.gz" -C ${cfg.data-dir} .
      systemctl start kitchenowl-backend.socket kitchenowl-backend.service
      stopped=0
      remote=$(mktemp ${backupDir}/.backup.XXXXXX)
      cp "$work/backup.tar.gz" "$remote"
      mv -f "$remote" "${backupDir}/kitchenowl-$(date +%F).tar.gz"
      remote=""
      find ${backupDir} -maxdepth 1 -type f -name 'kitchenowl-????-??-??.tar.gz' -mtime +30 -delete
    '';
  };
  systemd.timers.kitchenowl-backup = {
    wantedBy = ["timers.target"];
    timerConfig = {
      OnCalendar = "04:30";
      Persistent = true;
    };
  };
}
