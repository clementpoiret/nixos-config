{ pkgs, inputs, ... }:
{
  imports = [ inputs.stylix.homeModules.stylix ];

  stylix = {
    enable = true;
    overlays.enable = false;

    base16Scheme = "${pkgs.base16-schemes}/share/themes/rose-pine.yaml";

    cursor = {
      name = "BreezeX-RosePine-Linux";
      package = pkgs.rose-pine-cursor;
      size = 22;
    };

    icons = {
      enable = true;
      dark = "rose-pine";
      package = pkgs.rose-pine-icon-theme;
    };

    fonts = {
      sizes = {
        desktop = 9;
        applications = 9;
        popups = 9;
      };

      serif = {
        package = pkgs.nerd-fonts.noto;
        name = "NotoSerif Nerd Font";
      };

      sansSerif = {
        package = pkgs.nerd-fonts.noto;
        name = "NotoSans Nerd Font";
      };

      monospace = {
        name = "TX02 Nerd Font Ret";
      };

      emoji = {
        package = pkgs.noto-fonts-color-emoji;
        name = "Noto Color Emoji";
      };
    };

    opacity.desktop = 0.0;

    targets.dank-material-shell.enable = false;
    # DMS needs writable GTK stylesheets, not Home Manager's store symlinks.
    targets.gtk.colors.enable = false;
    targets.neovim.enable = false;
    targets.qt.enable = false;
    # Its module still defines the renamed `river` option, which warns even when River is disabled.
    targets.river.enable = false;
  };
}
