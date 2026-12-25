# hercules-ci-effects' flake module only knows about `onPush` and `onSchedule`.
# nixbot additionally supports `onEvent.<event>.<name>` effects, so declare the
# option here and forward it to the generated `herculesCI` flake output.
# TODO: remove once upstream defines a flake-parts lib
{ lib, ... }:
{
  herculesCI = { config, ... }: {
    options.onEvent = lib.mkOption {
      type = lib.types.lazyAttrsOf (lib.types.lazyAttrsOf lib.types.raw);
      default = { };
      description = ''
        nixbot event effects, keyed by event name (`pull_request`, `comment`,
        `pull_request_closed`, `build_finished`) and effect name.
        See https://github.com/Mic92/nixbot/blob/main/docs/EFFECTS.md
      '';
    };
    config.out.onEvent = config.onEvent;
  };
}
