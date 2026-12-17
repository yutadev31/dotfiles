{ inputs, pkgs, ... }: {
  home.packages = [ pkgs.hyprpaper ];

  xdg.configFile."hypr/hyprland.lua".source = ../../../../home/.config/hypr/hyprland.lua;
  xdg.configFile."hypr/hyprpaper.conf".source = ../../../../home/.config/hypr/hyprpaper.conf;
  xdg.configFile."hypr/config/animations.lua".source =
    ../../../../home/.config/hypr/config/animations.lua;
  xdg.configFile."hypr/config/appearance.lua".source =
    ../../../../home/.config/hypr/config/appearance.lua;
  xdg.configFile."hypr/config/input.lua".source = ../../../../home/.config/hypr/config/input.lua;
  xdg.configFile."hypr/config/keybinds.lua".source =
    ../../../../home/.config/hypr/config/keybinds.lua;
  xdg.configFile."hypr/config/programs.lua".source =
    ../../../../home/.config/hypr/config/programs.lua;
  xdg.configFile."hypr/plugins/split-monitor-workspaces".source = inputs.split-monitor-workspaces;

  home.file.".local/share/wallpapers/smile_original.png".source =
    ../../../../home/.local/share/wallpapers/smile_original.png;

  systemd.user.targets.hyprland-session = {
    Unit = {
      Description = "Hyprland compositor session";
      Documentation = [ "man:systemd.special" ];

      BindsTo = [ "graphical-session.target" ];
      Wants = [ "graphical-session-pre.target" ];
      After = [ "graphical-session-pre.target" ];
    };
  };
}
