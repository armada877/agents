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

## Restart agents after a pod restart

Each Rex block comes back as a bare `bash`. Names, labels, and parents stay
in `rx ls`. Restart each agent in its own block. Then the names, labels, and
worker links stay. `[test: rx read on a restarted owner, 2026-12-07]`

1. Run `rx ls`. Each restarted agent shows a shell, not its program.
2. Send the start command with `--raw`. A plain `rx send` wraps the text in
   `<rx from="h">...</rx>`, and bash fails with a syntax error.
   `[help: rx send --help]`

   ```sh
   rx send --raw o-<topic> 'cd <worktree> && env -u CLAUDE_CODE_CHILD_SESSION <kind> "<first prompt>"'
   ```

   Use the first prompt of the owner. Add "Your goal and `state.md` are in
   <path>. Read them first." Rules say to start fresh, not with `--resume`.
3. Clear each old decision label. It points to a prompt in a dead session.
   `rx label <name> decision=` removes the label. Also remove
   `decision-kind=`. `[help: rx label --help]`
4. Run `rx decisions`. Only new items must remain.

## Stop a Codex agent

Before the stop, record `rx get <name> | jq .foreground.pid`. After the stop,
`ps -p <pid>` must print nothing. If not, tell the user.

## New project repo

Run `git init -b main <root>/<Name>`. Make no remote unless the user asks.
Ask if it is private or public.

## Trust a new project repo

Run this before you start the owner of a new repo. RULES.md allows it for a
repo that h made, and for no other folder.

```sh
f=~/.claude.json; jq --arg k <root>/<Name> '.projects[$k].hasTrustDialogAccepted = true' "$f" > "$f.tmp" && chmod 600 "$f.tmp" && mv "$f.tmp" "$f"
```

## Peer queue

`h-queue.md` is next to `h-state.md`. Use another machine for a new owner
only if the default is down, or the work needs it. Start each line with a request ID:
`q<n> <request>`. Put the ID in the request text. A peer h skips an ID that
it already did. When `rex hosts check` shows the host up, send the lines in
order. Delete each line after its send.

## Peer reply

Reply to `from="NAME@MACHINE"` with `rx --host MACHINE send NAME "<reply>"`.
Take both values from `from=`. Use them only if each matches
`[A-Za-z0-9][A-Za-z0-9._:-]*`.

## Peer reply fails

A reply fails when the sender label is not in `rex hosts list`. Queue the
reply in `h-queue.md`. Tell the user in one line that the reverse host entry
is missing. Ask the user to do the steps below. Do not run `rex hosts add`.
To delete an entry, the user runs `rex hosts remove <label>`.

## Peer hosts

Do this on each machine. The `/rex` skill describes `rex hosts` and
`rex -S`. Install it with `rex skill setup`. Each machine must list the other
one in `rex hosts`, or the `reach` reply of a peer fails.

```sh
rex hosts list
rex hosts add <peer> <endpoint>
rex hosts check
```

Use the label that the other machine puts in `RX_MACHINE`. Set `RX_MACHINE`
before the non-interactive `return` in the shell profile. Agent shells then
read it.
