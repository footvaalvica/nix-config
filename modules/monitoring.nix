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
  # Grafana dashboards are generated from Nix, so no manual imports or
  # downloads at activation time are needed. Resolve the existing datasource
  # by name via a Grafana variable rather than replacing its persisted UID.
  dashboardDatasource = {
    type = "prometheus";
    uid = "$datasource";
  };
  chart = title: unit: expr: legendFormat: {
    inherit title unit expr legendFormat;
    type = "timeseries";
  };
  stat = title: unit: expr: legendFormat:
    (chart title unit expr legendFormat) // {type = "stat";};
  health = title: expr: legendFormat:
    (stat title "none" expr legendFormat) // {
      thresholds = [
        {color = "red"; value = null;}
        {color = "green"; value = 1;}
      ];
      mappings = [{
        type = "value";
        options = {
          "0" = {text = "DOWN"; color = "red";};
          "1" = {text = "OK"; color = "green";};
        };
      }];
    };
  mkDashboard = uid: title: specs: {
    inherit uid title;
    schemaVersion = 39;
    version = 1;
    editable = false;
    tags = ["nix-config" "infrastructure"];
    timezone = "browser";
    refresh = "30s";
    time = {from = "now-6h"; to = "now";};
    templating.list = [{
      name = "datasource";
      label = "Prometheus";
      type = "datasource";
      query = "prometheus";
      regex = "/^prometheus$/";
      refresh = 1;
      hide = 2;
      multi = false;
      includeAll = false;
    }];
    panels = lib.imap0 (i: spec: {
      id = i + 1;
      inherit (spec) title type;
      description = spec.description or "";
      datasource = dashboardDatasource;
      gridPos = {
        x = (i - 2 * (builtins.div i 2)) * 12;
        y = (builtins.div i 2) * 8;
        w = 12;
        h = 8;
      };
      targets = [{
        refId = "A";
        datasource = dashboardDatasource;
        inherit (spec) expr legendFormat;
        instant = spec.type == "stat";
        range = spec.type != "stat";
      }];
      fieldConfig = {
        defaults = {
          inherit (spec) unit;
          color.mode = if spec ? thresholds then "thresholds" else "palette-classic";
          thresholds = {
            mode = "absolute";
            steps = spec.thresholds or [{color = "green"; value = null;}];
          };
          mappings = spec.mappings or [];
        };
        overrides = [];
      };
      options =
        if spec.type == "stat"
        then {
          reduceOptions = {calcs = ["lastNotNull"]; fields = ""; values = false;};
          colorMode = "value";
          graphMode = "none";
          textMode = "auto";
          orientation = "auto";
        }
        else {
          legend = {displayMode = "table"; placement = "bottom"; calcs = ["lastNotNull"];};
          tooltip.mode = "multi";
        };
    }) specs;
  };
  host = "{{instance}}";
  disk = "{{instance}} / {{device}}";
  fs = "{{instance}} / {{mountpoint}}";
  container = "{{instance}} / {{name}}";
  unitName = "{{instance}} / {{name}}";
  processGroup = "{{instance}} / {{groupname}}";
  jail = "{{instance}} / {{jail}}";
  probe = "{{job}} / {{instance}}";
  ups = "{{ups}} / {{instance}}";
  dashboards = [
    (mkDashboard "nix-fleet" "01 · Server overview" [
      (health "Exporter availability" ''up{job=~"node|systemd|smartctl|process|cadvisor|docker|nut"}'' "{{instance}} / {{job}}")
      (health "External HTTP checks" ''probe_success{job="blackbox"}'' "{{instance}}")
      (chart "CPU usage" "percent" ''100 * (1 - avg by (instance) (rate(node_cpu_seconds_total{job="node",mode="idle"}[5m])))'' host)
      (chart "Memory usage" "percent" ''100 * (1 - node_memory_MemAvailable_bytes{job="node"} / node_memory_MemTotal_bytes{job="node"})'' host)
      (stat "Failed systemd units" "none" ''sum by (instance) (systemd_unit_state{job="systemd",state="failed"})'' host)
      ((stat "Hours since a successful backup" "h" ''(time() - backup_last_success_timestamp_seconds) / 3600'' "{{backup}}") // {
        description = "No data before the first recorded successful backup. See the backup dashboard for each expected job.";
        thresholds = [{color = "green"; value = null;} {color = "orange"; value = 26;} {color = "red"; value = 48;}];
      })
    ])
    (mkDashboard "nix-node" "02 · Host resources" [
      (chart "CPU usage" "percent" ''100 * (1 - avg by (instance) (rate(node_cpu_seconds_total{job="node",mode="idle"}[5m])))'' host)
      (chart "Load average (1 minute)" "none" ''node_load1{job="node"}'' host)
      (chart "Memory used" "bytes" ''node_memory_MemTotal_bytes{job="node"} - node_memory_MemAvailable_bytes{job="node"}'' host)
      (chart "Swap used" "bytes" ''node_memory_SwapTotal_bytes{job="node"} - node_memory_SwapFree_bytes{job="node"}'' host)
      (chart "Received bytes / second" "Bps" ''rate(node_network_receive_bytes_total{job="node",device!~"lo|veth.*|br-.*"}[5m])'' disk)
      (chart "Transmitted bytes / second" "Bps" ''rate(node_network_transmit_bytes_total{job="node",device!~"lo|veth.*|br-.*"}[5m])'' disk)
      (chart "Hardware temperatures" "celsius" ''node_hwmon_temp_celsius{job="node"}'' "{{instance}} / {{chip}} / {{sensor}}")
      (stat "Host uptime" "s" ''time() - node_boot_time_seconds{job="node"}'' host)
    ])
    (mkDashboard "nix-systemd" "03 · Systemd services" [
      (health "Systemd exporter" ''up{job="systemd"}'' host)
      (stat "Failed units" "none" ''sum by (instance) (systemd_unit_state{job="systemd",state="failed"})'' host)
      ((stat "Failed unit names" "none" ''systemd_unit_state{job="systemd",state="failed"} == 1'' unitName) // {
        description = "Empty when no units are failed; confirm exporter availability above.";
        thresholds = [{color = "red"; value = null;}];
      })
      (chart "Active / inactive units by type" "none" ''sum by (instance,type,state) (systemd_unit_state{job="systemd",state=~"active|inactive"})'' "{{instance}} / {{type}} / {{state}}")
      (chart "Service restart counts" "none" ''topk by (instance) (10, systemd_service_restart_total{job="systemd"})'' unitName)
      (chart "Service tasks" "none" ''topk by (instance) (10, systemd_unit_tasks_current{job="systemd"})'' unitName)
      (stat "Time since backup timer triggered" "s" ''time() - systemd_timer_last_trigger_seconds{job="systemd",name=~"immich_backup_script.timer|firefly-db-backup.timer|overleaf-db-backup.timer|kitchenowl-backup.timer"}'' unitName)
      (stat "Failed mounts" "none" ''systemd_unit_state{job="systemd",state="failed",name=~".*\\.mount"} == 1'' unitName)
    ])
    (mkDashboard "nix-storage" "04 · Storage and SMART" [
      (chart "Filesystem used" "percent" ''100 * (1 - node_filesystem_avail_bytes{job="node",fstype=~"ext4|btrfs|xfs|cifs|nfs.*"} / node_filesystem_size_bytes{job="node",fstype=~"ext4|btrfs|xfs|cifs|nfs.*"})'' fs)
      (chart "Filesystem free space" "bytes" ''node_filesystem_avail_bytes{job="node",fstype=~"ext4|btrfs|xfs|cifs|nfs.*"}'' fs)
      (chart "Disk read throughput" "Bps" ''rate(node_disk_read_bytes_total{job="node",device!~"loop.*|ram.*|zram.*"}[5m])'' disk)
      (chart "Disk write throughput" "Bps" ''rate(node_disk_written_bytes_total{job="node",device!~"loop.*|ram.*|zram.*"}[5m])'' disk)
      (health "SMART device health" ''smartctl_device_smart_status{job="smartctl"}'' disk)
      (chart "Drive temperatures" "celsius" ''smartctl_device_temperature{job="smartctl",temperature_type="current"}'' disk)
      ((chart "NVMe endurance used" "percent" ''smartctl_device_percentage_used{job="smartctl"}'' disk) // {description = "Only emitted by devices exposing NVMe endurance statistics.";})
      (chart "NVMe media errors" "none" ''smartctl_device_media_errors{job="smartctl"}'' disk)
      (stat "Drive power-on time" "s" ''smartctl_device_power_on_seconds{job="smartctl"}'' disk)
      (chart "NVMe available spare" "percent" ''smartctl_device_available_spare{job="smartctl"}'' disk)
    ])
    (mkDashboard "nix-containers" "05 · Containers and Docker" [
      (health "cAdvisor availability" ''up{job="cadvisor"}'' host)
      (health "Docker engine availability" ''up{job="docker"}'' host)
      (chart "Container CPU (cores)" "none" ''topk by (instance) (10, sum by (instance,name) (rate(container_cpu_usage_seconds_total{job="cadvisor",name!=""}[5m])))'' container)
      (chart "Container memory working set" "bytes" ''topk by (instance) (10, container_memory_working_set_bytes{job="cadvisor",name!=""})'' container)
      (chart "Container received bytes / sec" "Bps" ''topk by (instance) (10, sum by (instance,name) (rate(container_network_receive_bytes_total{job="cadvisor",name!=""}[5m])))'' container)
      (chart "Container transmitted bytes / sec" "Bps" ''topk by (instance) (10, sum by (instance,name) (rate(container_network_transmit_bytes_total{job="cadvisor",name!=""}[5m])))'' container)
      (chart "Containers by engine state" "none" ''engine_daemon_container_states_containers{job="docker"}'' "{{instance}} / {{state}}")
      (stat "Running containers" "none" ''engine_daemon_container_states_containers{job="docker",state="running"}'' host)
    ])
    (mkDashboard "nix-processes" "06 · Processes" [
      (health "Process exporter availability" ''up{job="process"}'' host)
      (chart "Process group CPU (cores)" "none" ''topk by (instance) (10, sum by (instance,groupname) (rate(namedprocess_namegroup_cpu_seconds_total{job="process"}[5m])))'' processGroup)
      (chart "Process group resident memory" "bytes" ''topk by (instance) (10, namedprocess_namegroup_memory_bytes{job="process",memtype="resident"})'' processGroup)
      (chart "Processes per group" "none" ''topk by (instance) (10, namedprocess_namegroup_num_procs{job="process"})'' processGroup)
      (chart "Read throughput" "Bps" ''topk by (instance) (10, rate(namedprocess_namegroup_read_bytes_total{job="process"}[5m]))'' processGroup)
      (chart "Write throughput" "Bps" ''topk by (instance) (10, rate(namedprocess_namegroup_write_bytes_total{job="process"}[5m]))'' processGroup)
    ])
    (mkDashboard "nix-blackbox" "07 · Website and network probes" [
      (health "HTTP checks" ''probe_success{job="blackbox"}'' "{{instance}}")
      (health "TCP, ICMP and UDP DNS checks" ''probe_success{job=~"blackbox_tcp|blackbox_icmp|blackbox_dns"}'' probe)
      (chart "Probe duration" "s" ''probe_duration_seconds{job=~"blackbox.*"}'' probe)
      (chart "HTTP response code" "none" ''probe_http_status_code{job="blackbox"}'' "{{instance}}")
      (chart "Successful probe percentage (1h)" "percent" ''100 * avg_over_time(probe_success{job=~"blackbox.*"}[1h])'' probe)
      ((stat "TLS certificate expires in" "d" ''(probe_ssl_earliest_cert_expiry{job="blackbox"} - time()) / 86400'' "{{instance}}") // {thresholds = [{color = "red"; value = null;} {color = "orange"; value = 7;} {color = "green"; value = 30;}];})
    ])
    (mkDashboard "nix-ups" "08 · UPS and power" [
      (health "NUT exporter availability" ''up{job="nut"}'' host)
      (stat "Battery charge" "percent" ''network_ups_tools_battery_charge{job="nut"}'' ups)
      (chart "UPS load" "percent" ''network_ups_tools_ups_load{job="nut"}'' ups)
      (chart "Battery runtime remaining" "s" ''network_ups_tools_battery_runtime{job="nut"}'' ups)
      (chart "Input voltage" "volt" ''network_ups_tools_input_voltage{job="nut"}'' ups)
      (chart "Output voltage" "volt" ''network_ups_tools_output_voltage{job="nut"}'' ups)
      (chart "Active UPS status flags" "none" ''network_ups_tools_ups_status{job="nut"} == 1'' "{{flag}}")
      (chart "Battery voltage" "volt" ''network_ups_tools_battery_voltage{job="nut"}'' ups)
    ])
    (mkDashboard "nix-backups" "09 · Backups" (map (name:
      (stat "${name}: hours since last success" "h" ''((time() - backup_last_success_timestamp_seconds{backup="${name}"}) / 3600) or (absent(backup_last_success_timestamp_seconds{backup="${name}"}) * -1)'' "{{backup}}") // {
        description = "Not recorded until the first successful backup after provisioning, or when its metric is unavailable. Does not prove that a restore has been tested.";
        thresholds = [{color = "red"; value = null;} {color = "green"; value = 0;} {color = "orange"; value = 26;} {color = "red"; value = 48;}];
        mappings = [{type = "value"; options."-1" = {text = "NOT RECORDED"; color = "red";};}];
      }) ["immich" "firefly" "overleaf" "kitchenowl"] ++ [
        (stat "Time since timer triggered" "s" ''time() - systemd_timer_last_trigger_seconds{job="systemd",name=~"immich_backup_script.timer|firefly-db-backup.timer|overleaf-db-backup.timer|kitchenowl-backup.timer"}'' unitName)
        (chart "Backup success age over time" "h" ''(time() - backup_last_success_timestamp_seconds) / 3600'' "{{backup}}")
        (chart "Backup mounts available (1 = active)" "none" ''systemd_unit_state{job="systemd",name=~"mnt-(immich_backup|backup)\\.mount",state="active"}'' unitName)
      ]))
    (mkDashboard "nix-security" "10 · Fail2Ban and security" [
      (chart "Currently banned IPs" "none" ''fail2ban_currently_banned{job="node"}'' jail)
      (chart "Currently failed attempts" "none" ''fail2ban_currently_failed{job="node"}'' jail)
      (chart "New bans per hour" "none" ''increase(fail2ban_banned_total{job="node"}[1h])'' jail)
      (chart "Failed attempts per hour" "none" ''increase(fail2ban_failed_total{job="node"}[1h])'' jail)
      ((stat "Collector age" "s" ''time() - fail2ban_collection_timestamp_seconds{job="node"}'' host) // {
        thresholds = [{color = "green"; value = null;} {color = "orange"; value = 90;} {color = "red"; value = 180;}];
      })
      (health "Fail2Ban active" ''systemd_unit_state{job="systemd",name="fail2ban.service",state="active"}'' host)
    ])
  ];
  dashboardDirectory = pkgs.linkFarm "nix-grafana-dashboards" (map (dashboard: {
    name = "${dashboard.uid}.json";
    path = pkgs.writeText "${dashboard.uid}.json" (builtins.toJSON dashboard);
  }) dashboards);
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
      dashboards.settings.providers = [{
        name = "nix-config";
        folder = "Nix Config";
        type = "file";
        disableDeletion = true;
        allowUiUpdates = false;
        options.path = dashboardDirectory;
      }];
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
