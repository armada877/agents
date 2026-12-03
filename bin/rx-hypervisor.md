# rx hypervisor setup

Commands for the `rx-hypervisor` skill that the skill does not hold.

## Worktree for an owner

Branch from `origin/main`:

```sh
git -C <repo> fetch origin
git -C <repo> worktree add ~/.herdr/worktrees/<repo>/<topic> -b <topic> origin/main
```

For a repo with no remote, run this instead. Add no remote.

```sh
git -C <repo> worktree add ~/.herdr/worktrees/<repo>/<topic> -b <topic> main
```

## Install

Link each program in `bin/` of this repo into `~/.local/bin`. Link each skill
folder into `~/.claude/skills`, `~/.agents/skills`, and `~/.pi/agent/skills`.

## Trust a new project repo

Run this before you start the owner of a new repo. RULES.md allows it for a
repo that h made, and for no other folder.

```sh
f=~/.claude.json; jq --arg k <root>/<Name> '.projects[$k].hasTrustDialogAccepted = true' "$f" > "$f.tmp" && chmod 600 "$f.tmp" && mv "$f.tmp" "$f"
```
