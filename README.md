# Agent Environment Sync

Export and replicate AI agent environment (skills, plugins, configs) across macOS machines.

## Quick Start

```bash
# On source Mac: scan and export
./agent-export.sh

# On target Mac: copy output/ folder over, then install
./agent-install.sh         # only installs missing items
```

## What Gets Exported

All generated files go into `output/` (not committed to git). Each user generates their own via `agent-export.sh`.

```
output/
├── agent-env.txt              ← plain-text list of skills + plugins
└── configs/
    └── claude-code/
        ├── CLAUDE.md
        └── settings.json
```

### `agent-env.txt` format

```
# skills                    ← cross-platform, installed via npx skills
ibelick/ui-skills
obra/superpowers
...

# claude-code/plugins       ← Claude Code specific
brainstorming@superpowers-marketplace
code-review@superpowers-marketplace
...
```

## Scripts

### `agent-export.sh`

Scans the current machine, writes `output/agent-env.txt` and copies config files to `output/configs/`.

### `agent-install.sh`

Reads `output/agent-env.txt`, compares against locally installed items, and only installs what's missing. Restores config files from `output/configs/` with `.bak.<timestamp>` backup.

**Options:**

| Flag | Description |
|------|-------------|
| `--skip-skills` | Skip skills installation |
| `--skip-plugins` | Skip Claude Code plugins |
| `--skip-configs` | Skip config file restore |

**Prerequisites:** `jq`, `npx` (skills), `claude` (plugins)

## Adding a New Platform

Add a new section to `output/agent-env.txt`:

```
# <platform>/plugins
item-a
item-b
```

Add matching config directory under `output/configs/<platform>/` and update `agent-install.sh` to handle the new section.
