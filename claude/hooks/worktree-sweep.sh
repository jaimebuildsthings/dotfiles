#!/bin/sh
# Claude Code SessionStart hook: clean up finished worktrees.
#
# Claude Code creates worktrees in <repo>/.claude/worktrees/<name>/ on a branch
# named worktree-<name>. At the start of each session this removes every one of
# them that is finished, and deletes its branch. "Finished" means all of:
#   - no uncommitted or untracked changes
#   - no commits that exist only on that worktree's branch
#   - not locked, and not the worktree this session is running in
#   - untouched for WORKTREE_SWEEP_MIN_AGE_MINUTES (default one day), so a
#     worktree another session has just opened is left alone
#
# Anything with unfinished work is never removed. It is listed on stdout, which
# Claude Code adds to the session's context, so leftovers stay visible.

MIN_AGE=${WORKTREE_SWEEP_MIN_AGE_MINUTES:-1440}

input=$(cat | tr -d '\n')
cwd=$(printf '%s' "$input" | sed -n 's/.*"cwd" *: *"\([^"]*\)".*/\1/p' | head -1)
[ -n "$cwd" ] && [ -d "$cwd" ] || cwd=$PWD

here=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null) || exit 0
list=$(git -C "$cwd" worktree list --porcelain 2>/dev/null) || exit 0
main=$(printf '%s\n' "$list" | sed -n '1s/^worktree //p')
[ -n "$main" ] || exit 0
base="$main/.claude/worktrees/"

removed=""
kept=""

# True when the worktree has changes. Untracked symlinks do not count: those are
# the dependency folders Claude Code links in from the main checkout
# (worktree.symlinkDirectories), which a "node_modules/" ignore rule misses.
is_dirty() {
  git -C "$path" --no-optional-locks status --porcelain 2>/dev/null | {
    while IFS= read -r entry; do
      case "$entry" in
        "?? "*)
          file=${entry#"?? "}
          [ -L "$path/${file%/}" ] && continue
          ;;
      esac
      exit 0
    done
    exit 1
  }
}

# Decide what to do with one worktree, described by the variables below.
consider() {
  [ -n "$path" ] || return 0
  case "$path" in "$base"*) ;; *) return 0 ;; esac
  [ "$path" = "$here" ] && return 0
  name=${path#"$base"}
  [ -d "$path" ] || return 0

  if [ -n "$locked" ]; then
    kept="$kept
  $name: locked"
    return 0
  fi
  # Checked first, and read-only below, so that looking does not count as activity.
  admin=$(git -C "$path" rev-parse --absolute-git-dir 2>/dev/null)
  recent=""
  if [ "$MIN_AGE" -gt 0 ] && [ -n "$(find "$path" ${admin:+"$admin"} -maxdepth 1 -mmin -"$MIN_AGE" 2>/dev/null | head -1)" ]; then
    recent=1
  fi
  if is_dirty; then
    kept="$kept
  $name: uncommitted changes"
    return 0
  fi
  # Commits reachable from this worktree and from no other branch, tag or remote.
  # (Not --all: that also counts every worktree's own HEAD, which hides them.)
  if [ -n "$branch" ]; then
    unique=$(git -C "$main" rev-list --count "$head" --not --exclude="$branch" --branches --tags --remotes 2>/dev/null)
  else
    unique=$(git -C "$main" rev-list --count "$head" --not --branches --tags --remotes 2>/dev/null)
  fi
  if [ "${unique:-1}" != "0" ]; then
    kept="$kept
  $name: $unique commit(s) not merged or pushed anywhere else"
    return 0
  fi
  [ -n "$recent" ] && return 0

  # --force only gets past the linked dependency folders; everything else was
  # checked above.
  if git -C "$main" worktree remove --force "$path" >/dev/null 2>&1; then
    removed="$removed $name"
    # Only delete branches Claude Code named itself.
    case "$branch" in
      worktree-*) git -C "$main" branch -D "$branch" >/dev/null 2>&1 ;;
    esac
  fi
}

path=""; head=""; branch=""; locked=""
# The trailing blank line makes sure the last worktree is handled too.
while IFS= read -r line; do
  case "$line" in
    "worktree "*) path=${line#worktree } ;;
    "HEAD "*) head=${line#HEAD } ;;
    "branch refs/heads/"*) branch=${line#branch refs/heads/} ;;
    locked*) locked=1 ;;
    "") consider; path=""; head=""; branch=""; locked="" ;;
  esac
done <<EOF
$list

EOF

git -C "$main" worktree prune >/dev/null 2>&1

[ -n "$removed" ] && echo "Worktree cleanup removed finished worktrees:$removed"
[ -n "$kept" ] && echo "Worktrees in .claude/worktrees with unfinished work (not removed):$kept"
exit 0
