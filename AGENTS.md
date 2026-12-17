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
- Keep Mail and Pass on nixpkgs' Electron so their AppArmor execution rules apply. Their ASAR `package.json` declares
  the main entry: Mail 1.16.1 and Pass 1.44.0 point to a directory with `index.js`, while Mail 1.17.0 and Pass 1.45.0
  point directly to `index.cjs`. Pass's native `.node` modules must be unpacked from the ASAR and patched against
  `libxkbcommon` and `libgcc`; only its install check, which loads them through Electron's ASAR resolver, exercises this.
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
- `python3 pkgs/update-opencode.py` follows the V2 CLI's `latest` feed at `opencode.ai`, not GitHub's V1 releases.
  Pin the official `@opencode/cli-linux-x64` tarball with npm's SHA-512. Do not strip the embedded Bun payload;
  keep OpenTUI's native library paths, version/completion install checks, and `OPENCODE_DISABLE_AUTOUPDATE`.
  The selected binary requires AVX2, which both hosts support; use the upstream baseline variant if that changes.
  Wire both T3 Code entry points to `opencode-bin` or they can pull the Nixpkgs source build back into the system.
- Hy4ri's `antigravity-cli` wraps `agy` and overwrites `SSH_CONNECTION` to bypass desktop keyring integration.
  Keep Home Manager and both T3 Code packages on the same CLI. An isolated `agy acp` initialize request checks
  that the upstream wrapper works for ACP without requiring login.
- Codex puts its flake's Bubblewrap on PATH. Keep its Nixpkgs aligned with the AppArmor helper registration;
  trace `codex sandbox -- /path/to/true` with `strace -f -e execve` to verify the exact `bwrap` path.
- Logseq's AppRun adds `--no-sandbox` when `unshare -Ur true` fails. Electron rejects that flag in Node mode;
  verify the packaged `logseq --help` with an empty PATH to catch this independently of host namespace support.
- Hylki's flake packages the official release DEBs and owns the release pin. Its upstream `runtime` check
  exercises the wrapped binary, calendar time zones, and HTML mail rendering.
- `python3 pkgs/update-herdr.py` pins App and Core from their Linux release manifests. App's `core_min` is only a
  lower bound; Core follows its own feed. Retain the exact static Core ELF for remote copies and its upstream build ID.
  Keep the delayed-close restart install check: Core 0.1.23's client waits for the old Core's lock without a source patch.
  App detects an in-place updatable install by looking for `herdr-app.svg` next to its executable; keep the icon under
  `share/icons` and use RUNPATH for dlopened graphics libraries, not `LD_LIBRARY_PATH` inherited by terminals.
  App and Core are not Cachix roots. The legacy `herdr` flake and its separate config are no longer used.
- Ghostty's flake install check validates launcher paths without executing Ghostty; keep it enabled for host-optimized
  builds on generic CI runners. Its documentation and resource generators use the build CPU, independently of `-Dcpu`
  (verified in the upstream build sources).

# CI caching

- Add explicitly cached applications to `mkHostEntries` in `flake.nix`, not only to the workflow's build targets: the
  per-host Cachix pins retain those roots. Cache the configured DMS greeter `duxQtRuntime.package` there when that option
  exists: the later toplevel build does not upload it, and standalone Quickshell does not depend on it.
- Shared checks must wait for host cache publication and authenticate even with `skipPush`: the cache is private.
  Include host AppArmor profile directories in the roots; generating their closure rules builds the applications.
  `cachePaths` exposes individual members so failed builds can publish completed selections without realizing the root.
  Filter those paths by Nix store validity, not disk presence: cancelled builds can leave unregistered outputs.
- Cachix pushes recursive closures: keep kernel outputs and aggregate modules trees out of host roots and cache
  `boot.extraModulePackages` individually. Push roots explicitly rather than watching build dependencies; CI rejects
  roots containing kernel outputs.
- AppArmor's shared `/nix/store/** r` already covers profiles' MIME and spelling data. Do not add explicit
  references to the system or Home Manager profiles for those reads: the cached policy would retain every package.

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
  revisions embed `duxQtRuntime.package` and reject the old option. Keep host CPU flags on both runtimes, building the
  pinned `dux-qt-runtime` through the host package set. Standalone Quickshell cannot replace the embedded library.
  Keep greeter checks and completions enabled on generic builders: upstream's `qtruntime.MaybeRunAndExit` loads the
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
