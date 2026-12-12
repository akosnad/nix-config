let
  stylix.targets = {
    gtk.enable = true;
    qt.enable = true;
    gnome.enable = true;
  };
in
{
  config.flake.modules.homeManager.desktop = {
    stylix.targets = stylix.targets // {
      kde.enable = true;
    };
  };
  config.flake.modules.nixos.desktop = {
    stylix.targets = stylix.targets;
  };
}
