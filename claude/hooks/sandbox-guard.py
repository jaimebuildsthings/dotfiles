#!/usr/bin/python3
"""Claude Code PreToolUse hook (Bash): catch excluded commands that would be sandboxed.

Commands in sandbox.excludedCommands run outside the sandbox, but only when the
whole command line has a shape Claude Code accepts. Otherwise it is sandboxed
without a word and fails later for lack of credentials. This denies such a call
first and tells Claude how to write it.

The shapes were found by trying them (December 2026). Runs outside the sandbox:
  - excluded commands only, joined by &&, ||, ; or newlines
  - `cd /literal/path &&` in front, unquoted, when the shell is already in that folder
  - 2>&1, multi-line quoted arguments, quoted | ; & > <
Falls back into the sandbox:
  - a pipe, &, subshell, heredoc, or any redirect but 2>&1
  - a backtick or $( anywhere, even inside single quotes
  - VAR=x in front, options before the subcommand, any other command alongside
  - a `cd` in front that moves the shell to another folder

Only patterns in ~/.claude/settings.json are enforced. Project settings can only
make more commands acceptable, so a broad `git *` there does not block
`git log | head`. Anything this cannot parse is let through.
"""

import fnmatch
import json
import os
import re
import sys

KEYWORDS = {"if", "then", "elif", "else", "while", "until", "do", "!", "{", "time"}
WRAPPERS = {"command", "env", "exec", "nohup"}
LITERAL_CD = re.compile(r"\s*cd /[^\s'\"\\$`~*?;&|<>()]* *&&")
ASSIGNMENT = re.compile(r"[A-Za-z_]\w*\+?=")
# Options that come before the subcommand and take a separate value
VALUE_OPTIONS = {
    "git": {"-C", "-c", "--git-dir", "--work-tree", "--namespace"},
    "gh": {"-R", "--repo"},
}


class Unparsable(Exception):
    pass


class Scanner:
    """Splits a command line into simple commands and notes the shell syntax used."""

    def __init__(self, text):
        self.text = text
        self.pos = 0
        self.commands = []  # (words, operator that follows), in order
        self.syntax = set()
        self.heredocs = []

    def scan(self, closer=None):
        words, word = [], None

        def end_word():
            nonlocal word
            if word is not None:
                words.append(word)
                word = None

        def end_command(operator):
            nonlocal words
            end_word()
            if words:
                self.commands.append((words, operator))
            words = []

        text = self.text
        while self.pos < len(text):
            char = text[self.pos]
            rest = text[self.pos:self.pos + 3]
            if closer and char == closer:
                end_command("")
                self.pos += 1
                return
            if char == "\\":
                if rest[1:2] != "\n":
                    word = (word or "") + rest[1:2]
                self.pos += 2
            elif char == "'":
                end = text.find("'", self.pos + 1)
                if end < 0:
                    raise Unparsable
                word = (word or "") + text[self.pos + 1:end]
                self.pos = end + 1
            elif char == '"':
                word = (word or "") + self.double_quoted()
            elif rest.startswith("$("):
                word = (word or "") + self.substitution()
            elif char == "`":
                word = (word or "") + self.backticks()
            elif char == "#" and word is None:
                end = text.find("\n", self.pos)
                self.pos = len(text) if end < 0 else end
            elif char == "\n":
                end_command("\n")
                self.pos += 1
                self.skip_heredocs()
            elif char in " \t":
                end_word()
                self.pos += 1
            elif rest[:2] in ("&&", "||", ";;"):
                end_command(rest[:2])
                self.pos += 2
            elif char in "<>" or rest[:2] == "&>":
                if word is not None and word.isdigit():
                    word = None  # the 2 in 2>&1
                end_word()
                self.redirect()
            elif char in "|&;":
                if char != ";":
                    self.syntax.add("pipe" if char == "|" else "background")
                end_command(char)
                self.pos += 2 if rest[:2] == "|&" else 1
            elif char == "(":
                self.syntax.add("subshell")
                end_command("(")
                self.pos += 1
                self.scan(")")
            elif char == ")":
                # Function definitions and case patterns end up here too
                end_command(")")
                self.pos += 1
            else:
                word = (word or "") + char
                self.pos += 1
        if closer:
            raise Unparsable
        end_command("")

    def double_quoted(self):
        self.pos += 1
        out = ""
        while self.pos < len(self.text):
            char = self.text[self.pos]
            if char == '"':
                self.pos += 1
                return out
            if char == "\\":
                out += self.text[self.pos + 1:self.pos + 2]
                self.pos += 2
            elif self.text.startswith("$(", self.pos):
                out += self.substitution()
            elif char == "`":
                out += self.backticks()
            else:
                out += char
                self.pos += 1
        raise Unparsable

    def substitution(self):
        start = self.pos
        if self.text.startswith("$((", start):
            end = self.text.find("))", start)
            if end < 0:
                raise Unparsable
            self.pos = end + 2
        else:
            self.pos += 2
            self.scan(")")
        return self.text[start:self.pos]

    def backticks(self):
        start = self.pos
        match = re.compile(r"`(?:\\.|[^`\\])*`", re.S).match(self.text, start)
        if not match:
            raise Unparsable
        self.pos = match.end()
        inner = Scanner(match.group()[1:-1])
        inner.scan()
        self.commands.extend(inner.commands)
        return match.group()

    def redirect(self):
        text = self.text
        heredoc = re.compile(r"<<(-?)[ \t]*(?:'([^'\n]+)'|\"([^\"\n]+)\"|\\?([\w.-]+))")
        match = heredoc.match(text, self.pos)
        if match and not text.startswith("<<<", self.pos):
            self.syntax.add("heredoc")
            self.heredocs.append((match[2] or match[3] or match[4], bool(match[1])))
            self.pos = match.end()
            return
        if text.startswith(">&1", self.pos):
            self.pos += 3
            return
        self.syntax.add("redirect")
        self.pos = re.compile(r"&?[<>]+[&|]?[ \t]*").match(text, self.pos).end()
        if text.startswith("(", self.pos):  # process substitution: <(...)
            self.pos += 1
            self.scan(")")
            return
        # Leave a quoted target for the main loop: a stray extra word is harmless
        self.pos = re.compile(r"[^\s;|&()<>'\"`$]*").match(text, self.pos).end()

    def skip_heredocs(self):
        for delimiter, strip_tabs in self.heredocs:
            while self.pos < len(self.text):
                end = self.text.find("\n", self.pos)
                end = len(self.text) if end < 0 else end
                line = self.text[self.pos:end]
                self.pos = min(end + 1, len(self.text))
                if (line.lstrip("\t") if strip_tabs else line) == delimiter:
                    break
        self.heredocs = []


def matches(words, patterns):
    line = " ".join(words)
    for pattern in patterns:
        prefix = re.sub(r"(:| )\*$", "", pattern)
        if prefix != pattern and "*" not in prefix:
            if line == prefix or line.startswith(prefix + " "):
                return True
        elif fnmatch.fnmatchcase(line, pattern):
            return True
    return False


def core(words):
    """The command without what is in front of it, and what that was."""
    words, found = list(words), set()
    while words and words[0] in KEYWORDS:
        words.pop(0)
        found.add("keyword")
    while words and (ASSIGNMENT.match(words[0]) or words[0] in WRAPPERS):
        words.pop(0)
        found.add("prefix")
    if words and words[0] in VALUE_OPTIONS:
        takes_value = VALUE_OPTIONS[words[0]]
        while len(words) > 1 and words[1].startswith("-"):
            option = words.pop(1)
            found.add("options")
            if option in takes_value and len(words) > 1:
                words.pop(1)
    return words, found


def load_patterns(project):
    """Patterns to enforce, all patterns, and whether the sandbox is on."""
    own, every, enabled = [], [], False
    files = [os.path.expanduser("~/.claude/settings.json")]
    files += [os.path.join(project, ".claude", name)
              for name in ("settings.json", "settings.local.json")]
    for number, path in enumerate(files):
        try:
            with open(path) as handle:
                sandbox = json.load(handle).get("sandbox", {})
        except (OSError, ValueError):
            continue
        enabled = sandbox.get("enabled", enabled)
        every += sandbox.get("excludedCommands", [])
        if number == 0:
            own = list(every)
    return own, every, enabled


FIXES = {
    "pipe": "Remove the pipe: read the full output, or use the command's own filters (gh: --json, --jq, --limit).",
    "redirect": "Remove the redirect (only 2>&1 is allowed): the output comes back in the tool result.",
    "heredoc": "No heredocs: give a commit message as `git commit -m \"subject\" -m \"body\"` (one -m per paragraph), or write the text to a file with the Write tool in a separate call and pass it with `git commit -F <file>` or `gh pr create --body-file <file>`.",
    "substitution": "No backticks or $( anywhere, even quoted or escaped: give a commit message as `git commit -m \"subject\" -m \"body\"`, or put long text in a file with the Write tool and pass it with `git commit -F <file>` or `gh ... --body-file <file>`; for a computed value, run that command first and paste the result.",
    "background": "Remove the &: use the Bash tool's run_in_background instead.",
    "subshell": "Remove the parentheses.",
    "keyword": "Run it on its own, not inside if/for/while or after ! or time.",
    "prefix": "Remove the variable assignment or wrapper in front: the call must start with the command itself.",
    "options": "Put no options between the command and its subcommand: instead of `git -C <path>`, run `cd <path>` in a Bash call of its own first, then the git command; put gh's -R after the subcommand.",
    "cd": "Only `cd /literal/path &&` may come first: an absolute path without quotes, ~ or variables, joined by &&. Or run the cd in a separate call before this one.",
    "move": "The shell is in {cwd}, and a `cd` in front that moves it elsewhere puts the whole call in the sandbox. Run `cd {target}` in a Bash call of its own first, then this command without the cd. If the next call still starts in {cwd}, give the user the command to run.",
    "other": "Run it in a Bash call of its own: every command in the call must be an excluded one. Stage files with `git add` in the call before `git commit`.",
}


def same_folder(path, cwd):
    """Whether path is the folder cwd, or None when that cannot be told."""
    if not cwd:
        return None
    return os.path.realpath(path) == os.path.realpath(cwd)


def check(command, own, every, cwd=None):
    """The excluded command that would be sandboxed and why, or None."""
    scanner = Scanner(command)
    scanner.scan()
    target, problems, moved_to = None, set(scanner.syntax), None
    if "`" in command or "$(" in command:
        problems.add("substitution")

    for number, (words, _) in enumerate(scanner.commands):
        bare, found = core(words)
        if matches(bare, own):
            target = target or " ".join(bare[:3])
            if not matches(words, every):
                problems |= found
        elif matches(words, every):
            continue
        elif number == 0 and words[0] == "cd" and len(words) == 2:
            if not LITERAL_CD.match(command):
                problems.add("cd")
            elif same_folder(words[1], cwd) is False:
                problems.add("move")
                moved_to = words[1]
        else:
            problems.add("other")
    # The parts of a pipe or loop are "other" commands too; one reason is enough
    if problems & {"pipe", "keyword", "substitution"}:
        problems.discard("other")
    return (target, problems, moved_to) if target and problems else None


def main():
    data = json.load(sys.stdin)
    command = data.get("tool_input", {}).get("command", "")
    project = os.environ.get("CLAUDE_PROJECT_DIR") or data.get("cwd") or "."
    own, every, enabled = load_patterns(project)
    if not (enabled and own and command):
        return
    cwd = data.get("cwd")
    result = check(command, own, every, cwd)
    if not result:
        return
    target, problems, moved_to = result
    reason = (
        f"Not run: `{target}` is meant to run outside the sandbox, but written this way "
        "it would run inside it, without credentials. Rewrite it:\n"
        + "\n".join(f"- {text}".replace("{cwd}", str(cwd)).replace("{target}", str(moved_to))
                    for key, text in FIXES.items() if key in problems)
    )
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "deny",
        "permissionDecisionReason": reason,
    }}))


if __name__ == "__main__":
    try:
        main()
    except Exception:  # never stand in the way because of a bug in here
        pass
