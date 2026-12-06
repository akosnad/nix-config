{
  config.flake.modules.nixos.base = { config, inputs, pkgs, lib, ... }:
    let
      # Only enable auto upgrade if current config came from a clean tree
      # This avoids accidental auto-upgrades when working locally.
      isClean = inputs.self ? rev;
      hasRebootWindow = config.system.autoUpgrade.rebootWindow != null;
      ciApi = "https://ci.fzt.one/api/repos/github/akosnad/nix-config";
      systemAttr = "checks.${config.nixpkgs.hostPlatform.system}.nixos-${config.networking.hostName}";
      autoUpgradeSubstituters = [
        "https://cache.nixos.org/"
        "https://nix.fzt.one/"
        "https://nix-community.cachix.org/"
      ];

      upgradeTriggerScript = pkgs.writeShellApplication {
        name = "nixos-upgrade-trigger";
        runtimeInputs = with pkgs; [ systemd ];
        text = ''
          systemctl --no-block start nixos-upgrade.service
        '';
      };
    in
    {
      system.autoUpgrade = {
        enable = isClean;
        dates = lib.mkDefault "hourly";
        flags = [ "--refresh" "--accept-flake-config" ];
        flake = "github:akosnad/nix-config";
      };

      services.webhook = lib.mkIf config.system.autoUpgrade.enable {
        enable = true;
        hooks.nixos-upgrade-trigger = {
          execute-command = lib.getExe (pkgs.writeShellScriptBin "nixos-upgrade-trigger-hook" "/run/wrappers/bin/sudo ${lib.getExe upgradeTriggerScript}");
          trigger-rule.or = [
            # only allow tailnet
            { match = { type = "ip-whitelist"; ip-range = "100.64.0.0/10"; }; }
            { match = { type = "ip-whitelist"; ip-range = "fd7a:115c:a1e0::/48"; }; }

            { match = { type = "ip-whitelist"; ip-range = "127.0.0.0/8"; }; }
          ];
        };
      };
      security.sudo.extraConfig = lib.mkIf config.system.autoUpgrade.enable ''
        ${config.services.webhook.user} ALL=(root) NOPASSWD: ${lib.getExe upgradeTriggerScript}
      '';

      # Only run if current config (self) is older than the new one.
      systemd.services.nixos-upgrade = lib.mkIf config.system.autoUpgrade.enable {
        serviceConfig = {
          # set a low priority
          Nice = "15";
          IOSchedulingPriority = "7";
          RuntimeDirectory = "nixos-upgrade";
          EnvironmentFile = "-/run/nixos-upgrade/env";

          ExecCondition = lib.getExe (
            pkgs.writeShellApplication {
              name = "check-nixos-upgrade";
              runtimeInputs = with pkgs; [ curl jq ];
              text = ''
                # check if system derivation is built upstream (i.e. by CI/CD or available from substituters)
                # it's important we query upstream once. it keeps this upgrade invocation atomic

                # find latest commit on default branch
                upstream="$(curl -fsL https://api.github.com/repos/akosnad/nix-config/commits/HEAD)"
                upstreamModified="$( (jq -r .commit.committer.date | date -f- "+%s") <<<"$upstream")"
                upstreamTreeHash="$(jq -r .commit.tree.sha <<<"$upstream")"

                # check if our current revision is on the default branch, otherwise avoid downgrading
                selfRev="$(nix flake metadata self --json | jq -r '.revision')"
                cmp="$(curl -fsSL https://api.github.com/repos/akosnad/nix-config/compare/"$selfRev"...HEAD)"
                if jq -e '.behind_by > 0' <<<"$cmp" >/dev/null; then
                  # main branch has commits behind by this branch
                  #
                  # main is behind; don't downgrade
                  exit 1
                fi

                # check if latest upstream config is newer than current (sanity check)
                selfModified="$(nix flake metadata self --json | jq '.lastModified')"
                test "$upstreamModified" -gt "$selfModified"

                # find latest build corresponding for the found tree hash
                # result is ordered by build number descending
                build="$(curl -fsSL "${ciApi}/builds" | jq "[.items[] | select(.tree_hash == \"$upstreamTreeHash\")][0]")"
                buildNum="$(jq -r '.number' <<< "$build")"

                # check if build start date is not older than last revision (sanity check)
                test "$(jq -r '.started_at' <<< "$build" | date -f- '+%s')" -gt "$upstreamModified"

                # check if build has completed and is successful
                jq -e '.status == "succeeded"' <<< "$build" > /dev/null

                # at this point we have a build we can do the upgrade to
                printf 'NIXOS_CI_BUILD_NUM=%s\n' "$buildNum" >> /run/nixos-upgrade/env
              '';
            });

          ExecStart = lib.mkForce (lib.getExe (
            pkgs.writeShellApplication {
              name = "nixos-upgrade";
              runtimeInputs = with pkgs; [ coreutils curl jq nix systemd ];
              text = ''
                getSystemClosure() {
                  outPath="$(curl -fsSL "${ciApi}/builds/$NIXOS_CI_BUILD_NUM/attrs" | jq -r "[.items[] | select(.attr == \"${systemAttr}\")][0].outputs.out")"
                  # fetch and return store path of built system closure
                  nix-store --realise "$outPath" --no-fallback --max-silent-time 300 --timeout 1800 --option substituters '${builtins.concatStringsSep " " autoUpgradeSubstituters}'
                }

                canReboot() {
                  ${if !hasRebootWindow then "# no reboot window configured, skipping check" else /* bash */ ''
                    now="$(date +%s)"
                    lower="$(date --date="${config.system.autoUpgrade.rebootWindow.lower}" +%s)"
                    upper="$(date --date="${config.system.autoUpgrade.rebootWindow.upper}" +%s)"
                    if [[ ("$now" -lt "$lower") || ("$now" -gt "$upper") ]]; then
                      echo "Outside reboot window"
                      return 1
                    fi
                    echo "Inside reboot window"
                  ''}
                  return 0
                }

                apply() {
                  # bump system profile, creating a new one if needed
                  profile="/nix/var/nix/profiles/system"
                  nix-env --profile "$profile" --set "$1"

                  ${if config.system.autoUpgrade.allowReboot then /* bash */ ''
                    if canReboot; then
                      # we're inside the reboot window or no window is defined
                      "$profile"/bin/switch-to-configuration "boot"
                      shutdown -r +1 "nixos-upgrade: rebooting now to apply upgrade"
                    else
                      # we're outside the reboot window
                      "$profile"/bin/switch-to-configuration "${config.system.autoUpgrade.operation}"
                    fi
                  '' else /* bash */ ''
                    # reboot is not allowed
                    "$profile"/bin/switch-to-configuration "${config.system.autoUpgrade.operation}"
                  ''}
                }

                newPath="$(getSystemClosure)"
                apply "$newPath"
              '';
            }));
        };
      };
    };
}
