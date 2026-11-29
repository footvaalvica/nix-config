{
  ...
}: {
  services = {
    syncthing = {
      enable = true;
      group = "users";
      user = "mateusp";
      dataDir = "/mnt/syncthing"; # Default folder for new synced folders
      configDir = "/home/mateusp/.config/syncthing"; # Folder for Syncthing's settings and keys
    };
  };

  networking.firewall = {
    allowedTCPPorts = [ 8384 22000 ];
    allowedUDPPorts = [ 22000 21027 ];
  };

}
