# agent-bootstrap

One command to set up your coding agents with skills and your personal agents store.

## Quick Start

```bash
curl -fsSL https://raw.githubusercontent.com/jayr-abawag/agent-bootstrap/main/bootstrap.sh | bash
```

## Prerequisites

- **git** — any recent version
- **Node.js ≥ 18** — [nodejs.org](https://nodejs.org/) or via package manager (nvm, brew, apt, etc.)
- **npx** — comes with Node.js

Optional but recommended:
- **GitHub CLI (`gh`)** — authenticated (`gh auth login`) for private repo access
- **SSH key** — added to GitHub for SSH clone fallback

## What Gets Installed

| Location | Contents |
|----------|----------|
| `~/.agents/` | Your private agents store (cloned from `github.com/jayr-abawag/agents-store`) |
| `~/.agents/skills/*` | The store's own skills, linked into opencode by its `setup.sh` |
| `~/.agents/.skill-lock.json` | Skills CLI global lockfile (version 3; records every CLI-installed skill) |
| `~/.claude/skills/*`, other agents | CLI-placed skills for each `-a` agent (v1.9.1 places copies for `claude-code`; other agents may be linked) |

Default agents: `amp,claude-code,cline,codex,cursor,droid,fx,gemini-cli,github-copilot,kilo,kimi-code-cli,opencode,pi,warp,zed` — override with `--agents` or `SKILLS_AGENTS`.

Default skills sources:
- `mattpocock/skills` — all 40 skills (`*`)
- `vercel-labs/skills` — `find-skills` only

## Customization

### Different agents
```bash
curl -fsSL ... | bash -s -- --agents "claude-code,opencode,zed,codex"
```
Or via env: `SKILLS_AGENTS="claude-code,opencode" curl ... | bash`

### Different store
```bash
curl -fsSL ... | bash -s -- --store-url https://github.com/your-org/your-store
```
Or via env: `AGENTS_STORE_URL=git@github.com:you/store.git curl ... | bash`

> The default `--store-url` points at the author's **private** store. Fork this repo or pass `--store-url`/`AGENTS_STORE_URL` to use your own; strangers get an auth failure, not access.

### Different store directory
```bash
curl -fsSL ... | bash -s -- --store-dir ~/my-agents
```

### Skip steps
```bash
# Only install skills (store already present)
curl -fsSL ... | bash -s -- --skip-store

# Only clone/pull store
curl -fsSL ... | bash -s -- --skip-skills
```

### Update skills after install
```bash
curl -fsSL ... | bash -s -- --update-skills
```

### Dry run (preview actions)
```bash
curl -fsSL ... | bash -s -- --dry-run
```

## Adding a Skill Source

Edit the `SOURCES` array in `bootstrap.sh` (or fork this repo):
```bash
SOURCES=(
    "mattpocock/skills:*"
    "vercel-labs/skills:find-skills"
    "owner/repo:skill-name"   # specific skill
    "owner/repo:*"            # all skills from a repo
)
```

Format: `"owner/repo:skill-or-*"`. Colon separates repo from skill selector.

## Adding Your Own Skill

1. Create a skill directory under `~/.agents/skills/your-skill/` with a `SKILL.md`
2. Commit and push to your agents store
3. Run `bootstrap.sh` again — `setup.sh` will link it

## Refresh / Re-run

The script is idempotent. Re-run anytime:
- Store: `git pull --ff-only` (no-op if clean)
- Skills: re-running refreshes them in place (re-install/overwrite, exit 0); the lockfile is updated
- `setup.sh`: safe to re-run (compares resolved symlink targets)

## Troubleshooting

| Issue | Fix |
|-------|-----|
| `node: command not found` | Install Node.js ≥ 18 |
| `Node.js major version X < 18` | Upgrade Node.js |
| `git clone` fails (private repo) | `gh auth login` or add SSH key to GitHub |
| `Directory exists but not a git repo` | Use `--store-dir` pointing elsewhere |
| `Origin does not match` | Directory has different remote; use different `--store-dir` |
| Skill install fails | Check source name; run with `--dry-run` to see command |
| `claude` agent not found | Use `claude-code` (the actual agent id) |

## How It Works

1. **Preflight** — verifies git, Node ≥ 18, npx; prints platform hint
2. **Store** — clones/pulls agents store (gh → SSH → HTTPS fallback), runs `setup.sh`
3. **Skills** — installs from each source via `npx skills@latest add -g -y -a <agents> -s <skills> </dev/null`
4. **Summary** — logs to stderr

No `sudo`, no destructive operations, no bash-4 features (macOS 3.2 compatible).

## License

MIT — do whatever you want.
