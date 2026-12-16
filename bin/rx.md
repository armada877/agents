# rx

`rx` runs agents in Rex terminals and watches them. It replaces the parts
of `hc` that the agent skills use. It calls the `rex` CLI. It needs Rex
0.1.0-preview.25 or later. `[test: rex whoami, preview.25]`

For the `rex` CLI itself, use the `/rex` skill. Install it with
`rex skill setup`. If it is missing, run `rex whoami --json` and `rex --help`.
This file covers only `rx`.

## Concepts

- A terminal is one Rex block. `$REX_BLOCK` is your address.
- A name, for example `w-fix`, is unique among live terminals.
- `rx run --new-session` makes a Rex session with the same name. Use it for
  owners. Workers open as tabs in the session of the caller.
- The terminal that runs `rx run` is the parent. A child ends when its
  parent ends, unless you give `--outlive-parent`.
- Rex keeps one text label for each block. `rx` keeps the other labels,
  the parent, and the notes in a registry:
  `${XDG_STATE_HOME:-$HOME/.local/state}/hc/rx/agents/<block>.json`, mode 600.
- Status comes from the OSC 7501 reports of the program, as in hc.
  `[code: rex docs build/program-status]` Plain programs report no status.

## Commands

```sh
rx run --name w-fix --cwd <dir> --label role=worker -- claude "<task>"
rx run --name o-topic --new-session --outlive-parent --cwd <dir> -- claude "<task>"
rx ls [--all] [--label role=hypervisor]
rx get <t>
rx read <t> [--lines N]
rx send <t> "<text>"
rx keys <t> down enter
rx wait <t> [--output X] [--timeout S]
rx restart <t> [--timeout S] [--dry-run] [--force]
rx restart <t> --cancel
rx restart --idle [--timeout S] [--dry-run] [--force]
rx wait --children any|all [--timeout S]
rx label <t> decision="<one line>" decision-kind=approval
rx kill <t>; rx rm <t>
rx decisions
rx sandbox ARGS...
rx claude-session <t> [--id]
rx --host <host> ls|get|read|send|wait ...
```

`<t>` is a name, a full block ID, or `me`. Output is JSON, except `read`,
`decisions`, and `claude-session`. Errors are JSON on stderr. Exit codes:
3 not found, 7 needs target, 9 blocked, 10 name taken, 11 finished,
12 still live, 13 peer down, 124 timeout.

`rx run` gives the program `RX_NAME`, `RX_PARENT`, and `RX_ROLE` (the
`role` label). Rex does not pass the environment of the caller to the new
terminal. `[test: rex run probe, 2026-11-27]` One command string with a
space runs through `sh -c`.

## Sandbox

`rx sandbox ARGS...` runs `rx-sandbox` from the same bin folder.
It passes each argument unchanged, including `--help` and `-C`.
See [rx-sandbox](rx-sandbox.md) for config and commands.
This command does not need Rex.
Put `sandbox` first. Host options before `sandbox` produce a local-only error.

## Another host

`rx --host <host> <command>` acts on another Rex server. `<host>` is a
label from `rex hosts`. Only `ls`, `get`, `read`, `send`, and `wait` take
`--host`. Every other command exits 2 with `usage`.

- `rx` runs `rex -S <host> ...` for each `rex` call of that run. A label
  does not work in `REX_SERVER`. `[test: REX_SERVER=<label> rex whoami]`
- `rx` removes `REX_SERVER` from the environment of every `rex` call and of
  the watcher, with or without `--host`. A stray value cannot point a local
  `rx` at another server.
- A host run does not read or write the registry. It does not start the
  watcher. The registry holds only local terminals.
- `<t>` is a Rex block label, a session label, or a block ID. A block label
  is tried first. `me` is not allowed. Two or more block label matches give
  `usage`: use the block ID. If a session label has several blocks, `rx`
  picks the one block with a foreground app (`status.app` in `ls`). If not
  exactly one has it, the result is `usage`.
- `rx --host <host> ls` lists the blocks that Rex shows, with `name` (the
  block label), `session_label`, `host`, and `status`. It has no `--label`
  and no `--all`. Registry labels, `parent`, and `cwd` are not available.
- `rx --host <host> wait` does not take `--children`.
- `rx --host <host> send` tags the text with the sender and its machine:
  `<rx from="NAME@MACHINE" reach="rx --host MACHINE send NAME">`. `MACHINE`
  is `RX_MACHINE`, or else the short host name of the sender. The receiver
  replies with the `reach` command. `MACHINE` must be a label that the
  receiver has in `rex hosts`.
- `rx --host <host> send` does not take `--force` or `--raw`. It exits 2
  with `usage`. The sender name, `MACHINE`, and the `--host` label must match
  `[A-Za-z0-9][A-Za-z0-9._:-]*`. Else it exits 2 with `usage`, before any
  `rex` call.
- If `rex whoami` fails for the host, a `rex` error becomes
  `{"error": {"kind": "peer_down", "message": "cannot reach <host>: peer down"}}`
  with exit 13. It is not "is gone". Any other `rex` error keeps its own
  kind.

## Send

`rx send` waits until the status is `idle` or `done`, and the input box is
empty, for two checks in a row. Then it pastes the text and presses Enter.
A user draft holds the message. A plain program gets the text at once.
`rx send` refuses a `blocked` agent unless you give `--force`. The default
timeout is 600 seconds.

`rx send --detach` resolves the target and refuses a gone target at once. A
`blocked` target is not an error. It starts the normal send in a background
process with a new session and no stdio, and prints
`{"queued": true, "target": ..., "pid": ...}`. It exits 0 at once. The
background send keeps the same tag, `--raw`, and `--force`. Use it when the
caller must not wait, for example a worker that sends its final REPORT.

The background send gets an internal `--wait-blocked` flag. It treats
`blocked` as not ready and keeps polling. It pastes only when the status is
`idle` or `done` and the input box is empty. A plain `rx send` has no such
flag and still refuses a `blocked` agent.

With `--detach`, the default `--timeout` is 3600 seconds. A given `--timeout`
wins. When the background send fails later (timeout, or the target is gone),
it appends one JSON line to `$XDG_STATE_HOME/hc/rx/send-failures.log`
(`~/.local/state/hc/rx/send-failures.log` by default):
`{"time": ..., "target": ..., "kind": ..., "message": ...}`.

A foreground `rx send` keeps the caller `working` during this wait. An `rx wait` on the caller can then time out (exit 124). `[test: owner to h, 2026-11-28]`

It wraps the text in a tag: `<rx from="o-topic">text</rx>`. A message to
your own child also has `reach="rx send <you> when done or stuck"`. A
sender with no rx name uses its block ID. `--raw` sends the text without a
tag.

`rx send` refuses to run in a Codex sandbox, with exit code 1, and sends
nothing. The sandbox stops the background process of `--detach` when the tool
call ends. The sign is that process 1 is `codex-linux-sandbox`. A Codex worker
ends its final message with its `REPORT:` line instead. See
[blocked-hooks.md](blocked-hooks.md).

## Restart

`rx restart NAME` waits for two safe checks and saves a plan under the registry lock.
It releases the lock, waits at least one second, then locks and checks again before `/exit`.
A safe check needs OSC status `idle` or `done`, an empty input box, and no open decision or prompt.
The Claude session file must also report `status=idle`.
Session status `busy` or `shell` prevents restart, even when the input prompt looks ready.
Claude can be the pane program or run inside an interactive `bash`, `sh`, `zsh`, or `dash`.
For a shell, Rex must confirm its process ancestry.
Claude must be a direct child of the pane shell. Nested shells are refused before `/exit`.
The helper refuses shell scripts and `-c` commands because their next input can belong to another command. `[test: bin/test-rx]`

The default timeout is 600 seconds for each target, including exit and startup.
A timeout returns exit 124.
`--force` permits `role=hypervisor`. It never bypasses safe checks or the watcher guard.
`--dry-run` prints the plan without sending input.
`rx restart --idle` checks each live target separately and continues after a target error.
It reports hypervisors as skipped unless you use `--force`.
It exits 1 if any target fails. `[test: bin/test-rx]`

The helper reads the exact Claude session ID before it sends `/exit`.
For a direct program, it waits for the old PID and pane to exit.
It then starts a candidate with `claude --resume ID`.
It uses the session project directory from the session file.
The foreground directory can belong to a tool or subdirectory and cannot select the resume project.
Rex uses its login environment, so PATH selects the current mise version.
The command uses `env -u CLAUDE_CODE_CHILD_SESSION` so Claude can save its transcript. `[test: bin/test-rx]`

Shell restart supports Bash and Zsh with line editing.
It refuses `--noediting`, shells without a supported editor, and missing bracketed paste before `/exit`.
For a shell, the helper waits for the old Claude PID to exit and the original shell to return.
It checks terminal input modes, bracketed paste, the primary screen, and a visible shell prompt.
If these checks fail, it sends no resume text or keys.
It sends Ctrl-E, then Ctrl-U, to clear the full input line before the paste.
It clears the shell command cache, enters the session project directory, and types the exact resume command.
It unsets `CLAUDE_CODE_CHILD_SESSION` for that command.
The block, shell, window, and child links stay in place.
No new pane starts, and the helper never closes the shell during cancellation or failed resume.
The shell uses its existing PATH, which can still name an older Claude version.
Clearing the command cache does not replace that PATH with a new login environment.
Only variables already in the shell return; variables set for the first Claude command alone are not copied. `[test: bin/test-rx]`

The old record and child links stay in place until the candidate reports the same Claude session ID.
The helper then keeps the name, labels, parent, notification setting, and Rex session ownership.
It changes each child record to use the new block as its parent.
The replacement keeps the window label and starts with `fresh=True`.
The fresh period can delay waits and later restarts for up to 90 seconds.
Sends also wait while startup has no status.
A status of `working`, `done`, `blocked`, or `error` ends that grace period earlier.
The output lists both block IDs and both PIDs.
Names and old block IDs follow committed replacements, including messages queued before restart.
`rx kill` refuses a replaced block ID with `finished`. Use the name or the new block ID.
`rx rm` on a replaced block ID removes only that old record. It does not touch the replacement.
This protects the replacement from an old cleanup script. `[test: bin/test-rx]`

A restart of a direct program keeps the tab, the tab position, and the split blocks.
Before `/exit`, the helper splits a temporary holder block beside the old pane.
This holder keeps the tab open and takes the place of the old pane.
The helper splits the replacement beside the holder, then closes the holder after the commit.
A failed candidate leaves the holder for a retry. A failure before the old pane exits closes it.
The holder also exits by itself when the old record no longer holds its plan.
This covers older `rx watch` and `rx send` processes, which do not know the holder. `[test: bin/test-rx]`
If the holder is gone, the replacement opens in a new last tab. `[test: bin/test-rx]`

On Linux, the helper reads the original command before exit.
It keeps `--agent`, `--brief`, `--disable-slash-commands`, and clear `--add-dir` arguments.
It does not repeat a startup `--model` value that can replace a later model change.
It refuses `--permission-mode`, `--dangerously-skip-permissions`, and `--effort`.
The helper cannot verify exact permission or effort preservation for those launch options.
It removes old resume and session selectors and supplies the exact session ID.
It refuses an unreadable command or any launch option that it cannot preserve safely.
This includes tool limits, settings text, MCP config options, and ambiguous `--add-dir` argument groups.
Put the original prompt before `--add-dir`, or separate it with `--`, to keep directory arguments clear.
It never silently drops an unknown access or security option. `[test: bin/test-rx]`

Permission modes changed during a session can still differ after resume.
`bypassPermissions` does not return automatically, and manual mode can follow `permissions.defaultMode` from settings.
See [Claude Code session docs](https://code.claude.com/docs/en/sessions#permission-mode-on-resume).

After merge, let old `rx send --detach` processes end before the first restart.
Those processes keep old code and cannot follow replacement records.

Restart needs a watcher from this version, or no watcher.
It refuses an older or unknown watcher before it sends input.
Stop the older watcher process after you verify its PID and command.
Start the new watcher detached:

```sh
nohup rx watch >> "${XDG_STATE_HOME:-$HOME/.local/state}/hc/rx/watch.log" 2>&1 < /dev/null &
```

The helper checks protocol 3 and watcher lock ownership through Linux `/proc` files.
If it cannot check an active watcher, it refuses the restart.
Without a watcher, the helper holds its lock during restart.
It starts a watcher after it releases that lock, unless `RX_NO_WATCH=1`. `[test: bin/test-rx]`

All rx senders wait while the saved plan exists. `--force` does not bypass the plan.
A failed candidate leaves the old record and children intact for a retry.
Read the failure, then retry `rx restart NAME` to use the saved session ID.
If a shell resume returns to the verified prompt without starting Claude, the helper clears the attempt flag.
The next retry types the command again. It does not repeat a command while a new Claude process is running.
Shell errors include `resume_command` for manual recovery only after the old Claude PID ends.
A live old process loses its plan after a failed attempt.
If the helper dies, watching or sending clears its expired plan while the old process still lives.
This restores normal watching and lets a retry make new safe checks. `[test: bin/test-rx]`

Use `rx restart NAME --cancel` to remove a saved plan and close its unfinished candidate and holder.
Shell cancellation leaves the shell open.
It prints `resume_command` only after the old Claude PID ends.
Wait for its prompt before using that command manually.
After failure or cancellation, ordinary messages stay blocked while Claude is absent.
Use `rx send --raw --force NAME COMMAND` for deliberate recovery after you confirm the shell prompt.
This command cancels a failed shell plan before it sends the text.
An active restart still blocks all sends.
A successful restart removes the temporary input guard. `[test: bin/test-rx]`
Cancellation restores normal exit and orphan handling.
If the old parent has exited, normal orphan handling can close its children.
`rx kill`, `rx rm`, and orphan cleanup also cancel plans, so a later retry cannot revive an ended agent.
When children still refer to a removed record, `rx rm` keeps a finished record for orphan cleanup. `[test: bin/test-rx]`

Wait commands report an active plan as `restarting`, including when its old pane has exited.
They follow the final block and do not report that transition as a child exit. `[test: bin/test-rx]`

The helper skips Codex and other apps.
`codex resume --last` selects the newest session for the directory, which can belong to another pane.
It does not bind the resume command to the target pane's session. `[help: codex resume]`

## Wait

- `rx wait <t>` returns when the status is `idle`, `done`, `blocked`, or
  `error`, or when the program exits. With `--output X`, it returns when
  `X` appears again after the wait starts.
- `rx wait --children all` returns when no child is working.
  `--children any` returns at the next change: a child stops working, is
  `blocked` or `error`, or exits.
- A new terminal counts as working until it reports `working`, `done`,
  `blocked`, or `error`, for 90 seconds at most. This covers the startup
  `idle` of an agent before its first turn.
- `rx wait` polls each second. A turn shorter than one poll can stay
  hidden until the 90-second limit ends. `[test: bin/test-rx]`
- The default timeout is 180 seconds. A timeout is a check-in. Wait again.
- Unlike `hc wait`, a message to you does not end the wait.

## Watcher

`rx run` starts `rx watch` in the background if it does not run. One
watcher runs for each state folder. It polls every two seconds. It logs to
`.../hc/rx/watch.log`. It stops after 30 minutes with no live terminal.

- When a child becomes `blocked` or `error`, or exits, the watcher queues a
  note for the parent: `<rx from="rx" about="w-fix">...</rx>`. It sends the
  notes when the parent is ready, as `rx send` does. `--no-notify` stops
  the notes for that child.
- When a parent ends, the watcher closes each child that has no
  `--outlive-parent`.
- When the last block of a session from `--new-session` closes, `rx`
  closes the session.
- Rex closes a block when its program exits. Then the exit code is lost.
  The note says only "exited".

## Messages between agents

- To send to a Claude agent, use the Claude tool SendMessage.
- To send to Codex or pi, use `rx send`.
- A script cannot use SendMessage. It uses `rx send`.
- If SendMessage fails, use `rx send`.

SendMessage uses the Claude session name, for example `dark-motion-7d`.
Run `rx claude-session <t>` to get it. The tool reads the session file of
the process that reported the status. It fails if the terminal does not
run Claude.

A reply comes back as `<cross-session-message from="...">`. Send the reply
to the `from` name.

SendMessage puts the message in the inbox of the session. The session
reads it at its next tool round or when it is idle. A session in a
different permission mode can hold a message for its user. A
`[Cross-session delivery notice]` then arrives. Use `rx send` or tell the
user. A message to a session that ended fails. Check `rx ls` before a
resend.

The SendMessage tests in this file before the port (2026-11-11) used hc.
They do not depend on the terminal. `[unverified]` with Rex.

## Limits

- Any process of your user can type into a Rex terminal. The tag is a
  convention, not a proof of the sender.
- `rx` has no `exec`, `file`, `put`, or `--on`. For another machine, use
  `rx --host <host>` for `ls`, `get`, `read`, `send`, and `wait`. Use
  `rex -S <host>` and `rex cp` for the rest.
- `rx --host` reaches only hosts in `rex hosts`. It cannot start, stop, label,
  or press keys on another machine. The h of that machine does that.
- `rx` does not resume programs after a reboot. The rules forbid
  `--resume` for goals.

## Checks

Run `bin/test-rx`. The tests use a fake Rex and a temporary state folder.
