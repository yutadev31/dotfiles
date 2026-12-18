{
  # Home Manager
  home.stateVersion = "25.05";
  programs.home-manager.enable = true;

  # Manual
  programs.man.man-db.enable = true;

  # SSH
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
  };
}
