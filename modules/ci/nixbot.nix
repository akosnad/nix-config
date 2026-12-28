{ inputs, lib, ... }:
{
  config.flake.modules.nixos.ci = { config, pkgs, ... }:
    let
      domain = "ci.fzt.one";
      nixbotSecretKeys = map (s: "nixbot-${s}") [
        "webhook-secret"
        "uranus-deploy-key"
        "forgejo-token"
        "oidc-client-secret"
        "ssh-key"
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
        admins = [ "oidc:auth.fzt.one:702e7ebb-c8ee-4c59-9e9a-a3c1b747bb42" ];
        privateRepoViewers = {
          "*" = [ "oidc:auth.fzt.one:702e7ebb-c8ee-4c59-9e9a-a3c1b747bb42" ];
        };
        oidc = {
          enable = true;
          name = "auth.fzt.one";
          discoveryUrl = "https://auth.fzt.one/.well-known/openid-configuration";
          clientId = "b59e3d1c-0286-4ec4-bf55-e7d7837446ab";
          clientSecretFile = secretsCfg.nixbot-oidc-client-secret.path;
        };
        gitea = {
          enable = true;
          instanceUrl = "https://git.fzt.one";
          tokenFile = secretsCfg.nixbot-forgejo-token.path;
          userAllowlist = [ "akosnad" ];
          sshPrivateKeyFile = secretsCfg.nixbot-ssh-key.path;
          sshKnownHostsFile = pkgs.writeText "nixbot-ssh-known-hosts" (lib.pipe
            {
              "git.fzt.one" = ../hosts/uranus/ssh_host_ed25519_key.pub;
            } [
            (lib.mapAttrsToList (k: v: "${k} ${lib.pipe (builtins.readFile v) [(lib.match "^(ssh-ed25519 .*) .*$") lib.head ]}"))
            (lib.concatStringsSep "\n")
          ]);
        };
        effects.perRepoSecretFiles = {
          "gitea:akosnad/personal-site" = config.sops.secrets.nixbot-uranus-deploy-key.path;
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
        Host git.fzt.one
          User forgejo
          IdentityFile ${config.sops.secrets.nixbot-ssh-key.path}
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
