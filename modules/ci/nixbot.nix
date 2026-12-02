{ inputs, lib, ... }:
{
  config.flake.modules.nixos.ci = { config, ... }:
    let
      domain = "ci.fzt.one";
      nixbotSecretKeys = map (s: "nixbot-${s}") [
        "github-app-key"
        "github-ssh-key"
        "webhook-secret"
        "github-oauth-secret"
        "uranus-deploy-key"
      ];
      nixbotSecrets = lib.genAttrs nixbotSecretKeys (_n: { sopsFile = ./secrets.yaml; });

      secretsCfg = config.sops.secrets;
    in
    {
      imports = [ inputs.nixbot.nixosModules.nixbot ];

      services.nixbot = rec {
        enable = true;
        inherit domain;
        useHTTPS = true;
        nginx.enable = true;
        buildSystems = [
          "x86_64-linux"
          "aarch64-linux"
        ];
        evalMaxMemorySize = 16 * 1024 / evalWorkerCount;
        evalWorkerCount = 4;
        admins = [ "github:akosnad" ];
        github = {
          enable = true;
          topic = "nixbot-akosnad";
          userAllowlist = [ "akosnad" ];
          appId = 6029629;
          appSecretKeyFile = "${secretsCfg.nixbot-github-app-key.path}";
          webhookSecretFile = "${secretsCfg.nixbot-webhook-secret.path}";
          oauthId = "Iv23liKJjVYzrxu4US73";
          oauthSecretFile = "${secretsCfg.nixbot-github-oauth-secret.path}";
        };
        effects.perRepoSecretFiles = {
          "github:akosnad/personal-site" = config.sops.secrets.nixbot-uranus-deploy-key.path;
        };
      };

      services.postgresqlBackup.databases = [ "nixbot" ];

      services.nginx.virtualHosts."${domain}" = {
        listen = [{ addr = "0.0.0.0"; port = 8180; ssl = false; }];
      };

      networking.firewall.allowedTCPPorts = [
        # nixbot HTTP
        8180
      ];

      sops.secrets = nixbotSecrets;

      programs.ssh.extraConfig = ''
        Host github.com
          User git
          IdentityFile ${config.sops.secrets.nixbot-github-ssh-key.path}
          IdentitiesOnly yes
      '';

      environment.persistence."/persist".directories = [
        {
          directory = "/var/lib/nixbot";
          mode = "750";
          user = "nixbot";
          group = "nixbot";
        }
      ];
    };
}
