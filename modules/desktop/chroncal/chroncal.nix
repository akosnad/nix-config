{
  flake.modules.homeManager.desktop = {
    programs.chroncal = {
      enable = true;
      settings = {
        ui.week_start = "monday";
      };
    };

    home.persistence."/persist".directories = [
      ".local/share/chroncal"
    ];
  };
}
