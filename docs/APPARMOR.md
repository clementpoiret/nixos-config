# AppArmor policy operations

The local policy generator lives in `modules/core/apparmor.nix`. Applications register their requirements beside their
Home Manager package configuration; services register beside their NixOS service configuration. The generator turns
those descriptors into `local-*` profiles with consistent filesystem, execution, IPC, device, and credential boundaries.

The default is a staged rollout. Changes are declarative: edit the owning Nix module, run the checks, and activate a
test generation. Do not use `aa-enforce`, `aa-complain`, or `aa-disable` as permanent configuration; the next NixOS
activation restores the state declared here.

## Modes

Set the default workload state with `security.localAppArmor.mode`:

| Mode | Workload profiles |
| --- | --- |
| `staged` | Applications and Syncthing complain; the secret-DNS writer enforces. |
| `disable` | Workload profiles are unloaded and their systemd attachments are omitted. |
| `complain` | Workloads record ordinary violations without blocking them. |
| `enforce` | Workloads enforce their allow-lists and credential boundaries. |

AppArmor itself, upstream policies, and the infrastructure profiles below remain enabled in `disable` mode. Sensitive and
protected-tree denies are added in enforce mode. They are deliberately absent in complain mode: the deployed AppArmor
kernel did not emit useful observations for explicit audited denies there, so the VM test exercises both the permitted
complain behavior and the real enforced boundary before a profile is promoted.

The shared `bwrap` compatibility broker, Claude's dedicated Bubblewrap compatibility broker, and the agent container
brokers, payload, and direct-engine rejection profile are infrastructure rather than workload profiles. They remain
enforced whenever an enabled application declares the corresponding `bubblewrap` or `containers` capability, including
when local workload mode is `disable`, and are therefore intentionally unavailable through `profileOverrides`.

Override one workload without changing the global mode:

```nix
security.localAppArmor = {
  mode = "staged";
  profileOverrides = {
    local-syncthing = "enforce";
    local-brave = "complain";
    local-rayburst = "disable";
  };
};
```

Overrides accept `disable`, `complain`, or `enforce`. Unknown profile names fail evaluation rather than silently leaving
the intended workload unconfined.

## Policy model

All applications receive only the common baseline:

- AppArmor base and strict name-service abstractions;
- owner access to temporary files;
- read-only access to the immutable Nix store and declared session assets;
- library-mapping access to the desktop session closure and declared package closures;
- inherited execution for the application's direct package output, Bash, glibc/coreutils wrapper helpers, desktop
  discovery helpers where applicable, and explicitly declared helper outputs;
- ordinary user-write and download locations plus declared application state.

The broad `/nix/store/** r` rule is intentionally read-only for ordinary profiles. Transitive closure members do not
receive execution permission. This prevents an application's large runtime closure from becoming an implicit command
allow-list while still letting programs discover immutable configuration and data added by future packages.
`developer-exec` is the explicit exception: it grants inherited execution and executable mappings throughout the Nix
store, home, and temporary build trees so `uv`, Python virtual environments and native extensions, Go binaries, Rust
build scripts/proc macros, and ephemeral `nix shell` tools work without a manually maintained package list. Launching a
separately managed application uses a higher-priority transition into that application's own profile when it is loaded.
Developer profiles also share read access to installed agent skills, the global Git ignore file and Keras settings;
read/write access to bounded Nix, uv, Go, Cargo, and runtime caches; read/shared-lock access to generated man indexes;
and bounded access to their own file-descriptor and thread-name metadata.
Codex CLI and Claude Code additionally share a named development-cache allow-list for observed package-manager, build,
model, and project caches. The Hugging Face grant covers `~/.cache/huggingface/xet` only; its token files and browser
caches are outside this allow-list.

Applications opt into typed capabilities only when needed:

```text
desktop, portal, session-bus, network, audio, camera, gpu,
shared-memory, terminal, runtime-introspection, user-files,
credential-broker, userns, bubblewrap, developer-exec, host-diagnostics,
device-discovery, containers
```

Namespace capabilities such as `sys_admin`, `sys_ptrace`, and `setpcap` are generated in the application's main profile
from the `userns` capability. Exact `profileReentryExecutables` use `Px` to re-enter that same profile with a scrubbed
environment; they do not create a child profile that could be mistaken for a privilege boundary. Raw `extraRules` and
`userNamespaceRules` require a rationale. `systemBusPeers` grants only send/receive traffic to listed well-known peers
through the strict system-bus abstraction.

Logseq launches its extracted AppImage payload directly against an immutable Nix-built FHS library tree. It does not
receive Bubblewrap execution, mount, pivot-root, runtime `ldconfig`, or `/newroot` permissions. Codex CLI transitions its
exact Nix-provided Bubblewrap executable into the always-enforced upstream `bwrap-userns-restrict` profile. Namespace and
mount setup privileges stay in that broker; its `unpriv_bwrap` stacked child strips capabilities from sandboxed commands.

Claude uses a separately named, always-enforced derivative of that broker. Its unattached payload profile permits only
`CAP_SYS_ADMIN` from the capability class so Claude's `apply-seccomp` helper can write `deny` to
`/proc/self/setgroups` after creating a nested user namespace. The generator emits this broker transition only for
Claude's exact Bubblewrap executable; it does not grant the capability to Claude's workload profile, Codex, or the
shared `unpriv_bwrap` payload. Claude's managed settings require its command sandbox and fail closed if the backend is
unavailable. As with Codex, a sandbox-blocked command may rerun without Bubblewrap only after permission approval, and
it remains confined by Claude's outer AppArmor profile. `lib/agent-commands.nix` lists the command prefixes that both
Claude and Codex run without approval: Claude's managed settings exclude them from Bubblewrap and allow them, and
Home Manager writes them as Codex allow rules, whose matches bypass Codex's sandbox. The list includes the guarded
`podman` and `buildah` launchers, which must enter the enforced container-engine broker from Claude's outer profile,
and the `gh` and `glab` forge CLIs in full, including PR, merge, and API subcommands. It leaves out VCS pushes,
deployments, and system switches.

### Guarded agent containers

Codex CLI and Claude Code receive `podman` and `buildah` launchers from `pkgs/agent-container-tools`. Their package is
placed before the underlying container tools in each agent's `PATH`. The launchers work only after the exact agent
profile transitions into its always-enforced container-engine broker; invoking them unconfined or from another profile
fails closed. Known engine helpers re-enter that broker, while an unmatched executable launched from a container root
transitions into the shared, always-enforced `local-agent-container-payload` profile.

The guard treats the current directory as the workspace boundary. It accepts a non-hidden directory below the user's
home or a child of `/tmp` or `/var/tmp`; build contexts, files, bind mounts, imports, copies, and similar host paths must
remain below that directory. It rejects host namespace joins, privileged mode, devices, capability changes, security
options, alternate runtimes/hooks/storage roots/auth files, host environment inheritance, remote control sockets, and
management commands such as `podman unshare`, `podman mount`, Compose execution/Kube, and `buildah mount`. The bounded
nested exceptions are `podman network create/rm`, `podman image rm`, and `podman compose version/config`; Compose uses a
fixed packaged Docker Compose v2 provider, restricts files to the workspace, and accepts only the configuration flags
and environment variables needed by the control-plane packaging check. Other host environment variables are reduced to
locale/terminal settings plus generated container configuration, and inherited non-standard file descriptors are closed
before the engine starts. For `podman run`, `create`, and `exec`, host-option validation stops at `--` or the image/container
positional; later flags belong to the command inside the container.

Each agent has independent rootless state and runtime trees:

```text
Codex:  ~/.local/share/containers/agents/codex
        /run/user/$UID/agent-containers/codex
Claude: ~/.local/share/containers/agents/claude
        /run/user/$UID/agent-containers/claude
```

Registry authentication is stored in a private `0600` `auth.json` inside the corresponding state tree. The tools use
rootless Podman/Buildah, `crun`, fuse-overlayfs, file-backed events and locks, a storage-local image-copy default, and a
dedicated AppArmor disconnected-path prefix for container namespace objects. The engine brokers may inspect the payload
profile's namespace metadata, mapped container process status, and their own mount tables; signal payload processes for
container lifecycle operations; read bounded host uptime/release metadata; adjust their own helper processes' OOM
scores; and initialize the named bridge and veth sysctls used by rootless networking.
Podman 5.8's fully cached Buildah retag path does not propagate that image-copy default, so the brokers may enumerate
`/var/tmp` while retaining owner-only access to its contents. Direct `build`, `run`, `create`, `exec`, and image-transfer
commands remain available within the guard's argument and workspace rules. Podman's umbrella management commands remain
rejected apart from the explicitly parsed cleanup, network, and configuration-only exceptions above because their
nested option surfaces otherwise bypass the guard's per-command host-path validation; default rootless networking and
named-volume use from `run`/`create` remain available.

Agent workload profiles stack the always-enforced `local-agent-container-denied` profile onto direct packaged Podman
and Buildah entry points, including their internal wrappers, at a priority above broad developer execution. That profile
permits no file access; stacking also supports callers with `no_new_privs`. The separate target is necessary because
the deployed kernel permits even explicit denies in a complain-mode workload. Use the guarded `podman` and `buildah`
commands from the agent's PATH; a direct underlying Nix-store engine launch fails instead of silently using the ordinary
container store. The enforced engine
broker retains access to those binaries after the guard validates the invocation.

This is not a system-wide interception mechanism or a complete malicious-agent boundary. The current Codex and Claude
parent profiles remain staged/complain and support broad developer execution; copied or independently built engines can
still evade package-path rules. Closing that residual path requires promoting the parent profiles and replacing broad
execution grants with a reviewed manifest.

The `desktop` capability carries the shared compatibility surface used by GTK, Qt, Chromium/Electron, and Gecko:
read-only root-directory discovery, bounded process/CPU/device/cgroup metadata, per-user Wayland proxy creation, common
desktop discovery helpers, and the configured GVFS, Qt theme, Kvantum, and X11 plugin closures. `network` includes
netlink datagram discovery and read-only socket backlog and ephemeral-port limits in addition to ordinary name service
and TLS data. `device-discovery` provides browsers read-only enumeration of device-class directories, selected HID/input/
USB udev records and descriptors, disk UUIDs, USB metadata, and the virtual console; `gpu` includes `/dev`, PCI, and DRM
directory discovery without granting new device nodes. Optional Chromium memory-reclamation,
immutable `/etc/opt` writes, terminal access, and OOM-priority changes are explicitly denied without audit noise.

Brave alone receives writable NSS database state and `/dev/hidraw[0-9]*` for direct FIDO/YubiKey access. The numeric raw
HID rule can also expose other user-readable HID nodes, including keyboard firmware interfaces, so it is deliberately not
part of the shared browser capability.

Brave starts Mailvelope's `gpgme-json` native-messaging host only by transitioning into `local-gpgme-json`; the browser
profile itself receives no GnuPG access. The host profile executes only the GnuPG build fixed into gpgme, reaches the
agent and keyboxd sockets under `/run/user/$UID/gnupg`, and receives no private-key files. If keyboxd is not running,
gpg autostarts it inside this profile, and the daemon keeps that label until it exits.

Enforced applications deny undeclared access to these sensitive groups:

```text
sops secrets, forge CLI authentication, GPG private keys and agent sockets, password stores,
SSH identities/config/known-host records/control sockets, mail authentication, Secret Service
and keyring broker channels, Yubico U2F registrations, and the writable NixOS configuration clone
```

`lib/apparmor.nix` defines each group's allow rules, deny rules, and protected home roots.
Both the accepted `sensitiveAccess` names and the home-path overlap checks derive from that table.
The same library supplies the inventory schema shared by Home Manager and NixOS; application
and service descriptors retain their separate schemas.

Developer execution is not an automatic credential exemption. A developer tool must list each required sensitive group
explicitly. The current Codex and Claude profiles explicitly receive read-only `gh`/`glab` configuration, SSH
identities/config/known-host records/control sockets, and the GPG agent. The GPG exception includes the public
`common.conf` and mutable trust database, but not secret-key files; forge tokens and SSH known-host records are not
writable. Both agents also receive `~/nixos-config-writable`, but `~/nixos-config` remains a protected promotion target.
They still do not receive SOPS keys, password stores, GPG private key files, or unrelated mail credentials. Every
descriptor with `developer-exec` or any `sensitiveAccess` must include an `elevatedAccessRationale`.

`host-diagnostics` is restricted to `developer-exec` profiles. It grants read-only system journals, AppArmor
feature/profile metadata, bounded cross-process status and command metadata, and selected kernel, PCI, and module
metadata, including DRM/accelerator class discovery and PCI vendor/device identifiers. When debug reporting is enabled,
it also grants owner-read access to the configured AppArmor report tree. It does not grant GPU device nodes, process
environments, memory, foreign file descriptors, kernel log access, or credential paths. Unix ownership and ACL checks
continue to apply.

All profiles allow owner-controlled `/tmp` and `/var/tmp` trees for compatibility. These shared directories remain a
same-UID cross-application exchange channel; use private runtime directories or application state for data that should
not be discoverable by another process running as the same user.

Service profiles use the same read-only closure/direct-execution split, then add exact read-only paths, read-write
paths, and typed service capabilities. Their baseline also permits the generated NixOS NSS configuration;
`runtime-introspection` grants bounded process/network limits and cgroup CPU metadata. Systemd sandboxing remains an
independent layer: a path allowed by AppArmor can still be hidden or read-only under `ProtectSystem`, `ProtectHome`, or
`ReadWritePaths`.

## Registry ownership

Application registrations are defined through `localAppArmor.applications` in the Home Manager module that installs the
package. The application schema is in `modules/home/apparmor.nix`; the current package registrations are in
`modules/home/packages.nix`.

Inspect the evaluated profile registry instead of maintaining a separate package roster:

```bash
nix eval --json \
  .#nixosConfigurations.laptop.config.security.apparmor.policies \
  --apply builtins.attrNames
```

Replace `laptop` with `desktop` for that host. The registry includes application, service, and infrastructure definitions,
including disabled profiles; use `aa-status` on the host to inspect what is loaded.

Font and theme modules register their asset packages through
`localAppArmor.sessionReadPackages` instead of granting the entire Home Manager package set extra permissions.

Rayburst replaces Motrix Next and uses `dev.aninsomniacy.rayburst` for its application state. Upstream does not migrate
Motrix tasks or history; old state is left untouched. Existing `local-motrix` overrides must be renamed to `local-rayburst`.

Service registrations use `security.localAppArmor.services` in their owning module:

- `modules/core/network.nix` registers `local-apply-secret-dns` only when its actual SOPS secret exists;
- `modules/core/services.nix` registers `local-syncthing` from the package and data roots used by the configured
  service.

On the desktop, Syncthing's `~/Sync` resolves to `/srv/syncthing`. Both the logical and canonical paths must be authorized
by AppArmor and the unit's writable-path restrictions. Its home and system image otherwise remain read-only.
The DNS helper has an explicit `CAP_CHOWN` ceiling and atomically installs a `0600` resolved drop-in owned by
`systemd-resolve`.

The application and service inventories record installed workloads that are not currently attached. Candidates identify
the next profiles requiring workload traces; exemptions state why broad launchers, brokers, privileged administrators,
and control-plane services need a different confinement model. A workload cannot be both registered and inventoried
under the same name.

## Add or change an application

Add the descriptor beside the package installation. A minimal entry is:

```nix
localAppArmor.applications.example = {
  package = pkgs.example;
  capabilities = [ "desktop" ];
  homePaths = [ ".config/example" ];
};
```

The default attachment is `${package}/bin/${name}`. Set `executable` when the package uses a different package-relative
path. Paths in `homePaths` are literal home-relative trees and automatically authorize both the directory and
descendants, including names containing spaces. AppArmor glob metacharacters (`*`, `?`, `[`, `]`, `{`, `}`) are rejected.

Use the narrow typed field that matches the requirement:

- `capabilities` for IPC, network, device, namespace, Bubblewrap, terminal, diagnostics, or non-hidden user project
  trees;
- `bubblewrapPackage` for the exact shared Bubblewrap derivation used by a `bubblewrap` capability;
- `containerToolsPackage` for the guarded Podman/Buildah derivation used by a `containers` capability;
- `extraClosureRoots` for helper package data and libraries;
- `executionPackages` for commands in a helper package's direct output;
- `extraExecutables` for one exact executable or AppArmor path expression;
- `profileReentryExecutables` for exact self-profile re-entry with environment scrubbing;
- `userNamespaceRules` plus `userNamespaceRulesRationale` for exceptional namespace behavior;
- `systemBusPeers` for exact well-known system D-Bus peers;
- `sensitiveAccess` plus `elevatedAccessRationale` for an intentionally used sensitive group;
- `extraRules` plus `extraRulesRationale` only when no typed field represents the requirement.

For example, a helper whose output is needed for both data and execution is:

```nix
localAppArmor.applications.example = {
  package = pkgs.example;
  capabilities = [
    "desktop"
    "network"
  ];
  extraClosureRoots = [ pkgs.helper ];
  executionPackages = [ pkgs.helper ];
  homePaths = [ ".config/example" ];
};
```

Do not add broad `/nix/store/** ix` outside `developer-exec`, `/proc/**`, `/run/user/**`, `/dev/**`, home-directory,
D-Bus, Unix-socket, signal, or network rules to the common baseline. Add the relevant capability or exact workload rule.
If a profile is not yet supportable, put the package in `localAppArmor.inventory` with a specific candidate or exemption
rationale.

Avoid wildcards inside store path names, such as `/nix/store/*-gvfs-*`. The parser combines each one with every literal
closure path in the profile; two such rules made Logseq's profile compile about five times slower. Add the package to
`extraClosureRoots` or name its exact output instead.

`user-files` grants recursive read access below non-hidden top-level home directories, including DAC-readable mounted or
remapped files not owned by the user, while write and lock access remains owner-only. This lets document-oriented
applications handle future project and sync folders without exposing dotfile credentials. The protected
`~/nixos-config` tree and the agent-only `~/nixos-config-writable` tree are reserved from that broad grant; enforce mode
adds explicit denies for them. Desktop applications inherit the
bounded runtime metadata they commonly need; the explicit `runtime-introspection` capability provides the same model to
non-desktop workloads. Neither is a general `/proc` or `/sys` grant; broader read-only agent diagnostics require the
separate `host-diagnostics` capability.

## Add or change a service

Register a service beside its actual NixOS definition:

```nix
security.localAppArmor.services.example = {
  unit = "example";
  stagedState = "complain";
  packageRoots = [ config.services.example.package ];
  executionPackages = [ config.services.example.package ];
  capabilities = [
    "network"
    "runtime-introspection"
  ];
  systemBusPeers = [ "org.example.Service" ];
  readOnlyPaths = [ "/etc/example/config" ];
  readWritePaths = [
    "/var/lib/example/"
    "/var/lib/example/**"
  ];
};
```

The generator creates the policy and attaches it to the named systemd unit whenever its effective state is not
`disable`. Keep systemd filesystem, capability, address-family, and syscall controls aligned with the descriptor. Add a
VM behavior test with at least one required allow and one meaningful denial.

## Load time

`apparmor.service` runs before `sysinit.target`, so compiling policies delays every boot and every switch that changes
them. The module replaces nixpkgs' one-parser-per-policy commands with one `apparmor_parser` call per mode, which
compiles the policies in parallel. The policy cache stays disabled: `--complain` bypasses it, and every store file has the
same modification time, so the parser cannot notice that an included file changed.

## Verify a policy change

Run the smallest checks first. None of these commands activates a host:

```bash
nix build .#checks.x86_64-linux.apparmor-mode-matrix \
  --no-update-lock-file --no-link

nix build .#checks.x86_64-linux.apparmor-policy-parser \
  --no-update-lock-file --no-link

nix build .#checks.x86_64-linux.apparmor-vm \
  --no-update-lock-file --no-link

nix build .#checks.x86_64-linux.nixos-config-agent \
  --no-update-lock-file --no-link

nix build .#checks.x86_64-linux.desktop-toplevel \
  .#checks.x86_64-linux.laptop-toplevel \
  --no-update-lock-file --no-link

nix flake check --no-update-lock-file
```

The mode matrix verifies states, overrides, invalid descriptors, package/profile alignment, and systemd attachments.
The parser check parses every desktop, laptop, and all-enforced policy, checks executable paths and container
configuration sources, and verifies that read-only closures grant no writes or execution, ordinary applications get no
broad store access, and Bubblewrap setup privileges stay in the Bubblewrap profiles. Exact rules are not snapshotted;
the VM exercises their effect instead. It enforces a generic service fixture including runtime metadata, the exact
DNS-secret boundary, and a running Syncthing service. It also exercises Bubblewrap namespace brokering, guarded
containers, shared developer caches and metadata, and the credential, GPG private-key, and protected-configuration
boundaries.

The parser may warn that its kernel interface or cache is unavailable in the Nix build sandbox. That warning is expected
when the command succeeds; it uses `--skip-kernel-load` to validate syntax and includes without changing the running
kernel policy.

## Exercise policies on a host

Inspect evaluated modes before activation:

```bash
nix eval --raw \
  .#nixosConfigurations.desktop.config.security.localAppArmor.mode

nix eval --json \
  .#nixosConfigurations.desktop.config.security.apparmor.policies \
  --apply 'policies: builtins.mapAttrs (_: policy: policy.state) policies'
```

Activate a temporary generation, then restart the affected service or fully exit and relaunch the application. Existing
processes keep their old label.

```bash
nixos-rebuild test --flake .#desktop --elevate=run0
run0 -- aa-status

pid="$(systemctl show --property MainPID --value syncthing.service)"
run0 -- cat "/proc/$pid/attr/current"
```

Exercise the complete intended workflow: opening and saving files, portals, clipboard and notifications, devices and
acceleration, networking, helper processes, restart, logout, and reboot paths. Then inspect both enforced denials and
complain-mode observations:

```bash
run0 -- apparmor-report
run0 -- journalctl -b -u apparmor.service
systemctl --failed

run0 -- apparmor-report --profile local-brave --since '30 minutes ago'
run0 -- apparmor-report --boot -1
run0 -- apparmor-report --json > apparmor-report.json
```

`apparmor-report` restricts records to locally managed profiles, groups repeated events, and reports profile-loading
and audit-delivery errors. It reads both journald's audit transport and the kernel fallback, deduplicating copies by
boot, audit ID, and record fields while preserving distinct records from stacked profiles. Kernel rate limiting can
discard most fallback messages even when the audit transport retains them; suppression warnings remain visible.
Findings retain `fsuid` where available so Nix build-user observations can be distinguished from the desktop workload.
`DENIED` entries were blocked, `AUDIT` entries matched an explicit audited allow, and `ALLOWED` entries are
ordinary complain-mode observations. A `null_profile=yes` event
means an executable transition is unresolved and must be fixed before promotion. Do not allow optional telemetry,
probing, or unrelated filesystem discovery merely because it appeared in a report.

## Automatic debug reports

Enable periodic collection when learning or promoting policies:

```nix
security.localAppArmor.debug = {
  enable = true;
  path = "~/.local/state/apparmor-reports";
};
```

The path is an output directory; it may be absolute or begin with `~/`, which resolves against the configured primary
user's home. Every 30 minutes, `apparmor-debug-report.timer` atomically updates `logs.json` with a cumulative report for
the current boot and `boots/<boot-id>.json` with that boot's latest snapshot. The automated report passes `--profile
'*' --compact`, so it includes problem signals from every AppArmor profile while continuing to omit routine successful
load/replace/remove records. Manual `apparmor-report` invocations still default to `local-*` and full detail; add
`--compact` to inspect the same bounded format manually.

Compact reports retain event totals and up to 2,000 distinct `DENIED`, 500 `AUDIT`, 500 null-profile `ALLOWED`,
and 2,000 other `ALLOWED` findings. Later distinct findings appear as per-profile/class overflow counts with a sample
record; after 512 overflow groups, additional profiles/classes are pooled by result and null-profile status.
`summary.omitted_events` counts their events. The audit/kernel deduplication window is also bounded in compact
mode, so a journal copy arriving after its audit ID has left that window can be counted twice. Inspect the full journal
or a targeted manual report when overflow hides a path needed for policy work.

The report contains raw sample paths and process details. Its directories are mode `0700`, its JSON files are mode
`0600`, and all are owned by the configured user. Generate a report immediately or inspect scheduling and failures with:

```bash
run0 -- systemctl start apparmor-debug-report.service
systemctl status apparmor-debug-report.timer
run0 -- journalctl -u apparmor-debug-report.service
```

Per-boot archives are intentionally retained until manually removed. Disabling debug collection removes the service and
timer but does not delete existing reports. An unclean shutdown can leave the final interval only in the persistent
journal; journal rotation and rate limiting also bound what any later report can recover.
Deleting JSON during a boot does not reset its counts: the timer recreates the report from the current boot's journal.
For a fresh baseline after a policy change, reboot into the new generation, then remove the old `logs.json` and
`boots/*.json` files before generating a report. New events from that boot remain visible.

Do not run `aa-logprof` directly against `/etc/apparmor.d`: active files are generated from immutable Nix store paths.
Use suggestions only as research, then add the narrow declarative rule to the owning module and rerun the checks.

## Promote and recover

Promote one profile at a time:

1. Override it to `complain`, activate a test generation, exercise workflows, and inspect the journal.
1. Add only rules required by intended behavior and pass the mode-matrix, parser, VM, and affected-host checks.
1. Override it to `enforce`, repeat the runtime workflow and journal review, then persist the generation.

If a profile blocks a required workflow, set that profile to `complain` or `disable` and rebuild. Use `complain` to
collect more evidence; use `disable` when the attachment itself prevents recovery. Select `staged` to restore the
compatibility baseline.

```bash
nixos-rebuild switch --rollback --elevate=run0
```

Do not disable `security.apparmor.enable` to recover one local profile; that would also remove unrelated system and
package policies.
