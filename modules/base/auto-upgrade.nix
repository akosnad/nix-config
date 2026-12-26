{
  config.flake.modules.nixos.base = { config, inputs, pkgs, lib, ... }:
    let
      # Only enable auto upgrade if current config came from a clean tree
      # This avoids accidental auto-upgrades when working locally.
      isClean = inputs.self ? rev;
      hasRebootWindow = config.system.autoUpgrade.rebootWindow != null;
      ciApi = "https://ci.fzt.one/api/repos/github/akosnad/nix-config";
      githubApi = "https://api.github.com/repos/akosnad/nix-config";
      systemAttr = "checks.${config.nixpkgs.hostPlatform.system}.nixos-${config.networking.hostName}";
      systemProfile = "/nix/var/nix/profiles/system";
      # "<system out path> <default-branch commit>" of the last auto-upgrade.
      # Nixbot builds PRs from a local merge commit and reuses that build for the
      # same tree on the default branch, so the closure's own revision may not
      # exist upstream. This records the upstream commit the closure was taken for.
      # TODO: drop once https://github.com/Mic92/nixbot/issues/337 is resolved.
      upgradeStateDir = "/var/lib/nixos-upgrade";
      upgradeStateFile = "${upgradeStateDir}/installed";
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
      # Persist the whole directory, because the state file is replaced with `mv`,
      # which fails on a bind-mounted file.
      environment.persistence."/persist".directories = lib.mkIf config.system.autoUpgrade.enable [
        upgradeStateDir
      ];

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
          StateDirectory = "nixos-upgrade";
          EnvironmentFile = "-/run/nixos-upgrade/env";

          ExecCondition = lib.getExe (
            pkgs.writeShellApplication {
              name = "check-nixos-upgrade";
              runtimeInputs = with pkgs; [ coreutils curl jq ];
              text = ''
                # check if system derivation is built by CI/CD.
                # it's important we query upstream once. it keeps this upgrade invocation atomic.

                # find latest commit on default branch, the target of this upgrade.
                upstream="$(curl -fsSL ${githubApi}/commits/HEAD)"
                upstreamRev="$(jq -er '.sha | strings' <<<"$upstream")"
                upstreamTreeHash="$(jq -r .commit.tree.sha <<<"$upstream")"

                # Prefer the commit recorded by the last auto-upgrade, but only
                # while the system profile still points at the closure it installed.
                selfRev=""
                if [[ -r ${upgradeStateFile} ]]; then
                  read -r recordedOutPath recordedRev <${upgradeStateFile} || true
                  if [[ -n "''${recordedRev:-}" && "''${recordedOutPath:-}" == "$(readlink -f ${systemProfile})" ]]; then
                    selfRev="$recordedRev"
                  fi
                fi
                if [[ -z "$selfRev" ]]; then
                  metadata="$(nix flake metadata self --json)"
                  selfRev="$(jq -er '.revision | strings' <<<"$metadata")"
                fi

                compareWithHead() {
                  local response
                  response="$(curl -sS -w '\n%{http_code}' "${githubApi}/compare/$1...HEAD")"
                  compareStatus="''${response##*$'\n'}"
                  compareBody="''${response%$'\n'*}"
                }

                compareWithHead "$selfRev"
                canUpgrade=false
                if [[ "$compareStatus" == "200" ]]; then
                  if ! jq -e '(.behind_by | type == "number") and (.ahead_by | type == "number")' <<<"$compareBody" >/dev/null; then
                    echo "GitHub compare response is missing commit counts" >&2
                    exit 1
                  fi
                  if jq -e '.behind_by == 0 and .ahead_by == 0' <<<"$compareBody" >/dev/null; then
                    # already up-to-date
                    exit 1
                  fi
                  if jq -e '.behind_by == 0 and .ahead_by > 0' <<<"$compareBody" >/dev/null; then
                    # current revision is an ancestor of default-branch HEAD
                    canUpgrade=true
                  fi
                elif [[ "$compareStatus" != "404" ]]; then
                  echo "GitHub compare request failed (HTTP $compareStatus)" >&2
                  exit 1
                fi

                if [[ "$canUpgrade" != true ]]; then
                  # Squash/rebase merges can replace the PR commit hash. Only
                  # accept that revision if its exact tree is now on the default branch.
                  repo="$(curl -fsSL ${githubApi})"
                  defaultBranch="$(jq -er '.default_branch | strings' <<<"$repo")"
                  selfCommit="$(curl -fsSL "${githubApi}/commits/$selfRev")"
                  selfTreeHash="$(jq -er '.commit.tree.sha | strings' <<<"$selfCommit")"
                  associatedPullRequests="$(curl -fsSL "${githubApi}/commits/$selfRev/pulls")"
                  mergeRev="$(jq -r --arg branch "$defaultBranch" --arg revision "$selfRev" '
                    [.[] | select(
                      .base.ref == $branch and
                      .head.sha == $revision and
                      .merged_at != null
                    )][0].merge_commit_sha // empty
                  ' <<<"$associatedPullRequests")"
                  if [[ -z "$mergeRev" ]]; then
                    echo "Current revision is not on default branch or the tip of a PR merged into it" >&2
                    exit 1
                  fi

                  mergeCommit="$(curl -fsSL "${githubApi}/commits/$mergeRev")"
                  mergeTreeHash="$(jq -er '.commit.tree.sha | strings' <<<"$mergeCommit")"
                  if [[ "$selfTreeHash" != "$mergeTreeHash" ]]; then
                    echo "Merged PR tree differs from the current revision; refusing upgrade" >&2
                    exit 1
                  fi

                  compareWithHead "$mergeRev"
                  if [[ "$compareStatus" != "200" ]] ||
                    ! jq -e '(.behind_by | type == "number") and (.ahead_by | type == "number")' <<<"$compareBody" >/dev/null; then
                    echo "Could not compare merged PR revision with default-branch HEAD" >&2
                    exit 1
                  fi
                  if jq -e '.behind_by > 0' <<<"$compareBody" >/dev/null; then
                    echo "Merged PR revision is not an ancestor of default-branch HEAD" >&2
                    exit 1
                  fi
                  if jq -e '.ahead_by == 0' <<<"$compareBody" >/dev/null; then
                    # the merged PR tree is already at default-branch HEAD
                    exit 1
                  fi
                  if ! jq -e '.behind_by == 0 and .ahead_by > 0' <<<"$compareBody" >/dev/null; then
                    echo "Merged PR revision is not an ancestor of default-branch HEAD" >&2
                    exit 1
                  fi
                fi

                # find latest build corresponding to the found tree hash.
                # result is ordered by descending build numbers.
                build="$(curl -fsSL "${ciApi}/builds" | jq "[.items[] | select(.tree_hash == \"$upstreamTreeHash\")][0]")"
                buildNum="$(jq -r '.number' <<< "$build")"

                # check if build has completed and is successful
                jq -e '.status == "succeeded"' <<< "$build" > /dev/null

                # at this point we have a build we can do the upgrade to
                printf 'NIXOS_CI_BUILD_NUM=%s\nNIXOS_UPGRADE_REV=%s\n' "$buildNum" "$upstreamRev" >> /run/nixos-upgrade/env
              '';
            });

          ExecStart = lib.mkForce (lib.getExe (
            pkgs.writeShellApplication {
              name = "nixos-upgrade";
              runtimeInputs = with pkgs; [ coreutils curl jq nix systemd ];
              text = ''
                profile="${systemProfile}"
                outPath="$(curl -fsSL "${ciApi}/builds/$NIXOS_CI_BUILD_NUM/attrs" | jq -er "[.items[] | select(.attr == \"${systemAttr}\")][0].outputs.out | strings")"

                # this does two things:
                # 1. bump system profile, creating a new one if needed
                # 2. fetch the system closure if it doesn't yet exist in the local store
                nix-env --profile "$profile" --set "$outPath" \
                   --no-fallback --max-silent-time 300 --timeout 1800 --option substituters '${builtins.concatStringsSep " " autoUpgradeSubstituters}'

                printf '%s %s\n' "$(readlink -f "$profile")" "$NIXOS_UPGRADE_REV" >${upgradeStateFile}.tmp
                mv ${upgradeStateFile}.tmp ${upgradeStateFile}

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
              '';
            }));
        };
      };
    };
}
