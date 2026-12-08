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
NON_TEXT_RE = re.compile(r"^(true|false|yes|no|on|off|null|~|[-+]?\d+(\.\d+)?)$", re.IGNORECASE)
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
    """Return the JSON object in `path`, or None (after reporting why)."""
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except FileNotFoundError:
        error(rel(path), "file is missing.")
        return None
    except json.JSONDecodeError as e:
        error(rel(path), f"not valid JSON ({e}).")
        return None
    if not isinstance(data, dict):
        error(rel(path), "must contain a JSON object ({ ... }).")
        return None
    return data


def check_link(link, target):
    """`link` must be a symlink that resolves to `target`."""
    expected = os.path.relpath(target, os.path.dirname(link))
    fix = (f"Fix (from the repo root): mkdir -p {os.path.dirname(rel(link)) or '.'} && "
           f"ln -sf {expected} {rel(link)}")
    if not os.path.islink(link):
        if os.path.exists(link):
            error(rel(link), f"must be a symlink to {rel(target)}, not a copy. {fix}")
        else:
            error(rel(link), f"symlink is missing. {fix}")
    elif os.path.realpath(link) != os.path.realpath(target):
        error(rel(link), f"points to the wrong file. {fix}")


def unquote(value):
    """Return the text of a YAML quoted scalar that starts `value`."""
    quote, out, i = value[0], [], 1
    while i < len(value):
        ch = value[i]
        if quote == "'" and value[i:i + 2] == "''":
            out.append("'")
            i += 2
        elif quote == '"' and ch == "\\" and i + 1 < len(value):
            out.append(value[i + 1])
            i += 2
        elif ch == quote:
            break
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def read_frontmatter(path):
    """Return the top-level `key: value` pairs of a SKILL.md frontmatter.

    Values are strings. A value that is a YAML list or mapping is returned as
    None, so callers can reject it.
    """
    with open(path, encoding="utf-8") as f:
        lines = f.read().splitlines()
    if not lines or lines[0].strip() != "---":
        return None
    fields, nested, key = {}, {}, None
    for line in lines[1:]:
        if line.strip() == "---":
            return fields
        match = re.match(r"^([A-Za-z][\w-]*):\s*(.*)$", line)
        if match:
            key, value = match.group(1), match.group(2).strip()
            nested[key] = False
            if value[:1] in ("\"", "'"):
                fields[key] = unquote(value)
                continue
            value = re.sub(r"(^|\s)#.*$", "", value).strip()  # trailing comment
            if value[:1] in ("[", "{") or NON_TEXT_RE.match(value):
                fields[key] = None  # list, mapping, boolean, null or number
            elif re.match(r"^[>|][+-]?$", value):
                fields[key] = ""  # block scalar marker, text follows on indented lines
            else:
                fields[key] = value
                nested[key] = value == ""  # the value starts on the next line
        elif key and line.startswith((" ", "\t")):
            text = line.strip()
            if nested[key] and not fields[key] and re.match(r"^(- |[\w-]+:(\s|$))", text):
                fields[key] = None  # a YAML list or mapping, not text
            elif fields[key] is not None:
                fields[key] = (fields[key] + " " + text).strip()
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
    if not isinstance(fields.get("name"), str) or fields.get("name") != name:
        error(rel(path), f"frontmatter `name` is {fields.get('name')!r} but the folder is "
                         f"{name!r}. They must be identical, with no plugin prefix.")
    if not NAME_RE.match(name) or len(name) > MAX_NAME:
        error(rel(skill_dir), f"skill name must be lowercase letters, digits and single "
                              f"hyphens, at most {MAX_NAME} characters. Rename the folder.")
    description = fields.get("description", "")
    if description is None:
        error(rel(path), "frontmatter `description` must be plain text (not a list, mapping, boolean or number). Put it in quotes if it is text.")
    elif not description:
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
        error("marketplace.json", f"no entry with a local `source` for plugin {name!r}. "
                                  f"Add one to `plugins`.")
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
    marketplace = load_json(marketplace_path)
    if marketplace is None:
        marketplace = {}
    else:
        if not marketplace.get("name"):
            error("marketplace.json", "`name` is required.")
        if not (marketplace.get("owner") or {}).get("name"):
            error("marketplace.json", "`owner.name` is required.")
    for link in MARKETPLACE_LINKS:
        check_link(os.path.join(ROOT, link), marketplace_path)

    # Entries whose `source` is a path in this repo. An entry whose `source`
    # is an object points to another repo and has no folder to check here.
    entries = {}
    seen = set()
    for entry in marketplace.get("plugins", []):
        entry_name = entry.get("name") if isinstance(entry, dict) else None
        if not entry_name:
            error("marketplace.json", "every item in `plugins` must be an object with a `name`.")
            continue
        if entry_name in seen:
            error("marketplace.json", f"plugin {entry_name!r} is listed more than once. "
                                      f"Keep a single entry.")
            continue
        seen.add(entry_name)
        if isinstance(entry.get("source"), str):
            entries[entry_name] = entry
        elif not isinstance(entry.get("source"), dict):
            error("marketplace.json", f"entry {entry_name!r}: `source` is required.")

    plugins_dir = os.path.join(ROOT, "plugins")
    # A marketplace that lists only plugins from other repos has no plugins/ folder.
    plugin_names = sorted(
        d for d in os.listdir(plugins_dir) if os.path.isdir(os.path.join(plugins_dir, d))
    ) if os.path.isdir(plugins_dir) else []
    for name in plugin_names:
        check_plugin(os.path.join(plugins_dir, name), entries)
    for name in entries:
        if name not in plugin_names:
            error("marketplace.json", f"entry {name!r} has no folder plugins/{name}/. "
                                      f"Create the plugin or remove the entry.")

    # Pi reads the skill folders listed in the root package.json.
    package = load_json(os.path.join(ROOT, "package.json"))
    pi = package.get("pi") if package is not None else None
    skills = pi.get("skills") if isinstance(pi, dict) else None
    if package is not None and (not isinstance(skills, list) or PI_SKILLS_GLOB not in skills):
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
