{
  lib,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  desktop-file-utils,
  dpkg,
  wrapGAppsHook4,
  cairo,
  gdk-pixbuf,
  glib,
  glib-networking,
  graphene,
  gst_all_1,
  gtk4,
  libadwaita,
  libgcc,
  libsoup_3,
  openssl,
  pango,
  poppler_gi,
  wayland,
  webkitgtk_6_0,
  gnupg,
  shared-mime-info,
  xdg-utils,
}:

let
  release = lib.importJSON ./release.json;
in
stdenvNoCC.mkDerivation {
  pname = "hylki";
  inherit (release) version;

  src = fetchurl {
    url = "https://github.com/hyprlab/hylki/releases/download/v${release.version}/hylki_${release.version}-1_amd64.deb";
    inherit (release) sha256;
  };

  nativeBuildInputs = [
    autoPatchelfHook
    desktop-file-utils
    dpkg
    wrapGAppsHook4
  ];
  buildInputs = [
    cairo
    gdk-pixbuf
    glib
    glib-networking
    graphene
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gtk4
    libadwaita
    libgcc
    libsoup_3
    openssl
    pango
    poppler_gi
    wayland
    webkitgtk_6_0
  ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb --extract "$src" .
    runHook postUnpack
  '';
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    # Do not install the DEB's APT sources or run its maintainer scripts.
    mkdir -p "$out"
    cp -a usr/. "$out/"
    desktop-file-validate "$out/share/applications/co.hyprlab.Hylki.desktop"

    runHook postInstall
  '';

  preFixup = ''
    gappsWrapperArgs+=(--prefix XDG_DATA_DIRS : ${shared-mime-info}/share)
    gappsWrapperArgs+=(--suffix PATH : ${
      lib.makeBinPath [
        gnupg
        xdg-utils
      ]
    })
  '';

  meta = {
    description = "GNOME-native email client";
    homepage = "https://hylki.hyprlab.co";
    license = lib.licenses.agpl3Plus;
    mainProgram = "hylki";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
