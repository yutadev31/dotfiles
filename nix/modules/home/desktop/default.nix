{
  imports = [
    # ./fcitx5.nix
    ./keyring.nix
    ./theme.nix
  ];

  # home.packages = with pkgs; [
  #   xdg-user-dirs
  #   xdg-utils
  #   dconf
  #   slurp
  #   playerctl
  #   pavucontrol
  #   brightnessctl
  #   hyprpicker
  #   xdg-desktop-portal-gtk
  #   xdg-desktop-portal-gnome
  #
  #   inputs.rubar.packages.${system}.default
  #   inputs.cpst.packages.${system}.default
  #   inputs.shot.packages.${system}.default
  #   inputs.notify.packages.${system}.default
  # ];

  services.gammastep = {
    enable = true;
    provider = "manual";
    latitude = 35.6;
    longitude = 139.6;
    temperature = {
      day = 5000;
      night = 4000;
    };
  };

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = "firefox.desktop";
      "x-scheme-handler/http" = "firefox.desktop";
      "x-scheme-handler/https" = "firefox.desktop";

      "inode/directory" = "org.gnome.Nautilus.desktop";
      "image/*" = "org.gnome.Loupe.desktop";
    };
  };
}
