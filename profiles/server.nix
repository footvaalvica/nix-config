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

  # Fail2Ban
  services.fail2ban.enable = true;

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
