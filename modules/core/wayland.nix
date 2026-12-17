{
  inputs,
  lib,
  options,
  pkgs,
  username,
  ...
}:

let
  niriInstance = lib.getExe (
    pkgs.writeShellScriptBin "niri-instance" ''
      /run/current-system/sw/bin/niri --session
    ''
  );
in
{
  imports = [
    inputs.dank-greeter.nixosModules.default
  ];

  services.greetd.enable = true;
  programs.dms-greeter = {
    enable = true;
    compositor.name = "niri";
    configHome = "/home/${username}";
  }
  // (
    if options.programs.dms-greeter ? duxQtRuntime then
      { duxQtRuntime.package = pkgs.dux-qt-runtime-host; }
    else
      { quickshell.package = pkgs.quickshell-host; }
  );

  environment = {
    systemPackages = [
      pkgs.niri-host
      pkgs.xdg-desktop-portal
    ];
    variables = {
      XDG_SESSION_TYPE = "wayland";
      SDL_VIDEODRIVER = "wayland";
      CLUTTER_BACKEND = "wayland";
      # export GDK_BACKEND="wayland,x11,*"

      # For Firefox to run on Wayland
      MOZ_ENABLE_WAYLAND = 1;
      MOZ_WEBRENDER = 1;

      # For Electron apps to run on Wayland
      NIXOS_OZONE_WL = 1;
      ELECTRON_OZONE_PLATFORM_HINT = "auto";

      # QT
      QT_QPA_PLATFORM = "wayland";
      QT_QPA_PLATFORMTHEME = "qt5ct";
      QT_QPA_PLATFORMTHEME_QT6 = "qt6ct";
      QT_AUTO_SCREEN_SCALE_FACTOR = "1";
      QT_SCALE_FACTOR_ROUNDING_POLICY = "RoundPreferFloor";
      QT_WAYLAND_DISABLE_WINDOWDECORATION = "1";

      # Misc
      _JAVA_AWT_WM_NONEREPARENTING = "1";
      PROTON_PASS_KEY_PROVIDER = "keyring";
      PROTON_PASS_LINUX_KEYRING = "dbus";
    };
  };

  programs = {
    uwsm = {
      enable = true;
      package = pkgs.uwsm;
      waylandCompositors = {
        niri = {
          prettyName = "Niri";
          comment = "Niri compositor managed by UWSM";
          binPath = niriInstance;
        };
      };
    };
  };

  xdg.portal = {
    enable = true;
    wlr.enable = false;
    xdgOpenUsePortal = true;
    configPackages = [ pkgs.niri-host ];

    config.niri = {
      default = [
        "gtk"
        "gnome"
      ];
      # GNOME's shortcut provider requires GNOME Shell; niri binds press shortcuts instead.
      "org.freedesktop.impl.portal.GlobalShortcuts" = [ pkgs.niri-shortcuts-portal.portalName ];
      "org.freedesktop.impl.portal.ScreenCast" = [ "gnome" ];
      "org.freedesktop.impl.portal.Screenshot" = [ "gnome" ];
      "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
    };

    extraPortals = [
      pkgs.xdg-desktop-portal-gtk
      pkgs.xdg-desktop-portal-gnome
      pkgs.niri-shortcuts-portal
    ];
  };
}
