{
  flake.modules.nixos.forgejo = { config, ... }:
    let
      cfg = config.services.forgejo;
    in
    {
      services.forgejo = {
        enable = true;
        database = {
          type = "postgres";
        };
        settings = {
          server = {
            DOMAIN = "git.fzt.one";
            PROTOCOL = "http+unix";
            ROOT_URL = "https://git.fzt.one";
          };
          service = {
            # disallow local accounts
            DISABLE_REGISTRATION = true;
          };
          oauth2_client = {
            ENABLE_AUTO_REGISTRATION = true;
            UPDATE_AVATAR = true;
          };
        };
      };

      services.openssh.openFirewall = true;

      environment.persistence."/persist".directories = [{
        directory = cfg.stateDir;
        inherit (cfg) user group;
        mode = "u=rwx,g=rx,o=";
      }];
      systemd.tmpfiles.rules = [
        # ensure custom dir exists
        # otherwise forgejo-secrets.service fails to start
        "d /persist${cfg.customDir} 0750 ${cfg.user} ${cfg.group} -"
      ];

      services.restic.backups.persist.exclude = map (x: "/persist${x}") [
        cfg.settings.log.ROOT_PATH
      ];

      services.nginx = {
        virtualHosts."git.fzt.one" = {
          enableACME = true;
          forceSSL = true;
          locations."/" = {
            proxyPass = "http://forgejo";
            recommendedProxySettings = true;
            recommendedUwsgiSettings = true;
            extraConfig = ''
              client_max_body_size 512M;
            '';
          };
        };
        upstreams.forgejo.servers."unix:${cfg.settings.server.HTTP_ADDR}" = { };
      };
    };
}
