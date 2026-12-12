{ lib, ... }:
let
  inherit (lib) mkIf mkEnableOption mkOption filterAttrs mapAttrsToList elem;
in
{
  flake.modules.homeManager.desktop = { pkgs, config, ... }:
    let
      cfg = config.programs.chroncal;
      tomlFormat = pkgs.formats.toml { };
    in
    {
      options.programs.chroncal = {
        enable = mkEnableOption "chroncal application";
        settings = mkOption {
          description = ''
            Settings to pass into the chroncal configuration file.
          '';
          inherit (tomlFormat) type;
          default = { };
        };
      };

      config = mkIf cfg.enable {
        programs.chroncal.settings.calendars = lib.pipe config.accounts.calendar.accounts [
          # TODO: declare own module in accounts.calencars.<name>.chroncal, with enable flag
          (filterAttrs (_: v: v.vdirsyncer.enable && (if v.vdirsyncer.itemTypes == null then true else elem "VEVENT" v.vdirsyncer.itemTypes)))
          # TODO: ability to order calendars
          (mapAttrsToList (n: v: {
            name = n;
            path = v.local.path;
            # TODO: declare chroncal color option
            color = mkIf (v.khal.color != null) v.khal.color;
          }))
        ];

        home.packages = [ pkgs.chroncal ];
        xdg.configFile."chroncal/config.toml".source = tomlFormat.generate "chroncal-config.toml" cfg.settings;
      };
    };
}
