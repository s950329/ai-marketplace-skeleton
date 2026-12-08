# Troubleshooting

Common errors and their solutions when developing and distributing plugins.

---

## Common Errors

| Problem | Cause | Fix |
|---------|-------|-----|
| Users don't see a new skill after push | Forgot to bump `plugin.json` `version` | Bump version and push again |
| `plugin validate` fails | SKILL.md frontmatter syntax error, missing `name` or `description` | Check YAML frontmatter syntax and required fields |
| Copilot CLI silently ignores plugin | Missing `.github/plugin/plugin.json` | Run `python3 scripts/validate.py` and apply the fix it prints |
| Gemini CLI refuses to install a plugin folder | Missing `gemini-extension.json`, or `plugin.json` has no `version` | Run `python3 scripts/validate.py` and apply the fix it prints |
| Cursor does not list the marketplace | Missing `.cursor-plugin/marketplace.json` | Run `python3 scripts/validate.py` and apply the fix it prints |
| Codex CLI: `plugin add` cannot find the plugin | Wrong marketplace name after `@` | Use the `name` field of `marketplace.json`, not the repo name. Check with `codex plugin list --available --json` |
| Antigravity: `agy plugin validate` rejects `marketplace.json` | Antigravity has no third-party marketplaces | Install the plugin folder instead: `agy plugin install ./plugins/{name}` |
| Antigravity warns that only the first 24,000 bytes of a skill are loaded | SKILL.md body is too long for Antigravity | Move detail into `references/` files and link to them from SKILL.md |
| Pi or `npx skills` does not list a skill | Skill is outside `plugins/{name}/skills/`, or the plugin is missing from `marketplace.json` | Move the skill folder, or add the marketplace entry |
| A skill is shadowed or missing in Antigravity, Cursor, Pi, or Gemini CLI | Two plugins contain a skill with the same name, and these tools do not add a plugin prefix | Give every skill a unique name across the repo |
| Works with `--plugin-dir` but not after marketplace install | `marketplace.json` `source` path is wrong | Ensure `source` is relative to the repo root |
| Skill can't read sub-resources (scripts/, references/) | Path error | Use paths relative to SKILL.md, e.g. `./references/file.md` |
| Copilot CLI: `Failed to load N skills` | SKILL.md `name:` field contains colon `:` | Remove namespace prefix from `name` |
| `copilot plugin update` still shows old version | Copilot marketplace cache not refreshed | Clear `~/Library/Caches/copilot/marketplaces/{marketplace-name}/` and reinstall (path may vary by version) |
| `claude plugin update` still shows old version | Claude Code marketplace cache not refreshed | Run `git pull` in `~/.claude/plugins/marketplaces/{marketplace-name}/` (path may vary by version) |
| VS Code: `fatal: destination path already exists` | `agentPlugins` cache conflict | Delete `~/Library/Application Support/Code/agentPlugins/github.com/{org}/{repo}` |
| Plugin not showing in VS Code | Chat plugins not enabled | Confirm `chat.plugins.enabled: true` in VS Code settings |

---

## Plugin Auto-namespace Bug

- **Tracking issues:** `anthropics/claude-code#17271`, `#20994`
- **Affects:** Claude Code
- **Symptom:** `plugin.json` `name` field does NOT automatically prefix skill commands
- **Expected:** `/plugin-name:skill-name`
- **Actual:** Sometimes the prefix is not applied
- **Current workaround:** Do not add prefix manually — accept that the namespace mechanism is unstable. Adding prefix manually causes Copilot CLI to fail.
