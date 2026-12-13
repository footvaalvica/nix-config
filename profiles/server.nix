{
  inputs,
  outputs,
  config,
  pkgs,
  lib,
  secrets,
  ...
}: let
  oci = config.virtualisation.oci-containers;
  # Only follow rolling tags, including major/minor release branches. A full
  # version or digest stays under the control of the Nix configuration.
  isRollingImage = image: let
    name = lib.last (lib.splitString "/" image);
    parts = lib.splitString ":" name;
    tag = if builtins.length parts == 1 then "latest" else lib.last parts;
  in
    !(lib.hasInfix "@" image)
    && (builtins.elem tag ["latest" "stable" "lts"]
      || builtins.match "v?[0-9]+(\\.[0-9]+)?(-[a-zA-Z0-9_-]+)?" tag != null);

  rollingContainers =
    lib.filterAttrs (_: container:
      container.autoStart
      && container.autoUpdate
      && (container.imageFile or null) == null
      && (container.imageStream or null) == null
      && isRollingImage container.image)
    oci.containers;
  updateEnabled = oci.backend == "docker" && rollingContainers != {};
  textfileDirectory = "/var/lib/node-exporter/textfile";
  fail2banMetrics = pkgs.writeText "fail2ban-metrics.py" ''
    import json
    import os
    import re
    import subprocess
    import tempfile
    import time

    client = "${config.services.fail2ban.package}/bin/fail2ban-client"
    directory = "${textfileDirectory}"

    def status(*args):
        return subprocess.check_output([client, "status", *args], text=True, timeout=10)

    jails = re.search(r"Jail list:[ \t]*([^\n]*)", status())
    if jails is None:
        raise RuntimeError("Could not read Fail2Ban jail list")
    metrics = [
        "# TYPE fail2ban_currently_failed gauge",
        "# TYPE fail2ban_currently_banned gauge",
        "# TYPE fail2ban_failed_total counter",
        "# TYPE fail2ban_banned_total counter",
        "# TYPE fail2ban_collection_timestamp_seconds gauge",
    ]
    for jail in filter(None, (name.strip() for name in jails.group(1).split(","))):
        output = status(jail)
        for field, metric in [
            ("Currently failed", "fail2ban_currently_failed"),
            ("Currently banned", "fail2ban_currently_banned"),
            ("Total failed", "fail2ban_failed_total"),
            ("Total banned", "fail2ban_banned_total"),
        ]:
            match = re.search(re.escape(field) + r":\s*(\d+)", output)
            if match is None:
                raise RuntimeError(f"Missing {field} for {jail}")
            metrics.append(f"{metric}{{jail={json.dumps(jail, ensure_ascii=False)}}} {match.group(1)}")
    metrics.append(f"fail2ban_collection_timestamp_seconds {int(time.time())}")
    with tempfile.NamedTemporaryFile(mode="w", dir=directory, delete=False) as f:
        f.write("\n".join(metrics) + "\n")
        os.fchmod(f.fileno(), 0o644)
    os.replace(f.name, os.path.join(directory, "fail2ban.prom"))
  '';
in {
  imports = [
    ../modules/healthchecks.nix
    ({lib, ...}: {
      options.virtualisation.oci-containers.containers = lib.mkOption {
        type = lib.types.attrsOf (lib.types.submodule {
          options.autoUpdate = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Allow the Docker image updater to follow this container's rolling image tag.";
          };
        });
      };
    })
  ];

  virtualisation.podman = {
    enable = true;
  };

  environment.systemPackages = with pkgs; [
    borgbackup
    btrfs-progs
  ];

  # Expose host and systemd metrics on each server. Remote scraping uses the
  # trusted Tailscale interface rather than opening the port to the LAN.
  services.prometheus.exporters = {
    node = {
      enable = true;
      port = 9100;
      enabledCollectors = ["systemd"];
      openFirewall = lib.mkDefault false;
      extraFlags = ["--collector.textfile.directory=${textfileDirectory}"];
    };
    systemd = {
      enable = true;
      port = 9558;
      openFirewall = false;
      extraFlags = [
        "--systemd.collector.enable-restart-count"
      ];
    };
    smartctl = {
      enable = true;
      port = 9633;
      maxInterval = "5m";
      openFirewall = false;
    };
    process = {
      enable = true;
      port = 9256;
      openFirewall = false;
      # Group by executable name, not individual PID or command line.
      settings.process_names = [
        {
          name = "{{.Comm}}";
          cmdline = [".+"];
        }
      ];
    };
  };

  systemd.tmpfiles.rules = ["d ${textfileDirectory} 0755 root root -"];

  services.cadvisor = {
    enable = config.virtualisation.docker.enable;
    listenAddress = "0.0.0.0";
    port = 9280; # 8080 is already used by Nextcloud AIO.
    extraOptions = [
      "--docker_only=true"
      "--store_container_labels=false"
      "--whitelisted_container_labels=com.docker.compose.project,com.docker.compose.service"
    ];
  };

  # Fail2Ban
  services.fail2ban.enable = true;
  # Query the local control socket from a short-lived root service, never
  # grant a network-facing exporter access to the privileged socket.
  systemd.services.fail2ban-metrics = {
    description = "Collect Fail2Ban metrics for Node Exporter";
    after = ["fail2ban.service" "systemd-tmpfiles-setup.service"];
    wants = ["fail2ban.service"];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.python3}/bin/python3 ${fail2banMetrics}";
      ProtectSystem = "strict";
      ReadWritePaths = [textfileDirectory];
      ProtectHome = true;
      PrivateTmp = true;
      NoNewPrivileges = true;
    };
  };
  systemd.timers.fail2ban-metrics = {
    wantedBy = ["timers.target"];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitInactiveSec = "30s";
      AccuracySec = "1s";
    };
  };

  # Enable SSH server
  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PermitRootLogin = "prohibit-password";
      PubkeyAuthentication = true;
      X11Forwarding = true;
    };

    # Custom configuration for different authentication methods
    extraConfig = ''
      # For Tailscale connections (assuming Tailscale uses 100.x.x.x)
      Match Address 100.0.0.0/8
        PasswordAuthentication yes
        KbdInteractiveAuthentication yes

      Match all
        PasswordAuthentication no
        KbdInteractiveAuthentication no
    '';
  };

  virtualisation.docker.daemon.settings = {
    dns = [
      "100.100.100.100"
      "8.8.8.8"
    ];
    # Metrics only, not the Docker remote-control API.
    metrics-addr = "0.0.0.0:9323";
  };

  # Recreate containers via their owning NixOS units, not via Docker directly.
  systemd.services.docker-image-update = lib.mkIf updateEnabled {
    description = "Update running Docker containers with rolling image tags";
    after = ["docker.service" "network-online.target"];
    requires = ["docker.service"];
    wants = ["network-online.target"];
    path = [config.virtualisation.docker.package pkgs.systemd];
    serviceConfig.Type = "oneshot";
    script = ''
      update_container() {
        local container="$1" image="$2" unit="$3" running_id new_id

        if ! systemctl is-active --quiet "$unit"; then
          echo "Skipping inactive service $unit"
          return 0
        fi

        running_id=$(docker inspect --type container --format '{{.Image}}' "$container") || return 1
        docker pull "$image" || return 1
        new_id=$(docker image inspect --format '{{.Id}}' "$image") || return 1

        if [ "$running_id" != "$new_id" ]; then
          echo "Updating $container ($image)"
          systemctl try-restart "$unit" || return 1
        else
          echo "$container is already up to date"
        fi
      }

      failed=0
      ${lib.concatStringsSep "\n" (lib.mapAttrsToList (name: container: ''
        update_container ${lib.escapeShellArg name} ${lib.escapeShellArg container.image} ${lib.escapeShellArg "${container.serviceName}.service"} || failed=1
      '') rollingContainers)}
      exit "$failed"
    '';
  };

  systemd.timers.docker-image-update = lib.mkIf updateEnabled {
    description = "Check Docker rolling tags for updates daily";
    wantedBy = ["timers.target"];
    timerConfig = {
      OnCalendar = "06:00";
      RandomizedDelaySec = "15m";
      Persistent = true;
    };
  };

  zramSwap = {
    enable = true;
    priority = 100;
    algorithm = "lz4";
    memoryPercent = 50;
  };

  users.users.root = {
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKqacUuGE1cwsquurVTRnW2Ixa5108dMwlKoUEdwZZPs deployment_key"
    ];
  };

  services.cloudflare-ddns = {
    enable = true;
    proxied = lib.mkDefault "true";
    updateOnStart = false;
    provider.ipv6 = "none";
    detectionTimeout = "10s";
    credentialsFile = "/home/mateusp/nix-config/hosts/omi/cloudflaretoken.txt";
  };
}
