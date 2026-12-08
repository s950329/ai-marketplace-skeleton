# ai-plugin-skeleton — Plugin Marketplace

This repo can be used to scaffold an AI skill plugin marketplace. Follow these steps to get started:

1. Press the **"Use this template"** button at the top of this repo to create a new repo with the contents of this skeleton.
2. Tell your AI agent to customize the skeleton by pasting: `Customize this plugin skeleton for my project by following the guide in: @docs/get-started-for-agent.md`
3. Or follow the [Get Started](./docs/get-started.md) guide manually to replace all placeholders throughout the files.
4. Have fun creating your plugins.

---

## Supported Tools

One repo, one copy of each skill. Every tool below can install from it.

| Tool | How it installs |
|------|-----------------|
| Claude Code, GitHub Copilot CLI, OpenAI Codex CLI, Factory Droid, Qwen Code | Add this repo as a plugin marketplace, then install plugins by name |
| VS Code, Cursor | Add this repo as a marketplace in the editor |
| Gemini CLI, Antigravity | Install a plugin folder from a local clone |
| Devin | Install a plugin folder straight from GitHub |
| Pi | Install the repo as a Pi package |
| OpenCode, Amp, Windsurf, Kiro, Goose, and 70+ other agents | `npx skills add` copies the skills into the agent |
| Claude.ai (web) | Upload `.skill` files from a GitHub Release |

## Quick Install

```bash
git clone https://github.com/your-org/your-repo && cd your-repo
./scripts/install.sh
```

The script detects the agent CLIs on your machine (`claude`, `copilot`, `codex`, `gemini`, `agy`, `pi`), then lets you choose which tools and which plugins to install.

## Plugin Installation Guide

> The examples below use `your-org/your-repo` as a placeholder — replace it with your actual repo path. `your-marketplace` is the `name` field in `marketplace.json`.

### Claude Code

```bash
claude plugin marketplace add your-org/your-repo
claude plugin install common-tools@your-marketplace
```

### GitHub Copilot CLI

```bash
copilot plugin marketplace add your-org/your-repo
copilot plugin install common-tools@your-marketplace
```

### OpenAI Codex CLI

```bash
codex plugin marketplace add your-org/your-repo
codex plugin add common-tools@your-marketplace
```

### Factory Droid

```bash
droid plugin marketplace add your-org/your-repo
droid plugin install common-tools@your-marketplace --scope user
```

### Qwen Code

```bash
qwen extensions sources add your-org/your-repo
qwen extensions install your-org/your-repo:common-tools
```

### Gemini CLI

Gemini CLI installs one extension per folder, so clone the repo first:

```bash
git clone https://github.com/your-org/your-repo
gemini extensions install ./your-repo/plugins/common-tools
```

### Antigravity

```bash
git clone https://github.com/your-org/your-repo
agy plugin install ./your-repo/plugins/common-tools
```

### Devin

```bash
devin plugins install your-org/your-repo#plugins/common-tools
```

### Pi

```bash
pi install git:github.com/your-org/your-repo
```

This installs the skills of every plugin in the repo.

### Cursor

Open **Customize**, choose **From GitHub Repository**, and enter `your-org/your-repo`. Then install the plugins you want from the list.

### VS Code Installation

If you use Claude Code or Copilot inside VS Code, follow these steps:

#### Step 1: Enable Plugin Support & Add the Marketplace

Open **Settings** (`Cmd + ,`) and search for `plugin`:

1. Check **Chat > Plugins: Enabled** to enable agent plugin support.
2. Under **Chat > Plugins: Marketplaces**, click `Add Item` and enter your repo path (e.g. `your-org/your-repo`).

#### Step 2: Install a Plugin

Go to the **Extensions** sidebar, search for `@agentPlugins`, and click **Install** on any plugin you want.

After installing, type `/` in VS Code Chat to see the list of available skills.

### Any Other Agent (OpenCode, Amp, Windsurf, Kiro, Goose, ...)

The [`skills`](https://github.com/vercel-labs/skills) installer copies the skills into the agent you pick:

```bash
npx skills add your-org/your-repo
```

To install the skills of a single plugin:

```bash
npx skills add https://github.com/your-org/your-repo/tree/main/plugins/common-tools
```

## Claude.ai Web Installation (No CLI Required)

If you don't use the CLI or VS Code, you can install skills directly into Claude.ai from a GitHub Release:

1. Go to the [Releases page](../../releases) and download the zip file you need.
2. Unzip it — inside you'll find one or more `.skill` files (each file is a standalone skill).
3. Go to [Claude.ai](https://claude.ai), open the left menu, and navigate to **Customize** → **Skills** → **Create skill** → **Upload a skill**.
4. Upload the `.skill` file you want.
5. Type `/` in a conversation to confirm the skill appears in the available command list.

> Each `.skill` file can be installed independently — you don't need to upload all of them.

## Available Skills After Install

### common-tools (General)

| Skill | Description |
|-------|-------------|
| `skill-creator` | Create, evaluate, and package skills |
| `create-plugin` | Scaffold a new plugin and register it in the marketplace |

How you call a skill depends on the tool:

| Tool | Example |
|------|---------|
| Claude Code, Copilot CLI, VS Code, Devin | `/common-tools:skill-creator` |
| Codex CLI | `$common-tools:skill-creator` |
| Antigravity, Cursor, Factory Droid | `/skill-creator` |
| Pi | `/skill:skill-creator` |
| Gemini CLI, Qwen Code, and other agents | Ask for the skill by name |

## Creating a New Plugin

### For Agents

Copy and paste this prompt to your LLM agent (Claude Code, AmpCode, Cursor, etc.):

```
Create a new plugin in this repository by following the instructions in:
@plugins/common-tools/skills/create-plugin/SKILL.md
```

The agent will ask you a few questions and then scaffold everything automatically.

Or if the `common-tools` plugin is already installed, call its `create-plugin` skill (for example `/common-tools:create-plugin` in Claude Code or Copilot CLI).

### For Humans

```bash
bash scripts/create-plugin.sh
```

The script walks you through the same questions interactively and produces the same result.

---

## Updating Plugins

Claude Code and Copilot CLI check for updates automatically when they start. To update manually:

| Tool | Command |
|------|---------|
| Claude Code | `claude plugin update common-tools@your-marketplace` |
| GitHub Copilot CLI | `copilot plugin update common-tools@your-marketplace` |
| OpenAI Codex CLI | `codex plugin marketplace upgrade your-marketplace` |
| Factory Droid | `droid plugin marketplace update your-marketplace` |
| Qwen Code | `qwen extensions update common-tools` |
| Gemini CLI | `git pull` in your clone, then install the plugin folder again |
| Antigravity | `git pull` in your clone, then install the plugin folder again |
| Devin | `devin plugins update common-tools` |
| Pi | `pi update --extensions` |
| `npx skills` | `npx skills update` |

---

> For directory structure details, see [AGENTS.md](./AGENTS.md#2-directory-structure).<br>
> Want to contribute? Read [CONTRIBUTING.md](./CONTRIBUTING.md).<br>
> AI coding agents maintaining this repo should refer to [AGENTS.md](./AGENTS.md).<br>
> Template developers: [Get Started](./docs/get-started.md) · [Plugin Design Guide](./docs/plugin-design-guide.md) · [Troubleshooting](./docs/troubleshooting.md) · [References](./docs/references.md)
