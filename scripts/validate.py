#!/usr/bin/env python3
"""Check that every agent tool can read this marketplace.

Run from anywhere:  python3 scripts/validate.py

Each tool looks for the marketplace, the plugin manifest, and the skills in a
different place. This script checks that all of those places exist, point to
the single primary file, and agree with each other. Exits 1 on any error.
"""

import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Links that must resolve to the root marketplace.json.
MARKETPLACE_LINKS = [
    ".claude-plugin/marketplace.json",  # Claude Code, Codex CLI, Droid, Qwen Code, npx skills
    ".github/plugin/marketplace.json",  # Copilot CLI, VS Code
    ".cursor-plugin/marketplace.json",  # Cursor
]

# Links inside each plugin that must resolve to its plugin.json.
PLUGIN_LINKS = [
    ".claude-plugin/plugin.json",  # Claude Code
    ".github/plugin/plugin.json",  # Copilot CLI
    "gemini-extension.json",       # Gemini CLI
]

AGENT_PLUGINS_SCHEMA = "https://agent-plugins.org/schemas/1.0.0/plugin.schema.json"
PI_SKILLS_GLOB = "./plugins/*/skills"
NAME_RE = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
MAX_NAME = 64
MAX_DESCRIPTION = 1024

errors = []
skill_owners = {}  # skill name -> plugin that first defined it


def error(path, message):
    errors.append(f"{path}: {message}")


def rel(path):
    return os.path.relpath(path, ROOT)


def load_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        error(rel(path), "file is missing.")
    except json.JSONDecodeError as e:
        error(rel(path), f"not valid JSON ({e}).")
    return None


def check_link(link, target):
    """`link` must be a symlink that resolves to `target`."""
    expected = os.path.relpath(target, os.path.dirname(link))
    fix = f"Fix: ln -sf {expected} {rel(link)}"
    if not os.path.islink(link):
        if os.path.exists(link):
            error(rel(link), f"must be a symlink to {rel(target)}, not a copy. {fix}")
        else:
            error(rel(link), f"symlink is missing. {fix}")
    elif os.path.realpath(link) != os.path.realpath(target):
        error(rel(link), f"points to the wrong file. {fix}")


def read_frontmatter(path):
    """Return the top-level `key: value` pairs of a SKILL.md frontmatter."""
    with open(path, encoding="utf-8") as f:
        lines = f.read().splitlines()
    if not lines or lines[0].strip() != "---":
        return None
    fields, key = {}, None
    for line in lines[1:]:
        if line.strip() == "---":
            return fields
        match = re.match(r"^([A-Za-z][\w-]*):\s*(.*)$", line)
        if match:
            key, value = match.group(1), match.group(2).strip()
            # Block scalar markers (`>`, `|`, `>-` ...) carry no text themselves.
            fields[key] = "" if re.match(r"^[>|][+-]?$", value) else value.strip("\"'")
        elif key and line.startswith((" ", "\t")):
            fields[key] = (fields[key] + " " + line.strip()).strip()
    return None  # closing --- not found


def check_skill(skill_dir):
    name = os.path.basename(skill_dir)
    path = os.path.join(skill_dir, "SKILL.md")
    if not os.path.isfile(path):
        error(rel(skill_dir), "has no SKILL.md. Add one or remove the folder.")
        return
    fields = read_frontmatter(path)
    if fields is None:
        error(rel(path), "must start with a YAML frontmatter block between two `---` lines.")
        return
    if fields.get("name") != name:
        error(rel(path), f"frontmatter `name` is {fields.get('name')!r} but the folder is "
                         f"{name!r}. They must be identical, with no plugin prefix.")
    if not NAME_RE.match(name) or len(name) > MAX_NAME:
        error(rel(skill_dir), f"skill name must be lowercase letters, digits and single "
                              f"hyphens, at most {MAX_NAME} characters. Rename the folder.")
    description = fields.get("description", "")
    if not description:
        error(rel(path), "frontmatter `description` is missing or empty.")
    elif len(description) > MAX_DESCRIPTION:
        error(rel(path), f"frontmatter `description` is {len(description)} characters; "
                         f"the limit is {MAX_DESCRIPTION}. Shorten it.")


def check_plugin(plugin_dir, entries):
    name = os.path.basename(plugin_dir)
    manifest_path = os.path.join(plugin_dir, "plugin.json")
    if os.path.islink(manifest_path):
        error(rel(manifest_path), "must be a regular file (it is the primary manifest), not a symlink.")
        return
    manifest = load_json(manifest_path)
    if manifest is None:
        return

    if manifest.get("name") != name:
        error(rel(manifest_path), f"`name` is {manifest.get('name')!r} but the folder is "
                                  f"{name!r}. They must be identical.")
    if not NAME_RE.match(name):
        error(rel(plugin_dir), "plugin name must be lowercase letters, digits and single hyphens.")
    if manifest.get("$schema") != AGENT_PLUGINS_SCHEMA:
        error(rel(manifest_path), f'add "$schema": "{AGENT_PLUGINS_SCHEMA}".')
    if not manifest.get("version"):
        error(rel(manifest_path), "`version` is required (Gemini CLI refuses a manifest without it).")

    for link in PLUGIN_LINKS:
        check_link(os.path.join(plugin_dir, link), manifest_path)

    entry = entries.get(name)
    if entry is None:
        error("marketplace.json", f"no entry for plugin {name!r}. Add one to `plugins`.")
    else:
        if entry.get("source") != f"./plugins/{name}":
            error("marketplace.json", f"entry {name!r}: `source` must be \"./plugins/{name}\".")
        if entry.get("version") != manifest.get("version"):
            error("marketplace.json", f"entry {name!r}: `version` is {entry.get('version')!r} but "
                                      f"{rel(manifest_path)} says {manifest.get('version')!r}. "
                                      f"Set both to the same value.")

    skills_dir = os.path.join(plugin_dir, "skills")
    if os.path.isdir(skills_dir):
        for skill in sorted(os.listdir(skills_dir)):
            skill_dir = os.path.join(skills_dir, skill)
            if os.path.isdir(skill_dir):
                check_skill(skill_dir)
                # Several tools show skills without a plugin prefix.
                owner = skill_owners.setdefault(skill, name)
                if owner != name:
                    error(rel(skill_dir), f"skill name {skill!r} is already used by plugin "
                                          f"{owner!r}. Rename one of them.")


def main():
    marketplace_path = os.path.join(ROOT, "marketplace.json")
    marketplace = load_json(marketplace_path) or {}
    if marketplace:
        if not marketplace.get("name"):
            error("marketplace.json", "`name` is required.")
        if not (marketplace.get("owner") or {}).get("name"):
            error("marketplace.json", "`owner.name` is required.")
    for link in MARKETPLACE_LINKS:
        check_link(os.path.join(ROOT, link), marketplace_path)

    entries = {}
    for entry in marketplace.get("plugins", []):
        entries[entry.get("name")] = entry

    plugins_dir = os.path.join(ROOT, "plugins")
    plugin_names = sorted(
        d for d in os.listdir(plugins_dir) if os.path.isdir(os.path.join(plugins_dir, d))
    )
    for name in plugin_names:
        check_plugin(os.path.join(plugins_dir, name), entries)
    for name in entries:
        if name not in plugin_names:
            error("marketplace.json", f"entry {name!r} has no folder plugins/{name}/. "
                                      f"Create the plugin or remove the entry.")

    # Pi reads the skill folders listed in the root package.json.
    package = load_json(os.path.join(ROOT, "package.json")) or {}
    if package and PI_SKILLS_GLOB not in (package.get("pi") or {}).get("skills", []):
        error("package.json", f'`pi.skills` must include "{PI_SKILLS_GLOB}" so Pi finds every plugin.')

    if errors:
        print(f"Validation failed with {len(errors)} error(s):\n")
        for message in errors:
            print(f"  ✗ {message}")
        return 1
    print(f"Validation passed: {len(plugin_names)} plugin(s), all tool entry points in sync.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
