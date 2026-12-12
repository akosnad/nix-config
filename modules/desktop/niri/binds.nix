{ lib, ... }:
{
  flake.modules.homeManager.desktop = { pkgs, ... }:
    let
      exe = lib.mapAttrs (_: lib.getExe) pkgs;
    in
    {
      wayland.windowManager.niri.settings = {
        binds = with exe; {
          "Mod+Shift+slash".show-hotkey-overlay = { };

          # spawn hotkeys
          "Mod+Return".spawn = "kitty";
          "Mod+Q".spawn = "glide";
          "Mod+E".spawn = "nautilus";
          "Mod+F".toggle-window-floating = { };
          "Menu".spawn = "wofi-launch";
          "Mod+Menu".spawn = "comma-gui";
          "Mod+Backspace".spawn = "toggle-theme";
          "Mod+N".spawn = [ "swaync-client" "-t" ];
          "Mod+G".spawn = "toggle-gammastep";
          "Mod+D".spawn = [ "hyprlock" "--grace" "0" ];
          "Mod+Alt+D" = {
            spawn = [ "systemctl" "suspend" ];
            _props.allow-when-locked = true;
          };
          "Mod+W".spawn = "cycle-wallpaper";

          # overview, layout manipulation
          "Alt+Space".toggle-overview = { };
          "Mod+Space".toggle-column-tabbed-display = { };
          "Mod+F11".fullscreen-window = { };
          "Mod+equal".switch-preset-column-width = { };
          "Mod+minus".switch-preset-column-width-back = { };

          # window and column manipulation
          "Mod+Escape".close-window = { };
          "Mod+Shift+Escape".quit = { };
          "Mod+Shift+Up".move-window-to-workspace-up = { };
          "Mod+Shift+K".move-window-to-workspace-up = { };
          "Mod+Shift+Down".move-window-to-workspace-down = { };
          "Mod+Shift+J".move-window-to-workspace-down = { };
          "Mod+C".maximize-column = { };

          # window and column navigation
          "Mod+Left".focus-column-left = { };
          "Mod+H".focus-column-left = { };
          "Mod+Right".focus-column-right = { };
          "Mod+L".focus-column-right = { };
          "Mod+Up".focus-window-up = { };
          "Mod+K".focus-window-up = { };
          "Mod+Down".focus-window-down = { };
          "Mod+J".focus-window-down = { };

          # workspace navigation
          "Mod+Ctrl+Up".focus-workspace-up = { };
          "Mod+Ctrl+K".focus-workspace-up = { };
          "Mod+Ctrl+Down".focus-workspace-down = { };
          "Mod+Ctrl+J".focus-workspace-down = { };
          "Mod+WheelScrollDown" = {
            _props.cooldown-ms = 150;
            focus-workspace-down = { };
          };
          "Mod+WheelScrollUp" = {
            _props.cooldown-ms = 150;
            focus-workspace-up = { };
          };

          # workspace manipulation
          "Mod+Alt+Left".move-workspace-to-monitor-left = { };
          "Mod+Alt+H".move-workspace-to-monitor-left = { };
          "Mod+Alt+Right".move-workspace-to-monitor-right = { };
          "Mod+Alt+L".move-workspace-to-monitor-right = { };
          "Mod+Alt+Up".move-workspace-to-monitor-up = { };
          "Mod+Alt+K".move-workspace-to-monitor-up = { };
          "Mod+Alt+Down".move-workspace-to-monitor-down = { };
          "Mod+Alt+J".move-workspace-to-monitor-down = { };

          # monitor navigation
          "Mod+Ctrl+Left".focus-monitor-left = { };
          "Mod+Ctrl+H".focus-monitor-left = { };
          "Mod+Ctrl+Right".focus-monitor-right = { };
          "Mod+Ctrl+L".focus-monitor-right = { };

          # media
          "Mod+KP_Left".spawn = [ playerctl "previous" ];
          "Mod+KP_Begin".spawn = [ playerctl "play-pause" ];
          "Mod+KP_Right".spawn = [ playerctl "next" ];
          "XF86AudioPlay".spawn = [ playerctl "play-pause" ];
          "XF86AudioPause".spawn = [ playerctl "play-pause" ];
          "XF86AudioMute".spawn = [ pamixer "-t" ];
          "XF86AudioRaiseVolume".spawn = [ pamixer "-i" "5" ];
          "XF86AudioLowerVolume".spawn = [ pamixer "-d" "5" ];

          # screen brightness
          "XF86MonBrightnessUp".spawn = [ brightnessctl "-c" "backlight" "set" "+5%" ];
          "XF86MonBrightnessDown".spawn = [ brightnessctl "-c" "backlight" "set" "5%-" ];
        };
      };
    };
}
