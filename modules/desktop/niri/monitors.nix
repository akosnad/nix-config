{ lib, ... }:
{
  config.flake.modules.homeManager.base = { config, ... }:
    {
      wayland.windowManager.niri.settings = {
        _children =
          let
            mkOutput =
              m: with m; if !enabled then { output = { _args = [ m.name ]; off = { }; }; } else {
                output = {
                  _args = [ m.name ];
                  focus-at-startup = lib.mkIf primary { };
                  mode._args = [ "${toString width}x${toString height}@${toString refreshRate}" ];
                  position._props = {
                    inherit x y;
                  };
                  scale._args = [ scale ];
                  transform._args = [ (if rotation == 0 then "normal" else if rotation < 0 then toString (rotation + 360) else toString rotation) ];
                  variable-refresh-rate = lib.mkIf (vrr != null) { _props.on-demand = if vrr != null then vrr != 0 else false; };
                };
              };
          in
          map mkOutput config.monitors;
      };
    };
}
