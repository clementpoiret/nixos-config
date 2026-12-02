{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  installShellFiles,
  makeWrapper,
  ripgrep,
  versionCheckHook,
  wayland,
  writableTmpDirAsHomeHook,
}:

let
  release = lib.importJSON ./release.json;
in
stdenvNoCC.mkDerivation {
  pname = "opencode";
  inherit (release) version;

  # This is the platform package used by the official V2 installer, unpacked without npm scripts.
  src = fetchurl {
    url = "https://registry.npmjs.org/@opencode/cli-linux-x64/-/cli-linux-x64-${release.version}.tgz";
    inherit (release) hash;
  };

  nativeBuildInputs = [
    autoPatchelfHook
    installShellFiles
    makeWrapper
  ];

  dontConfigure = true;
  dontBuild = true;
  # Bun stores the application payload inside the executable.
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 bin/opencode "$out/bin/opencode"
    # OpenTUI loads native libraries at runtime, including from extracted shared objects.
    wrapProgram "$out/bin/opencode" \
      --set OPENCODE_DISABLE_AUTOUPDATE true \
      --suffix PATH : "${lib.makeBinPath [ ripgrep ]}" \
      --prefix LD_LIBRARY_PATH : "${
        lib.makeLibraryPath [
          stdenv.cc.cc.lib
          wayland
        ]
      }"

    runHook postInstall
  '';

  nativeInstallCheckInputs = [
    versionCheckHook
    writableTmpDirAsHomeHook
  ];
  doInstallCheck = true;
  versionCheckKeepEnvironment = [
    "HOME"
    "OPENCODE_DISABLE_MODELS_FETCH"
  ];
  env.OPENCODE_DISABLE_MODELS_FETCH = "true";
  postInstallCheck = ''
    for shell in bash fish zsh; do
      "$out/bin/opencode" --completions "$shell" > "opencode.$shell"
      test -s "opencode.$shell"
      installShellCompletion --cmd opencode "--$shell" "opencode.$shell"
    done
  '';

  meta = {
    description = "OpenCode V2 terminal coding agent";
    homepage = "https://opencode.ai";
    license = lib.licenses.mit;
    mainProgram = "opencode";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
