{
  imports = [
    ./firefox.nix
  ];

  programs.google-chrome.enable = true;

  services.syncthing.enable = true;
}
