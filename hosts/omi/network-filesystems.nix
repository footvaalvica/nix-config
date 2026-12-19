{
  lib,
  pkgs,
  secrets,
  ...
}: let
  nasShare = share: options: {
    device = "//192.168.1.250/Mateus/${share}";
    fsType = "cifs";
    options =
      [
        "username=${secrets.smb.username}"
        "password=${secrets.smb.password}"
        "x-systemd.automount"
        "noauto"
        "nofail"
        "x-systemd.wants=network-online.target"
        "x-systemd.mount-timeout=30s"
        "rw"
        "mfsymlinks"
        "seal"
        "dir_mode=0777"
      ]
      ++ options;
  };

  userOwnership = ["uid=1000" "gid=100" "file_mode=0777"];

  withNasShares = paths: {
    # Let the service reach ExecStartPre even if a mount job fails, so systemd
    # can retry the service and its mount jobs when the NAS is slow to start.
    unitConfig.WantsMountsFor = lib.concatStringsSep " " paths;
    serviceConfig = {
      ExecStartPre = lib.mkBefore (map (path: "${pkgs.util-linux}/bin/findmnt --noheadings --types cifs --mountpoint ${path}") paths);
      Restart = lib.mkDefault "on-failure";
      RestartSec = lib.mkForce "15s";
    };
  };

  recordBackup = name: {
    after = ["systemd-tmpfiles-setup.service"];
    # ExecStartPost only runs after a successful oneshot ExecStart. Publish
    # atomically so a failed run leaves the previous success timestamp intact.
    postStart = ''
      directory=/var/lib/node-exporter/textfile
      tmp=$(${pkgs.coreutils}/bin/mktemp "$directory/.backup-${name}.XXXXXX")
      trap '${pkgs.coreutils}/bin/rm -f "$tmp"' EXIT
      printf '# TYPE backup_last_success_timestamp_seconds gauge\nbackup_last_success_timestamp_seconds{backup="${name}"} %s\n' \
        "$(${pkgs.coreutils}/bin/date +%s)" > "$tmp"
      ${pkgs.coreutils}/bin/chmod 0644 "$tmp"
      ${pkgs.coreutils}/bin/mv -f "$tmp" "$directory/backup-${name}.prom"
    '';
  };

  recordNfsBackup = name:
    recordBackup name
    // {
      unitConfig.WantsMountsFor = "/mnt/backup";
      serviceConfig.ExecStartPre = [
        "${pkgs.util-linux}/bin/findmnt --noheadings --types nfs,nfs4 --mountpoint /mnt/backup"
      ];
    };
in {
  # mount network drive as local drive for backups, and cache it as well
  services.cachefilesd = {
    enable = true;
    extraConfig = ''
      brun 30%
      bcull 27%
      bstop 23%
    '';
  };

  fileSystems."/mnt/nextcloud" = nasShare "NextCloud" [
    "fsc"
    "file_mode=0777"
    "uid=33"
    "gid=0"
  ];

  fileSystems."/mnt/immich" = nasShare "Immich" (["fsc"] ++ userOwnership);

  fileSystems."/mnt/matrix-media" = nasShare "Matrix" [
    "fsc"
    "uid=0"
    "gid=0"
    "file_mode=0666"
  ];

  fileSystems."/mnt/borg" = nasShare "Backup/" userOwnership;
  fileSystems."/mnt/syncthing" = nasShare "Syncthing/" userOwnership;

  systemd.services = {
    borgbackup-repo-musicbackup = withNasShares ["/mnt/borg"];
    syncthing = withNasShares ["/mnt/syncthing"];
    continuuwuity = withNasShares ["/mnt/matrix-media"];
    docker-nextcloud-aio-mastercontainer = withNasShares ["/mnt/nextcloud"];
    docker-immich_server = withNasShares ["/mnt/immich" "/mnt/nextcloud"];
    immich_backup_script = recordBackup "immich";
    firefly-db-backup = recordNfsBackup "firefly";
    overleaf-db-backup = recordNfsBackup "overleaf";
    kitchenowl-backup = recordNfsBackup "kitchenowl";
  };

  services.borgbackup = {
    repos."musicbackup" = {
      path = "/mnt/borg/musicbackup";
      authorizedKeys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDfjFl103Fyq71fCKpmCPsoPRNPDJqqwi7idOt+tPIxa borg@omi"
      ];
      user = "borg";
    };
  };

  fileSystems."/mnt/backup" = {
    device = "100.93.108.50:/mnt/backup/OtherServicesBackup";
    fsType = "nfs";
    options = [
      "noauto"
      "nofail"
      "x-systemd.automount"
      "x-systemd.idle-timeout=60"
      "x-systemd.device-timeout=5s"
      "x-systemd.wants=tailscaled.service"
      "x-systemd.mount-timeout=30s"
      "rw"
      "soft" # Prevents omi from freezing if tojo goes offline
    ];
  };

  # Backups in tojo
  fileSystems."/mnt/immich_backup" = {
    device = "100.93.108.50:/mnt/backup/ImmichBackup";
    fsType = "nfs";
    options = [
      "noauto"
      "nofail"
      "x-systemd.automount"
      "x-systemd.idle-timeout=60"
      "x-systemd.device-timeout=5s"
      "x-systemd.wants=tailscaled.service"
      "x-systemd.mount-timeout=30s"
      "rw"
      "soft" # Prevents omi from freezing if tojo goes offline
    ];
  };
}
