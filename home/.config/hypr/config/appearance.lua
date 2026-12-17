hl.config({
  general = {
    gaps_in = 8,
    gaps_out = 15,
    border_size = 3,
    col = {
      active_border = "rgba(7aa2f7dd)",
      inactive_border = "rgba(00000000)",
    },
    layout = "dwindle",
  },
  decoration = {
    rounding = 0,
    shadow = {
      enabled = false,
    },
  },
  dwindle = {
    preserve_split = true,
  },
  misc = {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
  },
})

hl.window_rule({
  match = { class = "Alacritty" },
  opacity = "0.95",
})
