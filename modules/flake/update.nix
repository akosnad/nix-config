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

    onEvent.pull_request.merge-flake-update = withSystem config.defaultEffectSystem ({ pkgs, ... }:
      (nixbotEffects pkgs).mkEffect {
        when = {
          branches = [ "main" ];
          modified = [ "flake.lock" ];
        };
        inputs = [ pkgs.jq ];
        effectScript = ''
          jq -r '"PR #\(.pullRequest.number): \(.pullRequest.headRef) -> \(.pullRequest.baseRef)"' "$NIXBOT_EVENT_JSON"
        '';
      });
  };
}
