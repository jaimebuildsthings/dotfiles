#!/bin/sh
# Claude Code status line:
#   ◆ model effort │ folder  branch ● │ ████░░░░░░ 34% │ $1.23 │ +120 -30 │ 5h 42%
# Parts with nothing to show are left out. Colour only, no icon fonts needed.
# Pure POSIX sh + sed/grep/git, so it works before jq or Homebrew exist.
input=$(cat | tr -d '\n')

# First string value for a key.
str() { printf '%s' "$input" | sed -n "s/.*\"$1\" *: *\"\\([^\"]*\\)\".*/\\1/p" | head -1; }
# First number for a key anywhere in the input.
num() { printf '%s' "$input" | grep -o "\"$1\" *: *[0-9.][0-9.]*" | head -1 | sed 's/.*: *//'; }
# First number for a key inside a named object ($1 = object, $2 = key).
num_in() {
  case "$input" in
    *"\"$1\""*) printf '%s' "$input" | sed "s/.*\"$1\" *://" | grep -o "\"$2\" *: *[0-9.][0-9.]*" | head -1 | sed 's/.*: *//' ;;
  esac
}
# First string for a key inside a named object.
str_in() {
  case "$input" in
    *"\"$1\""*) printf '%s' "$input" | sed "s/.*\"$1\" *://" | sed -n "s/^[^}]*\"$2\" *: *\"\\([^\"]*\\)\".*/\\1/p" | head -1 ;;
  esac
}

esc=$(printf '\033')
reset="${esc}[0m"
dim="${esc}[2m"
bold="${esc}[1m"
orange="${esc}[38;5;208m"
cyan="${esc}[38;5;81m"
purple="${esc}[38;5;141m"
green="${esc}[38;5;114m"
yellow="${esc}[38;5;221m"
red="${esc}[38;5;203m"
grey="${esc}[38;5;244m"

# Green below 50, yellow below 80, red from 80.
heat() {
  if [ "$1" -ge 80 ]; then printf '%s' "$red"
  elif [ "$1" -ge 50 ]; then printf '%s' "$yellow"
  else printf '%s' "$green"; fi
}

out=""
add() { [ -n "$out" ] && out="$out ${dim}│${reset} $1" || out="$1"; }

# Model and effort
model=$(str display_name)
effort=$(str_in effort level)
if [ -n "$model" ]; then
  seg="${orange}◆ ${bold}${model}${reset}"
  [ -n "$effort" ] && seg="$seg ${grey}${effort}${reset}"
  add "$seg"
fi

# Folder and git branch
dir=$(str current_dir)
[ -z "$dir" ] && dir=$(str cwd)
if [ -n "$dir" ]; then
  case "$dir" in
    "$HOME") name="~" ;;
    *) name=${dir##*/}; [ -z "$name" ] && name="/" ;;
  esac
  seg="${cyan}${bold}${name}${reset}"
  if [ -d "$dir" ]; then
    st=$(git -C "$dir" --no-optional-locks status --porcelain -b 2>/dev/null)
    if [ -n "$st" ]; then
      branch=$(printf '%s\n' "$st" | sed -n '1s/^## //p' | sed 's/\.\.\..*//; s/^No commits yet on //; s/^HEAD (no branch)$/detached/')
      if [ -n "$branch" ]; then
        seg="$seg ${purple}${branch}${reset}"
        [ "$(printf '%s\n' "$st" | wc -l)" -gt 1 ] && seg="$seg ${yellow}●${reset}"
      fi
    fi
  fi
  add "$seg"
fi

# Context window: a 10-cell bar that goes green, yellow, red as it fills
pct=$(num_in context_window used_percentage)
if [ -n "$pct" ]; then
  pct=$(printf '%.0f' "$pct")
  filled=$(( (pct + 5) / 10 ))
  [ "$filled" -gt 10 ] && filled=10
  bar=""; i=0
  while [ "$i" -lt 10 ]; do
    [ "$i" -lt "$filled" ] && bar="${bar}█" || bar="${bar}░"
    i=$((i + 1))
  done
  add "$(heat "$pct")${bar} ${pct}%${reset}"
fi

# Session cost
cost=$(num total_cost_usd)
if [ -n "$cost" ] && [ "$(printf '%.2f' "$cost")" != "0.00" ]; then
  add "${green}\$$(printf '%.2f' "$cost")${reset}"
fi

# Lines added and removed this session
added=$(num total_lines_added)
removed=$(num total_lines_removed)
if [ "${added:-0}" != "0" ] || [ "${removed:-0}" != "0" ]; then
  add "${green}+${added:-0}${reset} ${red}-${removed:-0}${reset}"
fi

# Five-hour usage limit, when the plan reports one
limit=$(num_in five_hour used_percentage)
if [ -n "$limit" ]; then
  limit=$(printf '%.0f' "$limit")
  add "${grey}5h${reset} $(heat "$limit")${limit}%${reset}"
fi

printf '%s' "$out"
