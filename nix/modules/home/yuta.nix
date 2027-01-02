{
  flake,
  pkgs,
  inputs,
  ...
}:
let
  system = pkgs.stdenv.hostPlatform.system;

  username = "yuta";
  homeDirectory = "/home/${username}";
in
{
  imports = [
    flake.homeModules.common
  ];

  programs.obs-studio = {
    enable = true;
    plugins = [
      pkgs.obs-studio-plugins.wlrobs
      flake.packages.${system}.obs-hyprland-capture
    ];
  };

  home = {
    inherit username homeDirectory;

    packages = with pkgs; [
      # CLI Tools
      btop
      bubblewrap # depended on by codex
      codex
      eza
      fastfetch
      fd
      fish
      fzf
      ripgrep
      tlrc
      inputs.trash.packages.${system}.default
      inputs.llm-agents.packages.${system}.herdr

      # Git
      git
      gh

      # Neovim
      neovim
      tree-sitter

      # Desktop Tools
      brightnessctl
      dconf
      dunst
      # hypridle
      hyprland
      hyprlock
      hyprpaper
      hyprpicker
      playerctl
      rofi
      slurp
      syncthing
      xdg-user-dirs
      xdg-utils
      inputs.rubar.packages.${system}.default
      inputs.cpst.packages.${system}.default
      inputs.shot.packages.${system}.default
      inputs.notify.packages.${system}.default

      # Desktop Apps
      alacritty
      audacity
      blender
      blockbench
      firefox
      gimp
      google-chrome
      inkscape
      intellij-idea
      loupe
      nautilus
      obsidian
      pavucontrol
      prismlauncher
      slack
      vlc
      vscode
      inputs.llm-agents.packages.${system}.orca
      inputs.horizon.packages.${pkgs.stdenv.hostPlatform.system}.horizon-launcher
    ];
  };
}
