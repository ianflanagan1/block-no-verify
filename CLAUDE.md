# block-no-verify

Claude Code hooks and a git wrapper that stop Claude skipping git's hooks. They run from this checkout in every session, through `~/.claude/settings.json`, so a broken commit here reaches every session at once.

`scripts/skips-hooks.sh` holds the one decision both the hook and `bin/git` apply; change what is blocked there, never in either of them. Everything `bin/git` runs before it execs the real git must be a bash builtin, and work in bash 3.2, since it runs on whatever PATH and bash a command has. The tests run through `task test:unit`, which passes the repository root as `ROOT`.

## Checks

The git pre-commit hook, `.githooks/pre-commit`, which `task setup` turns on, runs `task pre-commit`. That task refuses to run while the working tree has unstaged changes or untracked files, so commit with `git add -A && git commit -m "…"`. No Claude Code hook checks this project: static-checks leaves alone a project with a `pre-commit` task.

Run each as `devbox run -- task <name>`:

| Task | Runs |
|---|---|
| `fix`, `fix:check` | Nothing: the scripts are formatted by hand |
| `lint` | Nothing: the project has no rules of its own yet |
| `analyze` | ShellCheck on `scripts/*.sh` and `bin/git` and, as `sh`, the tests in `tests/` |
| `test:unit` | The shunit2 tests, or just the test files given after `--` |
| `test:all` (alias `test`) | `test:unit`; there are no other tests |
| `pre-commit` | Refuses unless everything is staged, then `fix`, `lint`, `analyze`, `test:unit`, then `git add -A`; the hook and `task agent:land` run it |
| `check` | `fix:check`, `lint`, `analyze`, `test:all`; for CI |

Parallel agent sessions each work in a slot of the agent worktree pool (`task agent:start`; see `~/projects/agent-worktrees/README.md`), configured by `.agent-worktrees.toml`. A slot is at `~/agent-worktrees/claude/block-no-verify/slot-NN`, so a path to anything outside the repository must not be relative.

@~/projects/agent-worktrees/AGENT.md
