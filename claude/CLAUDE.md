# Personal rules for every project

## Shell commands

- Pass full, literal paths to commands that read files (`grep`, `cat`, `sed` and the like). Do not `cd` first, above all not to a variable or `$(...)`: the deny rules for secrets block a read when the folder cannot be worked out in advance.
- If a deny rule matches a file that really is a secret, stop and say so. Do not rephrase the command to get around it.
- Do not read, list or search any dot-folder in my home directory except `~/.claude`, even by name only. Tools may read their own config there; I don't. If a task seems to need one, ask me.

## Sandbox

- Bash commands run in a sandbox, except these, which run outside it with normal network and credentials (SSH keys, `gh` login): `git fetch *`, `git pull *`, `git push *`, `git ls-remote *`, `git clone *`, `git commit *`, `git worktree *`, `gh pr *`, `gh issue *`, `gh run list *`, `gh run view *`, `gh repo view *`, `rex session rename *`. Permission rules still apply to them. They still cannot write files outside the working folder: `git config --file ~/x` and `git bundle create ~/x` fail with "Operation not permitted".
- An excluded command must start with the command itself and must not be piped: `GH_PAGER=cat gh pr list` or `gh pr list | cat` runs sandboxed and loses its credentials. A `cd /literal/path &&` in front is fine. `git -c … push` does not match either, so put no options before the subcommand.
- Other git commands (status, diff, branch) work inside the sandbox. Everything else is sandboxed, including other `gh` commands (`gh api`, `gh repo create`, `gh run rerun`). If one of those fails on a sandbox restriction, give me the command to run myself.
- The list comes from `sandbox.excludedCommands` in `~/.claude/settings.json`. A machine may have more there, so check it before saying a command is blocked.

## Git worktrees

- When work in a worktree is merged or abandoned, remove the worktree and delete its branch in the same session.
- Do not leave uncommitted changes behind in a worktree. A hook removes finished worktrees at the start of each session, but it never touches one with uncommitted or unmerged work, so those pile up.
- In a worktree, `node_modules`, `.venv` and `vendor` are links to the main checkout. Do not reinstall dependencies there unless the branch changes them.
