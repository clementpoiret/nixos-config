{
  lib,
  stdenvNoCC,
  fetchurl,
  makeWrapper,
  coreutils,
  curl,
  gnutar,
  gzip,
  python3,
  strace,
  versionCheckHook,
}:

let
  release = (lib.importJSON ../herdr-releases.json).core;
in
stdenvNoCC.mkDerivation {
  pname = "herdr-core";
  inherit (release) version;

  src = fetchurl {
    url = "https://releases.herdr.dev/core/${release.version}/herdr-core-linux-x86_64.tar.gz";
    inherit (release) sha256;
  };
  sourceRoot = ".";

  nativeBuildInputs = [ makeWrapper ];
  dontConfigure = true;
  dontBuild = true;
  # Keep the static ELF and its upstream build ID intact, including for remote copies.
  dontStrip = true;
  dontPatchELF = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 herdr-core "$out/bin/herdr-core"
    install -Dm644 LICENSE THIRD-PARTY-NOTICES -t "$out/share/licenses/herdr-core"
    install -Dm644 ${./skills/herdr-core/SKILL.md} "$out/share/skills/herdr-core/herdr-core/SKILL.md"
    wrapProgram "$out/bin/herdr-core" --suffix PATH : "${
      lib.makeBinPath [
        coreutils
        curl
        gnutar
        gzip
      ]
    }"
    ln -s herdr-core "$out/bin/hc"

    runHook postInstall
  '';

  nativeInstallCheckInputs = [
    python3
    strace
    versionCheckHook
  ];
  doInstallCheck = true;
  postInstallCheck = ''
    python3 ${./test-restart.py} "$out/bin/hc"
  '';

  meta = {
    description = "Persistent terminal and coding agent backend for Herdr";
    homepage = "https://github.com/herdrdev/herdr-core";
    license = with lib.licenses; [
      asl20
      mit
    ];
    mainProgram = "hc";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
