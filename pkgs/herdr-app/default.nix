{
  lib,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  makeDesktopItem,
  copyDesktopItems,
  libxcb,
  libxkbcommon,
  libgcc,
  libGL,
  vulkan-loader,
  wayland,
  xdg-utils,
  herdr-core,
  versionCheckHook,
}:

let
  release = (lib.importJSON ../herdr-releases.json).app;
in
stdenvNoCC.mkDerivation {
  pname = "herdr-app";
  inherit (release) version;

  src = fetchurl {
    url = "https://releases.herdr.dev/app/${release.version}/herdr-app-linux-x86_64.tar.gz";
    inherit (release) sha256;
  };

  nativeBuildInputs = [
    autoPatchelfHook
    copyDesktopItems
    makeWrapper
  ];
  buildInputs = [
    libgcc
    libxcb
    libxkbcommon
  ];
  # GPUI opens these at runtime. Use RUNPATH rather than exporting LD_LIBRARY_PATH to terminals.
  runtimeDependencies = map lib.getLib [
    libGL
    vulkan-loader
    wayland
  ];

  dontConfigure = true;
  dontBuild = true;

  desktopItems = [
    (makeDesktopItem {
      name = "herdr-app";
      desktopName = "Herdr";
      comment = "Terminals and coding agents that keep running";
      exec = "herdr-app";
      icon = "herdr-app";
      startupWMClass = "herdr-app";
      categories = [ "Development" ];
    })
  ];

  installPhase = ''
    runHook preInstall

    install -Dm755 herdr-app "$out/bin/herdr-app"
    install -Dm644 LICENSE THIRD-PARTY-NOTICES -t "$out/share/licenses/herdr-app"
    # Herdr enables in-place app updates only if its icon is next to the executable.
    install -Dm644 herdr-app.svg "$out/share/icons/hicolor/scalable/apps/herdr-app.svg"

    # Let the app find the packaged Core and desktop opener even with a minimal launcher PATH.
    wrapProgram "$out/bin/herdr-app" \
      --suffix PATH : "${
        lib.makeBinPath [
          herdr-core
          xdg-utils
        ]
      }"

    runHook postInstall
  '';

  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;

  meta = {
    description = "Desktop app for persistent terminals and coding agents";
    homepage = "https://github.com/herdrdev/herdr-app";
    changelog = "https://releases.herdr.dev/app/${release.version}/changelog.md";
    license = with lib.licenses; [
      asl20
      ofl
      mit
    ];
    mainProgram = "herdr-app";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
