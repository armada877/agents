# rx-codex

`rx-codex` starts `codex` for an rx worker. It lets the worker commit in a
linked Git worktree. It gives no access to the Rex socket.

```sh
rx-codex -m <model> --add-dir <report folder> "<first prompt>"
```

## Behavior

- Run it in the worktree. It reads the Git folders of the current folder.
- In a linked worktree, it adds the permission profile `rx-worker`.
- In other folders, it adds no profile. The sandbox settings of the user apply.
- It always sets `approval_policy="never"`. The worker cannot ask to run a
  command outside the sandbox.

## Arguments

`rx-codex` accepts only these arguments. It passes them to `codex` unchanged.

| Argument | Limit |
|---|---|
| `-m`, `--model` | None |
| `-c`, `--config` | Only the keys `model`, `model_reasoning_effort`, and `notify` |
| `--add-dir` | In a linked worktree, it must not hold or be in the repository `.git` |
| One prompt | It must contain a space, so that it is not a Codex command |
| `--` and the text after it | None |

It refuses each other argument with exit code 2. A list of refused options can
miss a new Codex option that gives more access. The `notify` program runs
outside the sandbox. The caller selects it, not the worker.

## Profile

The profile extends the built-in `:workspace` profile.

| Path | Access |
|---|---|
| Git folder of the worktree | write |
| `objects`, `refs/heads`, `logs/refs/heads` of the repository | write |
| `commondir`, `gitdir`, `config.worktree` in the worktree Git folder | read |

The repository `config`, `hooks`, `info`, and `packed-refs` stay read-only.
The network stays closed. Do not open it to reach the Rex socket.

A live worker added a file and created a commit in a linked worktree.
`[test: live Codex worker, Codex 0.177.4]`

## Worker home

Every launch uses `$XDG_STATE_HOME/rx/codex-home`. Without `XDG_STATE_HOME`,
it uses `rx/codex-home` under the default local state folder. The launcher
sets `CODEX_HOME` for its Codex process. It does not change the caller's
environment or the user's Codex home.

The source home is the caller's `CODEX_HOME`, or the default Codex home.
The launcher refuses a worker home that overlaps the source home.
It creates private folders with mode `0700`. A lock protects each refresh.
It keeps existing worker sessions and history.

| Entry | Source |
|---|---|
| `auth.json`, `config.toml` | Links to the user home, even when the targets do not exist |
| `AGENTS.md`, `AGENTS.override.md`, `skills`, `hooks.json` | Links when present in the user home |
| `plugins`, `agents`, `profiles` | Links when present in the user home |
| `managed_config.toml`, `requirements.toml`, `.credentials.json` | Links when present in the user home |
| `rules/worker.rules` | A fresh copy of [rx-codex.rules](rx-codex.rules) |

The launcher never reads or copies authentication contents. It refreshes
links when the source home changes. It removes stale optional links.
It refuses ordinary files at shared link paths. It also refuses a linked
worker home or rules folder.

The rules folder holds only `worker.rules` after each refresh. The launcher
removes other files from this managed folder. It copies the rules because
Codex's loader skips symbolic links to rule files.
`[code: Codex 0.177.4, core/src/exec_policy.rs:1271]`

## Rules

The file contains no `allow` rules. Under `approval_policy="never"`, ordinary
commands already run inside the sandbox without a prompt.
`[code: Codex 0.177.4, core/src/exec_policy.rs:907]`
An explicit `allow` can run a command outside the sandbox.
`[code: Codex 0.177.4, core/src/exec_policy.rs:495]`

The file forbids direct calls to `sudo`, `curl`, `wget`, `ssh`, `scp`,
`sftp`, `gh`, and `npx`. It also forbids these direct Git and npm commands:

- `git push`, `fetch`, `pull`, `clone`, and `ls-remote`.
- `npm install`, `i`, `ci`, `add`, `update`, and `exec`.

A live worker refused `gh`, `curl`, `sudo`, `git push`, `git fetch`, and
`npm install` before execution.
`[test: live Codex worker, Codex 0.177.4]`

These prefixes do not cover every command form. The sandbox must enforce
file access and network limits. Prefix rules cannot restrict the current
folder. `[code: Codex 0.177.4, execpolicy-rules/src/rule.rs:59]`

The worker home excludes the usual user rules. Codex still loads system
rules and rules from trusted project folders. This includes trusted
`.codex/rules` folders in worktrees. Those rules can still allow execution
outside the sandbox. `[code: Codex 0.177.4, core/src/exec_policy.rs:749]`

## Shared settings

The configuration link shares settings and trust entries with the user.
Codex writes through valid configuration links when it saves changes.
This is intentional for shared trust. The launcher does not edit the
source configuration. `[code: Codex 0.177.4, core/src/config/edit.rs:826]`

Codex keys hook trust by the `hooks.json` path. The worker home gives that
file a new path. Trust the hooks once in a worker. Trust them again after
each hook change.
`[code: Codex 0.177.4, app-server/src/effective_plugin_change.rs:112]`

Codex also follows the authentication link when it saves refreshed tokens.
The tokens remain shared. `[code: Codex 0.177.4, login/src/auth/storage.rs:275]`
`[code: Codex 0.177.4, login/src/auth/storage_file.rs:10]`

Shared hooks, skills, plugins, and configuration keep their normal behavior.
These links share data; they do not isolate it. Custom relative paths in
configuration resolve from the worker home. Use absolute paths for custom
files that the launcher does not link.
`[code: Codex 0.177.4, config/src/loader/mod.rs:336]`

## Sessions and notify

Worker sessions, history, and default logs use the worker home. Ordinary
Codex launches keep their own sessions. Tools that scan only the default
Codex home will miss worker sessions. Configure those tools to inspect the
worker home. Explicit paths in user settings can override default storage.
`[code: Codex 0.177.4, utils/home-dir/src/lib.rs:13]`

`rx` reads Rex process state and terminal output. It does not scan Codex
session or history files. Its status checks need no path change.
`[code: bin/rx:259]`

`rx-codex-notify` reads the notify payload and the rx report path. It does
not scan Codex sessions. `rx-hc-codex-notify` preserves `CODEX_HOME` for both
child hooks. `[code: bin/rx-codex-notify:32]`
`[code: bin/rx-hc-codex-notify:25]`

End the worker's final message with `REPORT: <absolute report path> status=<status>`.
The `status=` field is required. Use `done`, `needs-input`, `failed`, or
`in-progress`. A live worker's REPORT reached its owner through the worker
home. `[code: bin/rx-codex-notify:25]`
`[test: live Codex worker, Codex 0.177.4]`

The legacy `hc-codex-notify` program is external. Its path handling needs a
live check if installed. A legacy hook that assumes the default Codex home
must use the inherited `CODEX_HOME` for worker sessions. `[unverified]`

## Accepted risks

- The worker can change or delete each local branch, `main` included. Git
  needs write access to the folder of a branch.
- The worker can delete or damage Git objects. `[unverified]`

## Limits

- `git commit` can print `Unable to create '.../packed-refs.lock'`. The commit
  still succeeds. `[test: codex sandbox, Codex 0.177.4]`
- Commands that write `packed-refs` or other repository files can fail.
  `[unverified]`
- The worker must not call `rx send`. It refuses to run in the sandbox. To
  report, see the Codex notify section in
  [blocked-hooks.md](blocked-hooks.md).

## Why a profile

Codex makes the Git folder of a linked worktree read-only. `--add-dir` and
`writable_roots` for the repository `.git` do not change this.
`[test: codex sandbox, Codex 0.177.4]`

`writable_roots` for the four exact folders permit a commit. They also leave
`commondir` writable. A changed `commondir` can point Git to other hooks and
settings. Only a permission profile can keep it read-only.

## Why no socket

Codex on Linux cannot permit one Unix socket. It can only permit all of them.
`[test: codex sandbox, Codex 0.177.4]` A process with the Rex socket can also
start commands outside the sandbox. `[unverified]`

## Checks

Run `bin/test-rx`.
