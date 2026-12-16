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

An `allow` rule in `~/.codex/rules` can still run a matching command outside
the sandbox. `[code: Codex 0.177.4, core/src/tools/sandboxing.rs]`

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
