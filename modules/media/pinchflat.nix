{
  flake.modules.nixos.media-server = { pkgs, config, ... }: {
    services.pinchflat = {
      enable = true;
      package = pkgs.pinchflat-ngx;
      mediaDir = "/media/Pinchflat";
      secretsFile = config.sops.secrets.pinchflat-env.path;
      extraConfig = {
        ENABLE_IPV6 = 1;
        POT_PROVIDER_URL = "http://127.0.0.1:4416";
      };
    };

    virtualisation.arion.projects.pinchflat.settings = {
      services = {
        bgutil-provider.service = {
          image = "brainicism/bgutil-ytdlp-pot-provider";
          container_name = "bgutil-provider";
          restart = "unless-stopped";
          labels = {
            "com.centurylinklabs.watchtower.enable" = "true";
          };
          ports = [ "127.0.0.1:4416:4416" ];
        };
      };
    };

    services.restic.backups.persist.exclude = map (x: "/persist/var/lib/pinchflat/${x}") [ "logs" "tmp" ];

    sops.secrets.pinchflat-env = {
      sopsFile = ../hosts/hyperion/secrets.yaml;
    };

    disko.devices.zpool.thesauros.datasets."media/Pinchflat".type = "zfs_fs";

    services.nginx.virtualHosts."pinchflat.${config.networking.domain}" = {
      forceSSL = true;
      enableACME = true;
      locations."/" = {
        proxyPass = "http://[::1]:${toString config.services.pinchflat.port}";
        proxyWebsockets = true;
        recommendedProxySettings = true;
      };
    };

    environment.persistence."/persist".directories = [{
      directory = "/var/lib/pinchflat";
      inherit (config.services.pinchflat) user group;
      mode = "u=rwx,g=rx,o=";
    }];
  };
}
