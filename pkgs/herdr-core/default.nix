# Adapted from nixpkgs PR #581031; replace with upstream's package once herdr ships a flake.
{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  zig_0_16,
  installAgentSkills,
  bash,
  coreutils,
  curl,
  gawk,
  git,
  jq,
  gnused,
  gnutar,
  gzip,
  libarchive,
  python3,
  strace,
  util-linux,
  versionCheckHook,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "herdr-core";
  version = "0.1.21";

  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = "herdrdev";
    repo = "herdr-core";
    tag = "v${finalAttrs.version}";
    fetchSubmodules = true;
    hash = "sha256-sKO8RNlz8lEc0ZUED/VKqIxPmzGxEfMMJjj9V0H0CM4=";
  };

  cargoHash = "sha256-KYWc0WORF6BNDhRcihn+tn0UqD1dF2pmR4irdsUcz7E=";

  zigDeps =
    (zig_0_16.fetchDeps {
      inherit (finalAttrs) pname version;
      src = "${finalAttrs.src}/vendor/ghostty";
      fetchAll = true;
      hash = "sha256-G9xbZ/pyQTDIfzG0h++i70a45zpwyYpZMBZfAnoOQw0=";
    }).overrideAttrs
      {
        # The GitLab download redirects to unreachable object storage; use Ghostty's mirror.
        postUnpack = ''
          substituteInPlace "$sourceRoot/pkg/fontconfig/build.zig.zon" \
            --replace-fail \
            'https://gitlab.freedesktop.org/api/v4/projects/890/packages/generic/fontconfig/2.18.3/fontconfig-2.18.3.tar.xz' \
            'https://deps.files.ghostty.org/N-V-__8AAOgqbADacob-q2_DMQlmgaG4xKHRuW-6PJ4oJzMZ.tar.xz'
        '';
      };

  nativeBuildInputs = [ installAgentSkills ];

  patches = [ ./restart-lock-lifetime.patch ];

  env = {
    ZIG = lib.getExe zig_0_16;
    # hc tells builds apart by their GNU build id, so a byte-identical copy of
    # the binary counts as the same build.
    NIX_SET_BUILD_ID = "1";
    # The build id hashes debug sections holding per-build Zig cache paths;
    # dropping them at link time keeps it reproducible.
    NIX_LDFLAGS = "--strip-debug";
  };

  postPatch =
    let
      # What the tests expect on the other machine.
      remoteBin = lib.makeBinPath [
        bash
        coreutils
        gawk
        python3
      ];
      # What install.sh calls.
      installerBin = lib.makeBinPath [
        bash
        coreutils
        curl
        gnused
        gnutar
        gzip
      ];
    in
    ''
      # Bundled Zig runtimes cause overlapping unwind frames when linked with Rust.
      substituteInPlace vendor/ghostty/src/build/GhosttyLibVt.zig \
        --replace-fail 'lib.bundle_compiler_rt = true;' 'lib.bundle_compiler_rt = false;' \
        --replace-fail 'lib.bundle_ubsan_rt = true;' 'lib.bundle_ubsan_rt = false;'

      # hc downloads, checks and unpacks release builds for machines it adds.
      # bsdtar unpacks gzip itself; ssh and the systemd tools stay on PATH
      # because they have to match the host.
      substituteInPlace crates/herdr-core/src/releases.rs \
        --replace-fail 'Command::new("curl")' 'Command::new("${lib.getExe curl}")' \
        --replace-fail 'run("sha256sum"' 'run("${lib.getExe' coreutils "sha256sum"}"' \
        --replace-fail '_ => "tar".into()' '_ => "${lib.getExe' libarchive "bsdtar"}".into()'

      # hc copies its own binary to machines with the same OS and CPU, but this
      # one depends on /nix/store paths those machines may lack. Use the
      # statically linked release build for every machine instead.
      substituteInPlace crates/herdr-core/src/machines.rs \
        --replace-fail 'if there == here' 'if false'

      # The tests use /var/tmp, which the sandbox lacks.
      while IFS= read -r -d "" f; do
        substituteInPlace "$f" --replace-fail /var/tmp "$TMPDIR"
      done < <(grep -rlZ --include='*.rs' /var/tmp crates/herdr-core)

      # The tests' fake ssh and installer runs use PATH=/usr/bin:/bin, which the sandbox lacks.
      substituteInPlace crates/herdr-core/tests/common/mod.rs \
        --replace-fail ':/usr/bin:/bin ' ':${remoteBin} ' \
        --replace-fail 'PATH=/usr/bin:/bin ' 'PATH=${remoteBin} ' \
        --replace-fail '.env("HOME", &self.root)' \
          '.env("HERDR_RELEASES_URL", std::env::var("HERDR_RELEASES_URL").unwrap()).env("HOME", &self.root)'
      substituteInPlace crates/herdr-core/tests/distribution.rs \
        --replace-fail '.env("PATH", "/usr/bin:/bin")' '.env("PATH", "${installerBin}")' \
        --replace-fail '"{}:/usr/bin:/bin"' '"{}:${installerBin}"'

      # patchShebangs cannot see the generated scripts inside Rust strings.
      while IFS= read -r -d "" f; do
        substituteInPlace "$f" --replace-fail '#!/bin/bash' '#!${lib.getExe bash}'
      done < <(grep -rlZ --include='*.rs' '#!/bin/bash' crates/herdr-core/tests)

      # tests/distribution.rs runs this python3 script.
      patchShebangs scripts/manifest
    ''
    + lib.optionalString (lib.versionAtLeast finalAttrs.version "0.1.21") ''
      # The noexec fixture invokes its installer shell inside a generated command.
      substituteInPlace crates/herdr-core/tests/distribution.rs \
        --replace-fail '/usr/bin/sh' '${lib.getExe' bash "sh"}'
      # Login capture needs a real shell in tests.
      substituteInPlace crates/herdr-core/tests/login_environment.rs \
        --replace-fail '/bin/bash' '${lib.getExe bash}'
    ''
    +
      lib.optionalString
        (lib.versionAtLeast finalAttrs.version "0.1.21" && lib.versionOlder finalAttrs.version "0.1.23")
        ''
          # Before the built-in dumper, login capture ran /usr/bin/env.
          substituteInPlace crates/herdr-core/src/platform/linux_login.rs \
            --replace-fail '/usr/bin/env' '${lib.getExe' coreutils "env"}'
        ''
    + lib.optionalString (lib.versionAtLeast finalAttrs.version "0.1.23") ''
      # Match Session::program: fake SSH clears the environment, and the build account has no usable login shell.
      substituteInPlace crates/herdr-core/tests/common/mod.rs \
        --replace-fail ' HC_SESSION=test HC_SETTLE_MS=0 ' ' SHELL=/bin/sh HC_SESSION=test HC_SETTLE_MS=0 '

      # Implicit login capture discards the caller's PATH before running the profile.
      substituteInPlace crates/herdr-core/tests/login_environment.rs \
        --replace-fail 'wc -l' '${lib.getExe' coreutils "wc"} -l' \
        --replace-fail 'head -c' '${lib.getExe' coreutils "head"} -c' \
        --replace-fail 'touch \"' '${lib.getExe' coreutils "touch"} \"' \
        --replace-fail 'sleep ' '${lib.getExe' coreutils "sleep"} '

      # Resume reopens the fixture's interactive Bash to load its startup files.
      substituteInPlace crates/herdr-core/tests/resume.rs \
        --replace-fail 'Path::new("/bin/bash")' 'Path::new("${lib.getExe bash}")'
    '';

  preBuild = ''
    export ZIG_GLOBAL_CACHE_DIR=$(mktemp -d)
    cp -rL ${finalAttrs.zigDeps} "$ZIG_GLOBAL_CACHE_DIR/p"
    chmod -R u+w "$ZIG_GLOBAL_CACHE_DIR/p"
  '';

  nativeCheckInputs = [
    # Installer and mocked signing fixtures also use the inherited check PATH.
    curl
    git
    jq
    python3
    # The noexec installer fixture creates its own user and mount namespaces.
    util-linux
  ];

  # The watchdog aborts without flushing libtest's captured diagnostics.
  checkFlags = [ "--nocapture" ];

  preCheck = ''
    # Fake SSH peers share this sandbox's store, so the local build is a runnable release fixture.
    releaseDir="$TMPDIR/test-releases/core/${finalAttrs.version}"
    mkdir -p "$releaseDir"
    tar -czf "$releaseDir/herdr-core-linux-${stdenv.hostPlatform.parsed.cpu.name}.tar.gz" \
      -C "target/${stdenv.hostPlatform.rust.cargoShortTarget}/$cargoBuildType" herdr-core
    export HERDR_RELEASES_URL="file://$TMPDIR/test-releases"
    RELEASES_URL="$HERDR_RELEASES_URL" scripts/manifest "$releaseDir" > "$releaseDir/manifest.json"

    # Upstream CI's settings for slow runners.
    export HC_TEST_WATCHDOG_S=120
    export HC_TEST_SLOW_RUNNER=1
  '';

  # The hook would also install src/SKILL.md (compiled into `hc --skill`) and
  # Ghostty's skill; only the stub under skills/ is meant to be installed.
  dontInstallAgentSkills = true;

  postInstall = ''
    ln -s herdr-core $out/bin/hc
    installSkill skills/herdr-core
    install -Dm644 LICENSE crates/herdr-core/THIRD-PARTY-NOTICES -t $out/share/licenses/herdr-core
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
      mit # libghostty-vt
    ];
    mainProgram = "hc";
    platforms = lib.platforms.linux;
  };
})
