{ pkgs, ... }: {
  xdg.dataFile."rofi/themes/vesper.rasi".source =
    ../../../../home/.local/share/rofi/themes/vesper.rasi;

  programs.rofi = {
    enable = true;
    theme = "vesper";
    settings = {
      terminal = "${pkgs.alacritty}/bin/alacritty";
    };
  };
}
