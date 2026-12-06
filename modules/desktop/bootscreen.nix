{
  config.flake.modules.nixos.desktop = {
    console = {
      useXkbConfig = true;
      earlySetup = false;
    };

    services.bootvine = {
      enable = true;
      settings = {
        timing.keep-final-frame-for = "2000ms";
      };
    };

    boot = {
      loader.timeout = 0;
      kernelParams = [
        "quiet"
        "loglevel=3"
        "systemd.show_status=auto"
        "udev.log_level=3"
        "rd.udev.log_level=3"
        "vt.global_cursor_default=0"
      ];
      consoleLogLevel = 0;
    };
  };
}
