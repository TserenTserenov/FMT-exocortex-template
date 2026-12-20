# Skill Support in FMT

## Add a New Skill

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
3. Add the Skill to `docs/skills-catalog.md`.
4. Run `python3 scripts/iwe-catalog-list.py` to verify the change.

## Update the `diagnose` Rubrics

Source of truth: `shared/rubrics/form-089.yaml`

```bash
# 1. Edit the YAML
vim shared/rubrics/form-089.yaml

# 2. Check for drift
python3 scripts/generate-diagnose-skill.py --check
# If the check fails, update SKILL.md manually so the questions match the YAML

# 3. Commit both files together
git add shared/rubrics/form-089.yaml .claude/skills/diagnose/SKILL.md
git commit -m "feat(diagnose): update rubrics"
```

The pull request check runs the drift check automatically. The pre-commit Hook does not run it because it still uses the old Skill name, `diagnose-iwe`.

## Remove a Skill

1. Set `status: deprecated` in SKILL.md.
2. Set `sunset: "FMT vX.Y"` or `sunset_condition: "..."`.
3. Add an entry to CHANGELOG.
4. Remove the files in the next major Release.

