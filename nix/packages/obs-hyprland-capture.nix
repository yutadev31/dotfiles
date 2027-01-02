{ pkgs, ... }:

with pkgs;

stdenv.mkDerivation {
  pname = "obs-hyprland-capture";
  version = "0.1.0";

  src = fetchFromGitHub {
    owner = "illuminat3";
    repo = "obs-hyprland-capture";
    rev = "7ba660dcd705781978d9de23bdbeb14f6090f3db";
    hash = "sha256-DmnvPj4vXPsU9BEljPeMN2V1vXfWll/MrAecwwwqhA4=";
  };

  strictDeps = true;

  postPatch = ''
    substituteInPlace meson.build \
      --replace-fail "dependency('wayland-scanner', native: true).get_variable(pkgconfig: 'wayland_scanner')" "'wayland-scanner'"
  '';

  nativeBuildInputs = [
    meson
    ninja
    pkg-config
    wayland-scanner
  ];

  buildInputs = [
    obs-studio
    wayland
    wayland-protocols
    libgbm
    libdrm
  ];

  meta = {
    description = "OBS Studio plugin for screen and window capture on Hyprland";
    homepage = "https://github.com/illuminat3/obs-hyprland-capture";
    license = lib.licenses.gpl2Plus;
    platforms = lib.platforms.linux;
  };
}
