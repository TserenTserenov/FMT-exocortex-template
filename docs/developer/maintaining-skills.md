# Skill Support in FMT

## Adding a New Skill

1. Create the `.claude/skills/<name>/` directory.
2. Write `SKILL.md` with this frontmatter:
   ```yaml
   ---
   name: <name>
   description: "..."
   version: 1.0.0
   layer: L1 | L2 | L3
   status: active | experimental | deprecated
   triggers:
     slash: [/<name>]
     phrases: ["..."]
   ---
   ```
3. Add the skill to `docs/skills-catalog.md`.
4. Run `python3 scripts/iwe-catalog-list.py` to verify the change.

## Changing Diagnostic Questions

The `/diagnose` skill does not store questions. The Platform runs the survey through the `diagnostic_step` tool. Edit the question and answer text in `PD.FORM.089-survey.yaml` in the Personal Development Pack. The Learning Context Service builds a snapshot from that file. Do not copy the questions into the skill.

## Removing a Skill

1. Set `status: deprecated` in SKILL.md.
2. Specify `sunset: "FMT vX.Y"` or `sunset_condition: "..."`.
3. Add an entry to CHANGELOG.
4. Remove the files in the next major release.

