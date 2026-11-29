{
  inputs,
  lib,
  ...
}:
let
  skillNames = [
    "cross-agent"
    "jujutsu"
    "optimize"
    "precision-review"
    "simplify"
  ];
  skillDirectories = [
    ".agents/skills"
    ".claude/skills"
    ".gemini/skills"
  ];
in
{
  home.file =
    builtins.listToAttrs (
      lib.concatMap (
        directory:
        map (skill: {
          name = "${directory}/${skill}";
          value.source = "${inputs.clementpoiret-skills}/skills/${skill}";
        }) skillNames
      ) skillDirectories
    )
    // {
      # Codex records its own approvals in default.rules and loads every rules file in this directory.
      ".codex/rules/nixos.rules".text = lib.concatMapStrings (
        prefix: "prefix_rule(pattern=${builtins.toJSON prefix}, decision=\"allow\")\n"
      ) (import ../../lib/agent-commands.nix);
      ".codex/AGENTS.md" = {
        force = true;
        source = ./agent-instructions/AGENTS.md;
      };
      ".claude/CLAUDE.md" = {
        force = true;
        source = ./agent-instructions/AGENTS.md;
      };
      ".config/opencode/AGENTS.md" = {
        force = true;
        source = ./agent-instructions/AGENTS.md;
      };
      ".gemini/AGENTS.md" = {
        force = true;
        source = ./agent-instructions/AGENTS.md;
      };
    };
}
