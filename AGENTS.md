# AGENTS.md — ai-plugin-skeleton

> For human contributors, see [CONTRIBUTING.md](./CONTRIBUTING.md).

## 1. Project Overview

An AI skill plugin skeleton published in Plugin Marketplace format, installable from one repo by every mainstream agent tool: **Claude Code**, **GitHub Copilot CLI**, **OpenAI Codex CLI**, **Gemini CLI**, **Antigravity**, **Cursor**, **Pi**, and any agent covered by `npx skills` (see [§4](#4-multi-tool-compatibility)).

Skills are grouped by user role into plugins:

| Plugin | Description | Target Users |
|--------|-------------|--------------|
| `common-tools` | General-purpose tools: skill creation and evaluation | All roles |

> When using this skeleton, add plugins and skills as needed.

---

## Boundaries

- **Always**: Bump `plugin.json` version before pushing; run `python3 scripts/validate.py` and fix every error it reports; sync README.md and AGENTS.md whenever the skill list changes. Write commit messages (subject and body) in English — this is a public template for English-speaking users.
- **Ask first**: Creating a brand-new plugin, deleting files, renaming an existing skill, modifying CI configuration.
- **Never**: Push directly to `main`; merge a PR without review.

---

## 2. Directory Structure

```
ai-plugin-skeleton/
├── marketplace.json              # Marketplace definition (primary file)
├── package.json                  # Pi package manifest (lists the skill folders)
├── .claude-plugin/
│   └── marketplace.json          # → ../marketplace.json (symlink, read by Claude Code, Codex CLI, Droid, Qwen Code, npx skills)
├── .github/
│   ├── plugin/
│   │   └── marketplace.json      # → ../../marketplace.json (symlink, read by Copilot CLI)
│   └── workflows/
│       ├── validate.yml          # Runs scripts/validate.py on every pull request
│       └── release.yml           # Packages .skill files into a GitHub Release
├── .cursor-plugin/
│   └── marketplace.json          # → ../marketplace.json (symlink, read by Cursor)
├── plugins/
│   └── common-tools/             # Example plugin
│       ├── plugin.json           # Plugin manifest (primary file)
│       ├── gemini-extension.json # → plugin.json (symlink, read by Gemini CLI)
│       ├── .claude-plugin/
│       │   └── plugin.json       # → ../plugin.json (symlink)
│       ├── .github/
│       │   └── plugin/
│       │       └── plugin.json   # → ../../plugin.json (symlink)
│       └── skills/
│           ├── create-plugin/
│           │   └── SKILL.md
│           └── skill-creator/
│               └── SKILL.md
├── scripts/
│   ├── install.sh                # One-click install script
│   ├── create-plugin.sh          # Scaffolds a new plugin
│   └── validate.py               # Checks that every tool can read the repo
├── AGENTS.md                     # This file
├── CONTRIBUTING.md               # Contributor guide for humans
└── README.md
```

---

## 3. Complete Flow for Adding a Skill

### 3a. Choose a Plugin

Pick an existing plugin that fits the target user role, or create a new one.

If none of the existing plugins are a good fit, follow [3d. Register in the marketplace](#3d-register-in-the-marketplace) to create a new plugin.

### 3b. Create SKILL.md

File location: `plugins/{plugin-name}/skills/{skill-name}/SKILL.md`

**Frontmatter template:**

```yaml
---
name: my-skill-name
description: >
  One sentence describing what the skill does. Then list specific trigger conditions:
  trigger when the user mentions "keyword1", "keyword2", or similar phrases.
  Also describe when this skill should NOT be used.
---
```

**Required fields:**
- `name`: kebab-case, identical to the skill's folder name, at most 64 characters — **do not add a namespace prefix** (e.g. `dev-tools:`) — this causes Copilot CLI to fail loading the skill.
- `description`: First sentence states the core function; list trigger keywords; describe inapplicable situations. At most 1,024 characters.

**Recommended SKILL.md body structure:** Role definition → Workflow → Output format → Constraints

### 3c. Attach Sub-resources

| Directory | Purpose | When to use |
|-----------|---------|-------------|
| `references/` | Reference docs, code snippets | Skill needs to reference existing code or external specs |
| `scripts/` | Executable scripts | Skill needs to run validation, generate reports, or other automation |
| `agents/` | Sub-agent definitions | Skill needs to be split into multiple cooperating agents |

Path references: In SKILL.md, use **paths relative to SKILL.md itself**, e.g. `./references/schema.md`.

### 3d. Register in the Marketplace

- **Adding a skill to an existing plugin**: No changes to `marketplace.json` are needed (`source` points to the whole plugin directory, so new skills are picked up automatically).
- **Creating a brand-new plugin**:
  1. Run `bash scripts/create-plugin.sh`. It creates `plugins/{new-plugin}/` with `plugin.json`, every symlink listed in [§4](#4-multi-tool-compatibility), and `skills/`.
  2. The script also adds this entry to the `plugins` array in the root `marketplace.json` (the symlinked copies follow automatically):
     ```json
     {
       "name": "new-plugin",
       "description": "Plugin description",
       "version": "1.0.0",
       "source": "./plugins/new-plugin",
       "category": "category",
       "tags": ["tag1", "tag2"]
     }
     ```

### 3e. Version Management

> ⚠️ After modifying any skill content, you **must** bump the `version` in the corresponding plugin's `plugin.json`; otherwise, users who already have it installed will not receive updates due to caching.

Files to keep in sync:
1. `version` in `plugins/{name}/plugin.json` (primary file — every symlink to it syncs automatically).
2. The `version` of the corresponding plugin entry in the root `marketplace.json` (primary file — symlinks sync automatically).

> 📌 The plugin entry `version` in `marketplace.json` is for display purposes, but it **must stay in sync with `plugin.json`** to avoid version discrepancies.

**Semver rules:**
- Modifying skill content → **patch** (1.0.0 → 1.0.1)
- Adding a new skill → **minor** (1.0.0 → 1.1.0)
- Breaking change (removing or renaming a skill) → **major** (1.0.0 → 2.0.0)

### 3f. Validation

```bash
# Cross-tool consistency (symlinks, versions, skill names) — also runs in CI
python3 scripts/validate.py

# Structure validation
cd plugins/{plugin-name} && claude plugin validate .
agy plugin validate ./plugins/{plugin-name}

# Local load test (Claude Code)
claude --plugin-dir ./plugins/{plugin-name}

# Local load test (Copilot CLI)
copilot --plugin-dir ./plugins/{plugin-name}

# Local install test (Codex CLI) — run from the repo root
codex plugin marketplace add . && codex plugin add {plugin-name}@{marketplace-name}
```

Once loaded:
1. Use `/help` to confirm the skill appears in the list.
2. Call `/{plugin-name}:{skill-name}` to confirm it triggers correctly (other tools use a different form, see [§5](#5-namespace-mechanism)).

### 3g. Sync README and AGENTS.md

When the skill list changes (add, remove, rename, or move a skill), you **must** sync the following files to keep documentation consistent with reality:

| File | Section to update |
|------|-------------------|
| `README.md` | Install commands, available skills list |
| `AGENTS.md` | §1 project overview table, §2 directory structure |

> ⚠️ This is a mandatory rule, not optional. The commit that changes skills must also include the corresponding documentation updates.

### 3h. Pre-commit Checklist

Before committing, verify the following:

- [ ] **Version bumped**: If skill content changed → `plugin.json` (primary) and the plugin entry `version` in root `marketplace.json` are both bumped and in sync (see [3e. Version Management](#3e-version-management)).
- [ ] **Docs synced**: If the skill list changed → `README.md` and `AGENTS.md` are updated (see [3g. Sync README and AGENTS.md](#3g-sync-readme-and-agentsmd)).
- [ ] **Multi-tool compatibility**: `python3 scripts/validate.py` passes (see [§4](#4-multi-tool-compatibility)).

### 3i. Push

After committing, push to the repo. Users who have the marketplace registered will receive updates automatically (provided the version was bumped).

---

## 4. Multi-Tool Compatibility

Each tool looks for the marketplace and the plugin manifest in a different place. Every one of those places is a symlink to a single primary file.

| File | Primary location | Symlinks | Read by |
|------|-----------------|----------|---------|
| Marketplace definition | `marketplace.json` (repo root) | `.claude-plugin/marketplace.json` | Claude Code, Codex CLI, Factory Droid, Qwen Code, `npx skills` |
| | | `.github/plugin/marketplace.json` | Copilot CLI, VS Code |
| | | `.cursor-plugin/marketplace.json` | Cursor |
| Plugin manifest | `plugins/{name}/plugin.json` | `plugins/{name}/.claude-plugin/plugin.json` | Claude Code, Devin |
| | | `plugins/{name}/.github/plugin/plugin.json` | Copilot CLI |
| | | `plugins/{name}/gemini-extension.json` | Gemini CLI |
| | | (none — the primary file is read directly) | Codex CLI, Antigravity, Cursor, Qwen Code, Goose |
| Pi package | `package.json` (repo root) | (none) | Pi — its `pi.skills` glob `./plugins/*/skills` covers every plugin |

Rules:

- Edit only the primary file — symlinks sync automatically.
- `plugin.json` must be a regular file and must keep the `$schema` line. It declares the [Agent Plugins](https://agent-plugins.org) format that several tools read from the plugin root.
- Create new plugins with `scripts/create-plugin.sh` so every symlink exists.
- `python3 scripts/validate.py` checks all of the above. It runs on every pull request.

Skills need no per-tool files. Every tool reads `plugins/{name}/skills/{skill-name}/SKILL.md`.

---

## 5. Namespace Mechanism

The `name` field in a plugin's `plugin.json` is the namespace. How a skill is called after installation depends on the tool:

| Tool | Form |
|------|------|
| Claude Code, Copilot CLI, VS Code, Devin | `/{plugin-name}:{skill-name}` |
| Codex CLI | `${plugin-name}:{skill-name}` |
| Antigravity, Cursor, Factory Droid | `/{skill-name}` |
| Pi | `/skill:{skill-name}` |
| Gemini CLI, Qwen Code, agents installed via `npx skills` | No command — the agent picks the skill by name or description |

Tools without a plugin prefix see only the skill name, so keep skill names unique across all plugins in this repo.

> See [README.md](./README.md#available-skills-after-install) for the full skill list.

---

## 6. Installation

> See [README.md](./README.md#quick-install) for the full installation guide.

- One-click install: `bash scripts/install.sh`

---

## 7. Troubleshooting

> See [CONTRIBUTING.md](./CONTRIBUTING.md#troubleshooting) for the full troubleshooting table.

---

## 8. Version Fields Explained

This repo has three places where `version` appears, each serving a different purpose:

| Location | Example | Purpose |
|----------|---------|---------|
| Top-level `version` in `marketplace.json` | `"version": "1.0.0"` | Marketplace catalog version — not used in practice, has no effect on update logic |
| Plugin entry `version` in `marketplace.json` | `plugins[0].version` | Display-only — shown to users browsing the marketplace; **must stay in sync with `plugin.json`** |
| `version` in `plugin.json` | Each plugin directory | **The only version the CLI uses to decide whether an update is needed** — must be bumped on any content change |

> ⚠️ Only the `version` in `plugin.json` is used by the CLI to determine whether an update is required. Forgetting to bump it means users will never receive updates.
> ⚠️ Although the plugin entry `version` in `marketplace.json` does not affect update logic, it should stay in sync with `plugin.json` to avoid displaying a version that differs from the actual installed version.
