# Personal rules for every project

## Git worktrees

- When work in a worktree is merged or abandoned, remove the worktree and delete its branch in the same session.
- Do not leave uncommitted changes behind in a worktree. A hook removes finished worktrees at the start of each session, but it never touches one with uncommitted or unmerged work, so those pile up.
- In a worktree, `node_modules`, `.venv` and `vendor` are links to the main checkout. Do not reinstall dependencies there unless the branch changes them.
