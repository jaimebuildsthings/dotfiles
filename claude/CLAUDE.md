# Personal rules for every project

## Shell commands

- Pass full, literal paths to commands that read files (`grep`, `cat`, `sed` and the like). Do not `cd` first, above all not to a variable or `$(...)`: the deny rules for secrets block a read when the folder cannot be worked out in advance.
- If a deny rule matches a file that really is a secret, stop and say so. Do not rephrase the command to get around it.

## Git worktrees

- When work in a worktree is merged or abandoned, remove the worktree and delete its branch in the same session.
- Do not leave uncommitted changes behind in a worktree. A hook removes finished worktrees at the start of each session, but it never touches one with uncommitted or unmerged work, so those pile up.
- In a worktree, `node_modules`, `.venv` and `vendor` are links to the main checkout. Do not reinstall dependencies there unless the branch changes them.
