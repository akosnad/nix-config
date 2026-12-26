{ config, withSystem, inputs, ... }:
let
  nixbotEffects = pkgs: inputs.nixbot.lib.effects { inherit pkgs; };
in
{
  herculesCI = herculesCI: {

    onSchedule.update-flake = withSystem config.defaultEffectSystem ({ pkgs, ... }: {
      # time is specified in UTC
      #   UTC:  01:00
      #   CET:  02:00
      #   CEST: 03:00
      when.hour = 1;
      outputs.effects.update = (nixbotEffects pkgs).flakeUpdate {
        inherit (herculesCI.config.repo) forgeType;
        baseMergeMethod = "reset";
        autoMergeMethod = null;
        commitSummary = "chore(flake.lock): update";
      };
    });

    # Fast-forwards main to the flake-update PR head once its build is green,
    # so the commit hosts upgrade to is the exact commit nixbot built.
    onEvent.pull_request.merge-flake-update = withSystem config.defaultEffectSystem ({ pkgs, ... }:
      let
        inherit (herculesCI.config.repo) owner name;
        headBranch = "flake-update";
        baseBranch = "main";
      in
      (nixbotEffects pkgs).mkEffect {
        # nixbot only knows these conditions; `branches` matches the PR base.
        # Head branch and "only flake.lock" are checked in the script.
        when = {
          branches = [ baseBranch ];
          modified = [ "flake.lock" ];
          status = [ "succeeded" ];
        };
        lock = "merge-flake-update";
        secretsMap.token = { type = "GitToken"; };
        inputs = [ pkgs.jq ];
        effectScript = ''
          set -euo pipefail

          api="https://api.github.com/repos/${owner}/${name}"
          token="$(readSecretString token .token)"
          github() {
            curl --silent --show-error --location --fail-with-body \
              -H "Authorization: Bearer $token" \
              -H "Accept: application/vnd.github+json" \
              -H "X-GitHub-Api-Version: 2022-11-28" \
              "$@"
          }
          skip() {
            echo "Skipping: $*"
            exit 0
          }

          number="$(jq -er '.pullRequest.number' "$NIXBOT_EVENT_JSON")"
          builtRev="$(jq -er '.pullRequest.headRev' "$NIXBOT_EVENT_JSON")"

          # Re-read the PR instead of trusting the event; it may have changed since.
          pr="$(github "$api/pulls/$number")"
          [[ "$(jq -r '.state' <<<"$pr")" == open ]] || skip "PR #$number is not open"
          [[ "$(jq -r '.base.ref' <<<"$pr")" == ${baseBranch} ]] || skip "PR #$number does not target ${baseBranch}"
          [[ "$(jq -r '.head.ref' <<<"$pr")" == ${headBranch} ]] || skip "PR #$number is not from ${headBranch}"
          jq -e '.head.repo.full_name == .base.repo.full_name' <<<"$pr" >/dev/null \
            || skip "PR #$number comes from a fork"

          headRev="$(jq -er '.head.sha' <<<"$pr")"
          [[ "$headRev" == "$builtRev" ]] \
            || skip "PR #$number head moved from built $builtRev to $headRev"

          files="$(github "$api/pulls/$number/files?per_page=100")"
          if ! jq -e '.changed_files == 1' <<<"$pr" >/dev/null \
            || ! jq -e 'map(.filename) == ["flake.lock"]' <<<"$files" >/dev/null; then
            skip "PR #$number changes more than flake.lock: $(jq -r 'map(.filename) | join(", ")' <<<"$files")"
          fi

          baseRev="$(github "$api/git/ref/heads/${baseBranch}" | jq -er '.object.sha')"
          status="$(github "$api/compare/$baseRev...$headRev" | jq -er '.status')"
          case "$status" in
            ahead) ;;
            identical) skip "${baseBranch} is already at $headRev" ;;
            *)
              echo "Cannot fast-forward ${baseBranch} ($baseRev) to $headRev: $status" >&2
              exit 1
              ;;
          esac

          # force=false makes GitHub reject anything but a fast-forward,
          # even if ${baseBranch} moved after the comparison above.
          github -X PATCH "$api/git/refs/heads/${baseBranch}" \
            -d "$(jq -n --arg sha "$headRev" '{sha: $sha, force: false}')" >/dev/null
          echo "Fast-forwarded ${baseBranch} from $baseRev to $headRev (PR #$number)"
        '';
      });
  };
}
