# Checks

- Follow the verification policy in `docs/DECISIONS.md`: checks run real binaries, parsers, or fixtures, or assert
  properties derived across the configuration. Do not restate option values a module sets; record here why a setting
  must stay instead.
- Temporary tests are allowed to reproduce issues and probe behavior. Once they pass, delete them unless they protect
  critical system functionality or security, or cover especially tricky behavior that warrants regression protection.

# Workaround inventory

- Keep `README.md`'s "Manual Upstream Workarounds" section synchronized with local patches, package overrides, test
  exceptions, and compatibility adapters. Record the implementation and removal/verification criteria; distinguish
  dormant workarounds and intentional policy from active upstream fixes.

# Dependency updates

- Nix 2.35 can report unmaterialized source paths from `nix flake metadata`; a one-time prefetch stops helping after
  package edits. CI must use the patched `.#nix-update` (build and repeated dirty-flake evaluations verified), not the
  unpatched Nixpkgs tool. Use prefetch's `storePath`: metadata's path can predate its lockfile writes (fixture verified).
  See the README workaround inventory for removal criteria.
- Binary updaters: `python3 pkgs/update-proton.py` and `python3 pkgs/update-brave.py` (both verified; GnuPG must be on
  PATH). They pin vendor checksums, which Nix verifies. Brave's checksum file and Bridge's feed and DEB are verified
  against public keys pinned from the vendors' signing-key pages; key rotations need review and stay outside CI's update
  allowlist. Mail, Pass and Pass CLI publish no Linux signatures.
- Mail and Pass keep stable/beta pins in `releases.json`. Beta also considers stable releases to avoid downgrades and
  accepts only Mail's `EarlyAccess` or Pass's `Beta`, never Alpha. Bridge and Pass CLI are stable-only. Bridge's feed is
  `bridge/linux/x86/v1/version.json`; `bridge/version_linux.json` is stale.
- Reuse Brave's builder from `nixpkgs-master` through the host's `callPackage`, not `master.brave`, so its runtime and
  graphics libraries use the same package set. `master` is added after the local overlay, so use `final.master` and
  append paths without string-coercing `pkgs.path` (verified by flake evaluation).
- Keep Mail and Pass on nixpkgs' Electron so their AppArmor execution rules apply. Pass's native `.node` modules
  must be unpacked from the ASAR and patched against `libxkbcommon` and `libgcc`; only its install check, which loads
  them through Electron's ASAR resolver, exercises this.
- Bridge's Go executable segfaults after patchelf 0.19.2. Keep the package-local 0.15.2 pin, its runtime version install
  check, and DEB signature verification.
- Zotero's Gecko major must match `GECKO_VERSION_LINUX` in `app/config.sh` of `pkgs.zotero.src`; flake evaluation does
  not catch a mismatch. Its runtime is nixpkgs' private, end-of-life `firefox-esr-140-bin.nix`; keep the insecure-package
  exception in `modules/core/system.nix` version-specific. After changing it, build
  `nix build --no-link --no-update-lock-file .#nixosConfigurations.laptop.pkgs.zotero` (verified), both host toplevels,
  and `apparmor-policy-parser`.
- Rayburst's Tauri state is `dev.aninsomniacy.rayburst` and its native browser host `dev.aninsomniacy.rayburst.browser`.
  Registration atomically replaces JSON manifests through `.tmp*` files in the browser directories; its tray uses D-Bus,
  not runtime PNG files.
  Keep SQLite in its `buildInputs`: Nixpkgs' Rust hook forces `libsqlite3-sys` to use the system library (verified by an
  isolated link/run probe; flake evaluation cannot catch the missing library).
- Lumen's `libgit2-sys` 0.18 requires system libgit2 >=1.9.2 and <1.10 when Nixpkgs disables vendoring. Keep libgit2
  and zlib in its `buildInputs` (verified with an isolated pkg-config/link/run probe against libgit2 1.9.7).
- Measured boot: preserve the PCR 4 alternative budget in `modules/core/bootloader.nix` (bootloader versions × retained
  generations × specialisations). Host builds do not exercise the live TPM policy update; see `docs/MEASURED-BOOT.md`
  for the NH error.
  Keep Lanzaboote's protected-system and booted-bootloader measurement support: the v1.2.0 tag lacks both, while the
  pinned `4b983330` still reports version 1.2.0. Its module defaults to `/run/booted-system`; the protected generation
  counts within the limit (verified with the unchanged temporary-ESP fixture against a cached same-source installer).
- Nixpkgs removed `boot.initrd.systemd.enable`; omit it even as `true`. Keep `boot.initrd.systemd.tpm2.enable` for TPM
  unlocking.
- Build Niri's pinned source through the host overlay (`prev.niri-unstable`), not the input flake's package: Mesa loads
  from `/run/opengl-driver` and can require a newer glibc. Only `niri-mesa-runtime` exercises this; host builds miss it.
  The local `libdisplay-info_0_2` ABI override replaces the version unstable removed.
  Keep the input's upstream package sets for `niri-build-tools`: its cached generic binary only validates configs and
  generates completions, without compositor initialization. Do not use it as the runtime or make its Nixpkgs follow
  the host. Its source/patch/feature alignment and CLI behavior are checked by
  `nix build --no-link --no-update-lock-file .#checks.x86_64-linux.niri-build-tools` (verified).
- Preserve CachyOS's `release` input, independent nixpkgs, and `overlays.pinned` to keep cache compatibility. GitHub
  runners need the kernel cache in `cachix-action.extraPullNames`; NixOS `nix.settings` do not apply there.
  Custom kernels need `kernelModuleSignOverride` to sign stripped modules and emit `.ko.cer` files. See `docs/KERNEL.md`.
- Use `pkgs.opencode` from `nixos-unstable` rather than `github:anomalyco/opencode`: upstream's `bot-nix-hashes` PR
  (`#60957`) can stall without merging, `tag-release.sh` rewrites `package.json` and `bun.lock` at tag time without
  refreshing `nix/hashes.json`, `check-nix.yml` runs only `nix eval`, and `inputs.nixpkgs.follows` breaks FOD hashes
  across Bun updates. Switch back only if upstream gates release tags on a real Nix build with matching Bun.
- `pkgs/herdr-app` and `pkgs/herdr-core` are adapted from nixpkgs PR #581031 until herdr-app ships a flake. CI bumps
  each to its latest `v*` tag with `nix-update --flake --version <x.y.z> --custom-dep zigDeps <package>` (verified).
  Both Zig dependency fetchers replace Fontconfig's GitLab URL with Ghostty's mirror in `postUnpack`, before
  `zig build --fetch=all`; package `postPatch` is too late for this separate fixed-output derivation.
  The app's `distribution/core-version` is a minimum, so the core tracks its own tags. Discover both packages' Rust
  sources when redirecting `/var/tmp` to `$TMPDIR`: enumerating files misses newly added tests and breaks sandboxed
  builds. Remote-shell fixtures need local store tools, but generated remote commands must stay free of local paths.
  Core's mocked macOS signing fixtures also run on Linux and need jq on the check PATH.
  Generated Bash shebangs inside Rust test strings need store paths before compilation: `patchShebangs` cannot see
  them, and Nix's sandbox supplies `/bin/sh` but not `/bin/bash`.
  Core's noexec installer fixture (from 0.1.21) needs util-linux on the check PATH and a packaged shell instead of
  `/usr/bin/sh` inside its generated commands; its login-environment fixtures also need packaged Bash for `SHELL` and
  the matching log assertions. Keep these substitutions version-guarded while 0.1.20 remains pinned;
  both source versions, a real noexec mount, and the full 0.1.21 package suite/install checks were verified.
  Core's Linux SSH login capture also invokes `/usr/bin/env` at runtime from 0.1.21; substitute coreutils' `env`, not
  only the fixture shell, or successful login profiles silently fall back without their exports (sandboxed capture
  of the actual source script verified).
  Remote-install tests use a local release archive and upstream's manifest generator; forward `HERDR_RELEASES_URL`
  through the common fixture's cleared environment. Fake SSH peers share the sandbox's store, unlike real remotes.
  Core's watchdog aborts the test process, discarding libtest's captured output; keep uncaptured test diagnostics so
  watchdog and panic messages survive an abort. This is diagnostic policy, not a workaround for hung tests.
  Keep Core's startup lock inside the server future: Tokio otherwise closes clients before releasing the lock, so a
  replacement exits without starting. The install check delays `close` with strace to expose this race deterministically.
  App render checks need debug assertions for GPUI bounds and explicit fontconfig fonts for text screenshots; the Cargo
  install hook preserves the release binaries built before checks.
  App's `/bin/test` substitution applies only to 0.1.13–0.1.14: 0.1.15 uses the shell builtin, so applying the old
  replacement makes `postPatch` fail. Keep its upper version bound until the older pin is retired.
- Ghostty's flake install check validates launcher paths without executing Ghostty; keep it enabled for host-optimized
  builds on generic CI runners. Its documentation and resource generators use the build CPU, independently of `-Dcpu`
  (verified in the upstream build sources).

# CI caching

- Add explicitly cached applications to `mkHostEntries` in `flake.nix`, not only to the workflow's build targets: the
  per-host Cachix pins retain those roots.
- Shared checks must wait for host cache publication and authenticate even with `skipPush`: the cache is private.
  Include host AppArmor profile directories in the roots; generating their closure rules builds the applications.
  `cachePaths` exposes individual members so failed builds can publish completed selections without realizing the root.
- Cachix pushes recursive closures: keep kernel outputs and aggregate modules trees out of host roots and cache
  `boot.extraModulePackages` individually. Push roots explicitly rather than watching build dependencies; CI rejects
  roots containing kernel outputs.

# Application theming

- DMS plugin QML dependencies belong in its package's `extraQtPackages`, not only `home.packages`, so the launcher
  exports their import paths.
- DMS's GTK apply script refuses Home Manager-managed `gtk.css` symlinks. Keep
  `stylix.targets.gtk.colors.enable = false` and `gtk.gtk4.theme = null`, since any GTK4 theme makes Home Manager
  generate `gtk.css`; DMS owns the stylesheets while Stylix keeps fonts and cursors.
- Keep `stylix.targets.qt.enable = false` and qtct/Kvantum files free of Home Manager symlinks: DMS replaces qtct files,
  which would block later activations. The activation hook and packaged DMS Qt action select Fusion and each qtct's
  native `colors/matugen.conf`, because standard qtct cannot load KDE-only palettes such as `DankMatugen.colors`. Legacy
  qtct files can be read-only, so the updater makes them writable before merging. Keep qt5ct/qt6ct platform themes and
  `QT_STYLE_OVERRIDE` unset.
- `dms-application-theming` runs upstream's scripts against writable copies of the packaged themes and probes both Qt
  palettes. Keep the Qt5 and Qt6 probes in separate derivations: Nix's Qt hooks reject mixed major versions.

# Niri desktop

- DMS greeter's runtime API depends on its source revision: the older pin uses `quickshell.package`, while newer
  revisions embed `duxQtBase.package` and reject the old option. Keep host CPU flags on both runtimes, building the
  pinned `dux-qt-base` through the host package set. Standalone Quickshell cannot replace the embedded library.
  Keep greeter checks and completions enabled on generic builders: upstream's `qtbase.MaybeRunAndExit` loads the
  native library only for the `qs` subcommand, not the Go completion commands (verified in the upstream source).
- GNOME Control Center provides the D-Bus GlobalShortcutsProvider, which Ghostty's global keybindings can activate even
  outside GNOME, and GNOME's backend needs GNOME Shell. Keep GlobalShortcuts on the local `niri-shortcuts` portal
  without disabling Online Accounts or the keyring; GNOME still provides screen sharing.
- Applications bind global shortcuts through xdg-desktop-portal, and Niri binds press them with
  `pkgs.niri-shortcuts-portal.activateCommand`. IDs are chosen by the application: Ghostty uses the trigger
  (`global:alt+t` binds `ALT+t`, verified with Ghostty 1.3.1). The backend logs every bound ID to its journal. Its user
  unit lives in `lib/systemd/user`: NixOS ignores packages' `share/systemd/user`, which breaks D-Bus activation through
  `SystemdService=`.
- Portal sessions die with the xdg-desktop-portal frontend, which Niri's startup commands restart after Ghostty is up,
  so the Ghostty module reloads Ghostty after each frontend start. In `niri-shortcuts-portal`, `XDG_DESKTOP_PORTAL_DIR`
  also replaces the `portals.conf` search path, and registering a host app ID needs its desktop file with a resolvable
  `TryExec`.
- Live portal probes on a private session bus must not activate `xdg-document-portal`: it takes over
  `$XDG_RUNTIME_DIR/doc` and the session's instance exits (restart `xdg-document-portal.service`).

# AppArmor

- Confined systemd services must allow `config.systemd.package`, not `pkgs.systemd`: NixOS customizes the package used
  in unit PATHs. `apparmor-mode-matrix` checks both host registries.
- GnuPG's sockets live in `/run/user/$UID/gnupg`; `~/.gnupg` holds them only when no runtime directory exists, so socket
  rules must cover both. Only gpg-agent is socket-activated; the first gpg client autostarts keyboxd (`use-keyboxd` in
  `common.conf`) and dirmngr, so they run under that client's profile (verified with `gpgconf --list-dirs` and process
  labels).
- `apparmor.service` blocks `sysinit.target`. Keep the module's `ExecStart`/`ExecReload` override: nixpkgs runs one
  parser per policy in sequence, and the parser compiles in parallel only across files passed together. `--complain`
  bypasses the policy cache, so `enableCache` alone would not help (verified in apparmor 5.0.2's `parser_main.c`).
- Policy compile time is dominated by closure rules. Keep one alternation per store path, and avoid wildcards inside
  store path names (`/nix/store/*-gvfs-*`): they multiply with every literal closure path (two made Logseq ~5× slower,
  measured with `apparmor_parser -Q -K --skip-cache`).
- Container-engine policies must read the enabled `environment.etc` sources targeting `containers/`: `/etc` rules do not
  cover their store-backed symlink targets. Podman 6 uses drop-ins and omits empty registry settings;
  `apparmor-policy-parser` checks every such source.

# USB serial devices

- Sonoff's CP210x USB IDs are shared with generic adapters, so also match its manufacturer and product. Its `uaccess`
  tag must precede `73-seat-late.rules`; `services.udev.extraRules` lands in `99-local.rules`, too late to queue session
  ACLs.

# Syncthing

- Keep the laptop-only `RestrictSUIDSGID` exception: Syncthing preserves existing directory setgid bits during chmod,
  which systemd otherwise rejects with EPERM. Leave `NoNewPrivileges`, AppArmor, and writable-path restrictions enabled.

# SSH agents

- Keep the Proton Pass CA signing socket separate from the forwarded OpenSSH agent: Proton Pass CLI 2.4.2 cannot sign
  FIDO identities or enforce OpenSSH destination constraints, which the YubiKey forwarding restrictions rely on.
- Niri's Home Manager GNOME Keyring service must stay secrets-only. The NixOS GNOME Keyring module supplies D-Bus,
  portal, PAM, and IPC-locking integration but does not replace the Home Manager session service.

# VPS management

- Keep `hosts/laptop/internal-vps.nix` laptop-only and `wg-rhizome` manual-only, separate from Opercord's `wg0` and
  personal Tailscale. The VPS peer registry lives in `nixos-server-config/nixos/wireguard-peers.nix`; private keys stay
  out of Nix.

# Jujutsu synchronization

- Promotion accepts a linear stack rooted at the exact protected baseline, with every revision conflict-free and
  carrying a Conventional Commit subject. An empty writable tip is excluded; `fetch` rebases the whole pending stack,
  preserving change IDs.
- Treat promoted revisions as immutable even if the writable clone still permits edits. Put follow-up fixes in a new
  child of the exact protected baseline; amending the promoted revision breaks the next promotion's ancestry check.
- Fetching a rewritten imported `agent-base` can rebase the writable working change. Keep working-copy updates enabled
  for these fetches and use the current `@` for the following rebase: the pre-fetch commit ID can be obsolete.
- Flake evaluation sees new files only after a `jj` command snapshots them as intent-to-add in the colocated Git index;
  run `jj status` after creating files (verified with jj 0.46).
