# rx hypervisor setup

Commands for the `rx-hypervisor` skill that the skill does not hold.

## Worktree for an owner

Branch from `origin/main`:

```sh
git -C <repo> fetch origin
git -C <repo> worktree add ~/Work/.worktrees/<repo>/<topic> -b <topic> origin/main
```

For a repo with no remote, run this instead. Add no remote.

```sh
git -C <repo> worktree add ~/Work/.worktrees/<repo>/<topic> -b <topic> main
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
`ps -p <pid> -o pid=` must print nothing. If not, tell the user.

## Close a finished goal

Use Bash on the owner's machine. Paste the needed blocks into one command, not separate tool calls.
After the final report, h puts this line before steps 1–5. Replace the name first.

```sh
owner='o-<topic>'
```

Before the final report, the owner puts this line before steps 1–3.

```sh
owner=me
```
Stop if any command fails. Do not start more workers during cleanup.
These steps cover direct children only. Workers of workers need separate cleanup before these steps.

1. Save the owner and session IDs and whether the owner created its session.
   Check the saved rx record because `rx get` does not show `own_session`.

   ```sh
   set -euo pipefail
   : "${owner:?Set owner before step 1}"
   owner_record=$(rx get "$owner")
   owner_id=$(jq -er '.block_id' <<< "$owner_record")
   owner_session=$(jq -er '.session_id' <<< "$owner_record")
   rx_state_home=${XDG_STATE_HOME:-$HOME/.local/state}
   [[ "$rx_state_home" == /* ]] || rx_state_home=$HOME/.local/state
   owner_owns_session=$(jq -r --arg owner "$owner_id" --arg session "$owner_session" \
     'if .block_id == $owner and .session_id == $session then .own_session == true
      else error("Owner record changed") end' \
     "$rx_state_home/hc/rx/agents/${owner_id#block:}.json")
   ```

2. Define the stop command. Save the PID before each stop.
   Check every saved PID, including Codex. Wait up to five seconds for exit.
   If a PID remains, keep its record and tell the user.
   Do not send a signal to an unchecked PID.
   A restart leaves a finished record for each replaced block ID.
   For such a record, the command only removes the record.

   ```sh
   stop_and_remove() {
     local target=$1 listing record pid attempt
     listing=$(rx ls --all) || return 1
     jq -e --arg id "$target" 'any(.terminals[]; .block_id == $id)' <<< "$listing" >/dev/null || return 0
     record=$(rx get "$target") || return 1
     if [[ $(jq -r '.block_id' <<< "$record") != "$target" ]]; then
       rx rm "$target"
       return
     fi
     pid=$(jq -r '.foreground.pid // empty' <<< "$record") || return 1
     if jq -e '[.status.app, .status.effective_app, .foreground.name] |
         any(. == "codex")' <<< "$record" >/dev/null && [[ -z "$pid" ]]; then
       printf 'No Codex PID for %s; stop and tell the user.\n' "$target" >&2
       return 1
     fi
     rx kill "$target" || return 1
     if [[ -n "$pid" ]]; then
       for attempt in {1..5}; do
         if ! ps -p "$pid" -o pid= >/dev/null; then
           break
         fi
         sleep 1
       done
       if ps -p "$pid" -o pid= >/dev/null; then
         printf 'PID %s remains; stop and tell the user.\n' "$pid" >&2
         return 1
       fi
     fi
     rx rm "$target"
   }
   ```

3. List children by parent ID, including finished records. Do not use names from memory.
   Stop and remove every match. Then check that no child records remain.

   ```sh
   records=$(rx ls --all)
   children=$(jq -r --arg parent "$owner_id" \
     '.terminals[] | select(.parent == $parent) | .block_id' <<< "$records")
   jq --arg parent "$owner_id" \
     '[.terminals[] | select(.parent == $parent) | {name, block_id, state}]' <<< "$records"
   while IFS= read -r child; do
     [[ -z "$child" ]] || stop_and_remove "$child"
   done <<< "$children"
   rx ls --all | jq -e --arg parent "$owner_id" \
     '[.terminals[] | select(.parent == $parent)] | length == 0'
   ```

### h only

4. Refuse to stop yourself. Then stop and remove the owner.

   ```sh
   caller_id=$(rx get me | jq -er '.block_id')
   if [[ "$owner_id" == "$caller_id" ]]; then
     printf 'Cannot stop yourself; stop and tell the user.\n' >&2
     exit 1
   fi
   stop_and_remove "$owner_id"
   rx ls --all | jq -e --arg owner "$owner_id" \
     '[.terminals[] | select(.block_id == $owner or .parent == $owner)] | length == 0'
   ```

5. If the owner did not create its session, keep the session and tell the user.
   Otherwise, kill the saved session only if it remains and holds no blocks.
   If blocks remain, print them, stop, and tell the user. Check again before you mark the goal closed.

   ```sh
   if [[ "$owner_owns_session" != true ]]; then
     printf 'Session %s is not owned by this owner; keep it and tell the user.\n' "$owner_session" >&2
     exit 1
   fi
   sessions=$(rex session ls --json)
   if jq -e --arg session "$owner_session" \
       'any(.sessions[]; .session_id == $session)' <<< "$sessions" >/dev/null; then
     blocks=$(rex block ls -s "$owner_session" --json)
     if ! jq -e '.blocks | type == "array" and length == 0' <<< "$blocks" >/dev/null; then
       printf '%s\n' "$blocks"
       printf 'Session still holds blocks; stop and tell the user.\n' >&2
       exit 1
     fi
     rex session kill "$owner_session"
   fi
   rex session ls --json | jq -e --arg session "$owner_session" \
     '[.sessions[] | select(.session_id == $session)] | length == 0'
   ```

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
