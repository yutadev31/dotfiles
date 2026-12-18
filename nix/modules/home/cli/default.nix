{
  # Btop (top)
  xdg.configFile."btop/theme/vesper.theme".source = ../../../../home/.config/btop/themes/vesper.theme;
  programs.btop = {
    enable = true;
    settings = {
      color_theme = "vesper";
      theme_background = false;
      vim_keys = true;
    };
  };
}
