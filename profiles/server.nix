{
  inputs,
  outputs,
  config,
  pkgs,
  lib,
  secrets,
  ...
}: {
  imports = [
    ../modules/healthchecks.nix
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
