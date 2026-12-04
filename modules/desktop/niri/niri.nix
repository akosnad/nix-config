{ lib, ... }:
{
  config.flake.modules.nixos.desktop = {
    programs.niri.enable = true;
    # programs.niri.enable also enables the gnome keyring which is not what we want
    services.gnome.gnome-keyring.enable = lib.mkForce false;

    environment.etc."greetd/environments".text = "niri-session";

    specialisation.light.configuration = {
      home-manager.sharedModules = [{
        wayland.windowManager.niri.settings = {
          cursor.xcursor-theme = lib.mkForce "Quintom_Snow";
        };
      }];
    };
  };

  config.flake.modules.homeManager.desktop = { pkgs, lib, config, ... }: {
    xdg.portal.configPackages = [ config.wayland.windowManager.niri.package ];
    xdg.portal.extraPortals = [ pkgs.xdg-desktop-portal-gnome ];

    wayland.windowManager.niri = {
      enable = true;
      settings = {
        input = {
          keyboard = {
            track-layout = "global";
            repeat-delay = 150;
            repeat-rate = 50;
            xkb = {
              layout = "us,hu";
              options = "grp:caps_toggle";
              model = "";
              rules = "";
              variant = "";
            };
          };
          touchpad = {
            tap = { };
            natural-scroll = { };
          };
          focus-follows-mouse = { };
          mouse.accel-profile = "flat";
        };

        cursor = {
          xcursor-theme = "Quintom_Ink";
          xcursor-size = 24;
          hide-after-inactive-ms = 1000;
        };

        layout = {
          gaps = 16;
          struts = {
            left = 0;
            right = 0;
            top = 0;
            bottom = 0;
          };
          border.off = { };
          focus-ring.off = { };
          shadow = {
            on = { };
            offset._props = {
              x = 0.0;
              y = 5.0;
            };
            softness = 30.0;
            spread = 5.0;
            draw-behind-window = false;
            color = "#00000070";
          };
          default-column-width = { };
          center-focused-column = "never";
        };
        prefer-no-csd = { };
        screenshot-path = "~/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png";

        _children = [
          {
            window-rule = {
              geometry-corner-radius = let x = 12.0; in [ x x x x ];
              clip-to-geometry = true;
            };
          }
        ];
      };
    };



    home.activation.niriTransition = {
      before = [ "writeBoundary" ];
      after = [ ];
      data = ''
        for sock in /run/user/"$(id -u)"/niri.wayland-*.sock; do
          export NIRI_SOCKET="$sock"
          run ${lib.getExe config.wayland.windowManager.niri.package} msg action do-screen-transition -d 2000 || true
        done
        unset NIRI_SOCKET
      '';
    };
  };
}
