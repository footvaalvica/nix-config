# Auto-generated using compose2nix v0.2.3-pre.
{
  pkgs,
  lib,
  secrets,
  ...
}: let
  immichHost = "photos.footvaalvica.com";
  # Follow stable v4 minor/patch releases via the shared Docker image updater.
  # Major upgrades remain manual.
  immichVersion = "v4";
in {
  # Create a variable for the current immich version
  # Caddy config for Immich
  services.caddy = {
    enable = true;
    virtualHosts.${immichHost}.extraConfig = ''
      reverse_proxy localhost:2283
    '';
    acmeCA = "https://acme-v02.api.letsencrypt.org/directory";
  };

  services.cloudflare-ddns = {
    domains = [immichHost];
    # Bypass Cloudflare's upload limits. Set existing records to DNS only in Cloudflare.
    proxied = "!is(${immichHost})";
  };

  # Runtime
  virtualisation.docker = {
    enable = true;
    autoPrune.enable = true;
  };
  virtualisation.oci-containers.backend = "docker";

  # Run the script every day at 3:00 AM as root
  systemd.services."immich_backup_script" = {
    before = ["docker-image-update.service"];
    # Pull in both network mounts on each attempt, but allow the preflight
    # checks to fail and trigger a retry if either server is unavailable.
    unitConfig.WantsMountsFor = "/mnt/immich_backup /mnt/immich";
    wants = ["docker-immich_postgres.service"];
    after = ["docker-immich_postgres.service"];
    path = [pkgs.docker pkgs.borgbackup];
    script = ''
      # Keep the SQL dump outside PostgreSQL's data directory and publish it
      # only after a successful dump.
      umask 077
      install -d -m 0700 /home/mateusp/ImmichBackup
      dump=$(mktemp /home/mateusp/ImmichBackup/.immich-database.XXXXXX)
      trap 'rm -f "$dump"' EXIT
      docker exec immich_postgres pg_dump --clean --if-exists --dbname=immich --username=postgres > "$dump"
      mv "$dump" /home/mateusp/ImmichBackup/immich-database.sql

      # Archive the database and media together so retention keeps them paired.
      borg create /mnt/immich_backup/immich-borg::{now} \
        /home/mateusp/ImmichBackup/immich-database.sql \
        /mnt/immich/Library \
        --exclude /mnt/immich/Library/thumbs/ \
        --exclude /mnt/immich/Library/encoded-video/
      borg prune --keep-weekly=4 --keep-monthly=3 /mnt/immich_backup/immich-borg
      borg compact /mnt/immich_backup/immich-borg
    '';
    serviceConfig = {
      User = "root";
      Type = "oneshot";
      ExecStartPre = [
        "${pkgs.util-linux}/bin/findmnt --noheadings --types nfs,nfs4 --mountpoint /mnt/immich_backup"
        "${pkgs.util-linux}/bin/findmnt --noheadings --types cifs --mountpoint /mnt/immich"
      ];
      Restart = "on-failure";
      RestartSec = "5min";
    };
  };

  systemd.timers."immich_backup_script" = {
    timerConfig = {
      OnCalendar = "*-*-* 03:00:00";
      Unit = "immich_backup_script.service";
    };
    wantedBy = ["timers.target"];
  };

  # Containers
  virtualisation.oci-containers.containers."immich_machine_learning" = {
    image = "ghcr.io/immich-app/immich-machine-learning:${immichVersion}";
    environment = {
      "DB_DATABASE_NAME" = "immich";
      "DB_DATA_LOCATION" = "/home/mateusp/ImmichDB";
      "DB_PASSWORD" = "${secrets.immich.postgres.password}";
      "DB_USERNAME" = "postgres";
      "IMMICH_VERSION" = "${immichVersion}";
      "UPLOAD_LOCATION" = "/mnt/immich/Library";
    };
    volumes = [
      "immich_model-cache:/cache:rw"
    ];
    log-driver = "journald";
    extraOptions = [
      "--network-alias=immich-machine-learning"
      "--network=immich_default"
    ];
  };
  systemd.services."docker-immich_machine_learning" = {
    serviceConfig = {
      Restart = lib.mkOverride 90 "always";
      RestartMaxDelaySec = lib.mkOverride 90 "1m";
      RestartSec = lib.mkOverride 90 "100ms";
      RestartSteps = lib.mkOverride 90 9;
    };
    after = [
      "docker-network-immich_default.service"
      "docker-volume-immich_model-cache.service"
    ];
    requires = [
      "docker-network-immich_default.service"
      "docker-volume-immich_model-cache.service"
    ];
    partOf = [
      "docker-compose-immich-root.target"
    ];
    wantedBy = [
      "docker-compose-immich-root.target"
    ];
  };
  virtualisation.oci-containers.containers."immich_postgres" = {
    # Official in-place upgrade from PostgreSQL 14 to 19. Keep the upgrade
    # image until the migration is verified; the regular tag is optional later.
    # https://immich.app/blog/v4-migration
    image = "ghcr.io/immich-app/postgres:19-vectorchord1.5.0-upgrade";
    autoUpdate = false;
    environment = {
      "POSTGRES_DB" = "immich";
      "POSTGRES_INITDB_ARGS" = "--data-checksums";
      "POSTGRES_PASSWORD" = "${secrets.immich.postgres.password}";
      "POSTGRES_USER" = "postgres";
      "DB_STORAGE_TYPE" = "SSD";
    };
    volumes = [
      "/home/mateusp/ImmichDB:/var/lib/postgresql/data:rw"
    ];
    log-driver = "journald";
    extraOptions = [
      "--network-alias=database"
      "--network=immich_default"
    ];
  };
  systemd.services."docker-immich_postgres" = {
    serviceConfig = {
      Restart = lib.mkOverride 90 "always";
      RestartMaxDelaySec = lib.mkOverride 90 "1m";
      RestartSec = lib.mkOverride 90 "100ms";
      RestartSteps = lib.mkOverride 90 9;
    };
    after = [
      "docker-network-immich_default.service"
    ];
    requires = [
      "docker-network-immich_default.service"
    ];
    partOf = [
      "docker-compose-immich-root.target"
    ];
    wantedBy = [
      "docker-compose-immich-root.target"
    ];
  };
  virtualisation.oci-containers.containers."immich_redis" = {
    image = "docker.io/redis:6.2-alpine@sha256:2d1463258f2764328496376f5d965f20c6a67f66ea2b06dc42af351f75248792";
    environment = {
      "DB_DATABASE_NAME" = "immich";
      "DB_DATA_LOCATION" = "/home/mateusp/ImmichDB";
      "DB_PASSWORD" = "${secrets.immich.postgres.password}";
      "DB_USERNAME" = "postgres";
      "IMMICH_VERSION" = "${immichVersion}";
      "UPLOAD_LOCATION" = "/mnt/immich/Library";
    };
    log-driver = "journald";
    extraOptions = [
      "--health-cmd=redis-cli ping || exit 1"
      "--network-alias=redis"
      "--network=immich_default"
    ];
  };
  systemd.services."docker-immich_redis" = {
    serviceConfig = {
      Restart = lib.mkOverride 90 "always";
      RestartMaxDelaySec = lib.mkOverride 90 "1m";
      RestartSec = lib.mkOverride 90 "100ms";
      RestartSteps = lib.mkOverride 90 9;
    };
    after = [
      "docker-network-immich_default.service"
    ];
    requires = [
      "docker-network-immich_default.service"
    ];
    partOf = [
      "docker-compose-immich-root.target"
    ];
    wantedBy = [
      "docker-compose-immich-root.target"
    ];
  };
  virtualisation.oci-containers.containers."immich_server" = {
    image = "ghcr.io/immich-app/immich-server:${immichVersion}";
    environment = {
      "DB_DATABASE_NAME" = "immich";
      "DB_DATA_LOCATION" = "/home/mateusp/ImmichDB";
      "DB_PASSWORD" = "${secrets.immich.postgres.password}";
      "DB_USERNAME" = "postgres";
      "IMMICH_VERSION" = "${immichVersion}";
      "UPLOAD_LOCATION" = "/mnt/immich/Library";
    };
    volumes = [
      "/etc/localtime:/etc/localtime:ro"
      "/mnt/immich/Library:/usr/src/app/upload:rw"
      "/mnt/nextcloud:/mnt/nextcloud:rw"
      "/var/cache/immich:/cache:rw"
    ];
    ports = [
      "2283:2283/tcp"
    ];
    dependsOn = [
      "immich_postgres"
      "immich_redis"
    ];
    log-driver = "journald";
    extraOptions = [
      "--network-alias=immich-server"
      "--network=immich_default"
    ];
  };
  systemd.services."docker-immich_server" = {
    serviceConfig = {
      Restart = lib.mkOverride 90 "always";
      RestartMaxDelaySec = lib.mkOverride 90 "1m";
      RestartSec = lib.mkOverride 90 "100ms";
      RestartSteps = lib.mkOverride 90 9;
    };
    after = [
      "docker-network-immich_default.service"
    ];
    requires = [
      "docker-network-immich_default.service"
    ];
    partOf = [
      "docker-compose-immich-root.target"
    ];
    wantedBy = [
      "docker-compose-immich-root.target"
    ];
  };

  # Networks
  systemd.services."docker-network-immich_default" = {
    path = [pkgs.docker];
    requires = ["docker.service"];
    after = ["docker.service"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStop = "docker network rm -f immich_default";
    };
    script = ''
      docker network inspect immich_default || docker network create immich_default
    '';
    partOf = ["docker-compose-immich-root.target"];
    wantedBy = ["docker-compose-immich-root.target"];
  };

  # Volumes
  systemd.services."docker-volume-immich_model-cache" = {
    path = [pkgs.docker];
    requires = ["docker.service"];
    after = ["docker.service"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      docker volume inspect immich_model-cache || docker volume create immich_model-cache
    '';
    partOf = ["docker-compose-immich-root.target"];
    wantedBy = ["docker-compose-immich-root.target"];
  };

  # Root service
  # When started, this will automatically create all resources and start
  # the containers. When stopped, this will teardown all resources.
  systemd.targets."docker-compose-immich-root" = {
    unitConfig = {
      Description = "Root target generated by compose2nix.";
    };
    wantedBy = ["multi-user.target"];
  };
}
