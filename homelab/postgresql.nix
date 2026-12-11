{
  pkgs,
  config,
  lib,
  ...
}: let
  enabled = config.scarisey.homelab.enable;
in {
  config = lib.mkIf enabled (let
    cfg = config.scarisey.homelab;
    postgreCfg = config.services.postgresql;
    certName = "postgres.${cfg.settings.domains.internal}";
    certDir = config.security.acme.certs.${certName}.directory;
    sslDir = "/var/lib/postgresql/ssl";
    copyCerts = ''
      install -d -m 0700 -o postgres -g postgres ${sslDir}
      install -m 0600 -o postgres -g postgres ${certDir}/fullchain.pem ${sslDir}/fullchain.pem.new
      install -m 0600 -o postgres -g postgres ${certDir}/key.pem ${sslDir}/key.pem.new
      mv -f ${sslDir}/fullchain.pem.new ${sslDir}/fullchain.pem
      mv -f ${sslDir}/key.pem.new ${sslDir}/key.pem
    '';
  in {
    services.postgresql = {
      enable = true;

      package = pkgs.postgresql_17;
      authentication = ''
        # TYPE  DATABASE        USER            ADDRESS                 METHOD
        local   all             all                                     peer
        hostssl all             all             127.0.0.1/32            scram-sha-256
      '';

      settings = {
        listen_addresses = "localhost";
        password_encryption = "scram-sha-256";
        log_connections = true;
        log_disconnections = true;
        log_statement = "none";
        log_line_prefix = "%m [%p] %u@%d ";
        client_min_messages = "notice";
        shared_buffers = "512MB";
        jit = true;
        track_io_timing = true;

        ssl = true;
        ssl_cert_file = "${sslDir}/fullchain.pem";
        ssl_key_file = "${sslDir}/key.pem";
      };
    };

    # Make sure the directory exists before the ACME order unit (which runs with
    # ProtectSystem=strict) tries to write to it.
    systemd.tmpfiles.rules = [
      "d ${sslDir} 0700 postgres postgres -"
    ];

    systemd.services."homelab-postgresql-postscript" = {
      serviceConfig.Type = "oneshot";
      after = ["postgresql.service"];
      serviceConfig.User = "postgres";
      environment.PSQL = "psql --port=${toString postgreCfg.settings.port}";
      path = [pkgs.postgresql];
      script = builtins.concatStringsSep "\n" (lib.mapAttrsToList (k: v: "$PSQL ${k} -f ${v}") cfg.settings.postgresql.postscripts);
    };

    # PostgreSQL refuses SSL keys that are group/world readable, while the ACME
    # module stores them as 0640 acme:acme. Copy them into a directory owned by
    # postgres instead of changing the ownership/permissions of the ACME
    # directory: the ACME renewal units run as `acme` and need to keep ownership
    # of their files (they chmod/chown them at the end of every run).
    systemd.services."postgresql-acme-certs" = {
      description = "Copy the ACME certificate for PostgreSQL";
      requiredBy = ["postgresql.service"];
      before = ["postgresql.service"];
      after = ["acme-${certName}.service"];
      wants = ["acme-${certName}.service"];
      serviceConfig.Type = "oneshot";
      script = ''
        if [ ! -s ${sslDir}/fullchain.pem ] || [ ! -s ${sslDir}/key.pem ]; then
          ${copyCerts}
        fi
      '';
    };

    security.acme.certs.${certName} = {
      # No `domain`: it defaults to the certificate name, so this requests
      # postgres.internal.carisey.dev and does not duplicate the
      # *.internal.carisey.dev certificate declared in proxy.nix.
      dnsProvider = cfg.settings.acme.dnsProvider;
      environmentFile = cfg.settings.acme.environmentFile;
      # The post-run hook runs as root after the ACME module has restored
      # acme:acme ownership, so we can safely write outside of /var/lib/acme.
      postRun = copyCerts;
      reloadServices = ["postgresql.service"];
    };

    # Allow the order unit's root post-run hook to write to sslDir
    # (`acme-order-renew-*` runs with ProtectSystem=strict).
    systemd.services."acme-order-renew-${certName}".serviceConfig.ReadWritePaths = ["-${sslDir}"];
  });
}
