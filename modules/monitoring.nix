{
  config,
  pkgs,
  lib,
  secrets,
  ...
}: let
  exporters = config.services.prometheus.exporters;
  tojo = "100.93.108.50";
  # Preserve the existing node job's instance label separately; new jobs
  # consistently identify hosts by name.
  serverJob = job_name: port: {
    inherit job_name;
    static_configs = [
      {
        targets = ["127.0.0.1:${toString port}"];
        labels.instance = "omi";
      }
      {
        targets = ["${tojo}:${toString port}"];
        labels.instance = "tojo";
      }
    ];
  };
  websites = [
    "https://cloud.footvaalvica.com/"
    "https://photos.footvaalvica.com/"
    "https://overleaf.footvaalvica.com/"
    "https://firefly.footvaalvica.com/"
    "https://firefly-data-importer.footvaalvica.com/"
    "https://grafana.footvaalvica.com/"
    "https://www.footvaalvica.com/"
    "https://footvaalvica.com/"
    "https://home.footvaalvica.com/"
    "https://matrix.footvaalvica.com/"
    "https://freshrss.footvaalvica.com/"
    "https://livekit.footvaalvica.com/"
    "https://homeassistant.footvaalvica.com/"
  ];
  blackboxJob = job_name: module: targets: {
    inherit job_name;
    metrics_path = "/probe";
    params.module = [module];
    static_configs = [{inherit targets;}];
    relabel_configs = [
      {
        source_labels = ["__address__"];
        target_label = "__param_target";
      }
      {
        source_labels = ["__param_target"];
        target_label = "instance";
      }
      {
        target_label = "__address__";
        replacement = "localhost:${toString exporters.blackbox.port}";
      }
    ];
  };
in {
  services.caddy = {
    enable = true;
    virtualHosts."grafana.footvaalvica.com".extraConfig = ''
      reverse_proxy localhost:3000
    '';
    acmeCA = "https://acme-v02.api.letsencrypt.org/directory";
  };

  age.secrets.prometheus-nut-exporter-password = {
    file = ../secrets/upsmon.pass.age;
    mode = "0400";
    owner = "root";
    group = "root";
  };

  services.cloudflare-ddns.domains = ["grafana.footvaalvica.com"];

  services.prometheus = {
    enable = true;
    globalConfig.scrape_interval = "10s"; # "1m"
    scrapeConfigs = [
      {
        job_name = "node";
        static_configs = [
          {
            targets = [
              "localhost:${toString config.services.prometheus.exporters.node.port}"
            ];
          }
          {
            targets = ["100.93.108.50:${toString config.services.prometheus.exporters.node.port}"];
            labels.instance = "tojo";
          }
        ];
      }
      (serverJob "systemd" exporters.systemd.port)
      ((serverJob "smartctl" exporters.smartctl.port) // {scrape_interval = "1m";})
      ((serverJob "process" exporters.process.port) // {scrape_interval = "30s";})
      ((serverJob "cadvisor" config.services.cadvisor.port) // {scrape_interval = "30s";})
      (serverJob "docker" 9323)
      {
        job_name = "nut";
        metrics_path = "/ups_metrics";
        static_configs = [
          {
            targets = ["localhost:${toString config.services.prometheus.exporters.nut.port}"];
          }
        ];
      }
      (blackboxJob "blackbox" "http_web" websites)
      (blackboxJob "blackbox_tcp" "tcp_connect" (map (url: "${lib.removeSuffix "/" (lib.removePrefix "https://" url)}:443") websites))
      (blackboxJob "blackbox_icmp" "icmp_ipv4" [tojo "192.168.1.250"])
      (blackboxJob "blackbox_dns" "dns_udp" ["100.100.100.100:53" "8.8.8.8:53"])
    ];
  };

  # The root-owned age secret is passed to the dynamic exporter user by systemd.
  systemd.services.prometheus-nut-exporter.serviceConfig.LoadCredential = [
    "nut-password:${config.age.secrets.prometheus-nut-exporter-password.path}"
  ];

  services.prometheus.exporters = {
    # Prometheus runs locally on omi.
    systemd.listenAddress = "127.0.0.1";
    # Preserve the existing node exporter access on omi.
    node.openFirewall = true;
    nut = {
      enable = true;
      port = 9199;
      nutUser = "upsmon";
      passwordPath = "/run/credentials/prometheus-nut-exporter.service/nut-password";
      openFirewall = true;
    };
    blackbox = {
      enable = true;
      port = 9115;
      openFirewall = true;
      configFile = (pkgs.formats.json {}).generate "config.json" {
        modules = {
          http_web = {
            prober = "http";
            timeout = "5s";
            http = {
              valid_status_codes = [
                200
                201
                300
                301
              ];
            };
          };
          icmp_ipv4 = {
            prober = "icmp";
            timeout = "5s";
            icmp = {
              preferred_ip_protocol = "ip4";
            };
          };
          tcp_connect = {
            prober = "tcp";
            timeout = "5s";
          };
          dns_udp = {
            prober = "dns";
            timeout = "5s";
            dns = {
              transport_protocol = "udp";
              preferred_ip_protocol = "ip4";
              query_name = "footvaalvica.com";
              query_type = "A";
            };
          };
        };
      };
    };
  };

  services.grafana = {
    enable = true;
    settings = {
      server = {
        http_addr = "0.0.0.0";
        http_port = 3000;
        root_url = "https://grafana.footvaalvica.com/";
        enable_gzip = true;
      };
      security.secret_key = "${secrets.grafana.secret_key}";
    };
    provision = {
      enable = true;
      datasources.settings.datasources = [
        {
          name = "prometheus";
          type = "prometheus";
          url = "http://127.0.0.1:9090";
        }
      ];
    };
  };
}
