{
  pkgs,
  ...
}: let
  host = "ledgerly.footvaalvica.com";
  port = "3001";
  environmentFile = "/var/lib/ledgerly/session.env";
  fireflyNetwork = "firefly-iii-data-importer_firefly_iii";
  networkService = "docker-network-${fireflyNetwork}.service";
in {
  services.caddy.virtualHosts.${host}.extraConfig = ''
    reverse_proxy 127.0.0.1:${port} {
      header_up -Forwarded
      header_up -X-Real-IP
    }
  '';

  services.cloudflare-ddns.domains = [host];

  virtualisation.oci-containers.containers.ledgerly = {
    image = "ghcr.io/vcoderuss/ledgerly:1.4.1";
    autoUpdate = false;
    ports = ["127.0.0.1:${port}:3000"];
    environment = {
      NODE_ENV = "production";
      DEMO = "0";
      LEDGERLY_ORIGIN = "https://${host}";
      FIREFLY_URL = "http://app:8080";
      FIREFLY_PUBLIC_URL = "https://firefly.footvaalvica.com";
      DATA_IMPORTER_URL = "https://firefly-data-importer.footvaalvica.com";
      LEDGERLY_BATCH_PRODUCTION = "0";
    };
    environmentFiles = [environmentFile];
    extraOptions = [
      "--init"
      "--security-opt=no-new-privileges:true"
      "--network=${fireflyNetwork}"
    ];
  };

  systemd.services.docker-ledgerly = {
    requires = [networkService];
    wants = ["docker-firefly_iii_core.service"];
    after = [networkService "docker-firefly_iii_core.service"];
    partOf = ["docker-compose-firefly-iii-data-importer-root.target"];
    wantedBy = ["docker-compose-firefly-iii-data-importer-root.target"];

    # Generate the session key once, on the host, without putting it in the
    # repository or Nix store. Keep it across container recreations.
    serviceConfig = {
      StateDirectory = "ledgerly";
      StateDirectoryMode = "0700";
    };
    preStart = ''
      umask 077
      if [ ! -e ${environmentFile} ]; then
        tmp=$(mktemp /var/lib/ledgerly/.session.XXXXXX)
        trap 'rm -f "$tmp"' EXIT
        secret=$(${pkgs.openssl}/bin/openssl rand -hex 32)
        printf 'LEDGERLY_SESSION_SECRET=%s\n' "$secret" > "$tmp"
        mv "$tmp" ${environmentFile}
      fi
    '';
  };
}
