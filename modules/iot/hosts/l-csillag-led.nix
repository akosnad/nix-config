{ config, ... }:
{
  config.flake.devices.l-csillag-led = {
    mac = "FC:E8:C0:E1:BF:24";
    ip = "10.4.1.11";
    blockInternetAccess = true;
    connectionMedium = "wifi";
  };

  config.flake.modules.esphome."hosts/l-csillag-led" = {
    imports = with config.flake.modules.esphome; [
      wifi
    ];

    hostPlatform = "esp32";
    settings = {
      esphome.friendly_name = "Csillag fénysor";
      esp32 = {
        board = "lolin32";
        framework.type = "esp-idf";
      };

      output = [{
        platform = "ledc";
        id = "led_out";
        pin = 27;
        frequency = "1220Hz";
        dithering = true;
      }];

      e131 = { };

      light = [
        {
          platform = "partition";
          id = "led";
          name = "LED";
          icon = "mdi:led-strip-variant";
          restore_mode = "RESTORE_DEFAULT_ON";
          segments = [{ single_light_id = "led_internal"; }];
          effects = [
            { e131 = { universe = 2; channels = "MONO"; }; }
            { pulse = { }; }
            {
              pulse = {
                name = "Fase Pulse";
                transition_length = "0.5s";
                update_interval = "0.5s";
                min_brightness = "0%";
                max_brightness = "100%";
              };
            }
            {
              pulse = {
                name = "Slow Pulse";
                transition_length = "500ms";
                update_interval = "2s";
              };
            }
            {
              pulse = {
                name = "Asymmetrical Pulse";
                transition_length = {
                  on_length = "1s";
                  off_length = "500ms";
                };
                update_interval = "1.5s";
              };
            }
          ];
        }
        {
          platform = "monochromatic";
          id = "led_internal";
          output = "led_out";
          internal = true;
        }
      ];

      binary_sensor = [
        {
          platform = "gpio";
          pin = {
            number = "GPIO17";
            mode = { input = true; pullup = true; };
          };
          id = "sw";
          name = "Kapcsoló";
          filters = [{ delayed_on_off = "30ms"; }];
        }
        {
          platform = "gpio";
          pin = {
            number = "GPIO13";
            inverted = true;
            mode = { input = true; pullup = true; };
          };
          id = "button";
          name = "Gomb";
          filters = [{ delayed_on_off = "30ms"; }];
          on_multi_click = [
            {
              timing = [ "ON for at most 400ms" ];
              "then"."light.toggle" = "led";
            }
            {
              timing = [ "ON for at least 500ms" ];
              "then" = [{
                while = {
                  condition."binary_sensor.is_on" = "button";
                  "then" =
                    let
                      granularity = "50ms";
                      relative_brightness = "1%";
                    in
                    [
                      {
                        "if" = {
                          condition."binary_sensor.is_on" = "sw";
                          "then"."light.dim_relative" = {
                            id = "led";
                            inherit relative_brightness;
                            transition_length = granularity;
                          };
                          "else"."light.dim_relative" = {
                            id = "led";
                            relative_brightness = "-${relative_brightness}";
                            transition_length = granularity;
                          };
                        };
                      }
                      { delay = granularity; }
                    ];
                };
              }];
            }
          ];
        }
      ];
    };
  };
}
