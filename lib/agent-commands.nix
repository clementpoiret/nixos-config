# Command prefixes Claude and Codex run outside their command sandboxes without approval, still under AppArmor.
# VCS pushes, deploys, and system switches stay out and keep their approval prompts. Forge CLIs are allowed whole,
# including their PR, merge, and API subcommands.
[
  [ "gh" ]
  [ "glab" ]
  [ "devenv" ]
  [ "uv" ]
  [ "uvx" ]
  [ "ssh" ]
  [ "podman" ]
  [ "buildah" ]
  [
    "nix"
    "build"
  ]
  [
    "nix"
    "develop"
  ]
  [
    "nix"
    "eval"
  ]
  [
    "nix"
    "flake"
  ]
  [
    "nix"
    "log"
  ]
  [
    "nix"
    "path-info"
  ]
  [
    "nix"
    "search"
  ]
  [
    "nix"
    "shell"
  ]
  [
    "nix"
    "why-depends"
  ]
  [ "nix-instantiate" ]
  [
    "jj"
    "git"
    "fetch"
  ]
  [
    "systemctl"
    "status"
  ]
  [
    "systemctl"
    "--user"
    "status"
  ]
  [ "journalctl" ]
]
