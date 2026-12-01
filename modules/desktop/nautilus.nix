{
  config.flake.modules.nixos.desktop =
    { pkgs, ... }:
    {
      services.gvfs.enable = true;
      environment.systemPackages = with pkgs; [ nautilus ];
      programs.nautilus-open-any-terminal.enable = true;
    };

  config.flake.modules.homeManager.desktop = { pkgs, ... }: {
    xdg.dataFile."thumbnailers/exiv2raw.thumbnailer".source = "${pkgs.exiv2-thumbnailer}/share/thumbnailers/exif2raw.thumbnailer";
  };
}
