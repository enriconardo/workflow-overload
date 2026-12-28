"""Whether a Bash command runs `git commit` or `git merge` itself, for guard.sh.

Reads the shell's text as far as the question needs: quotes, comments,
separators, substitutions and heredocs. A quoted word, a comment or a
heredoc's body is text, unless a shell runs it (`bash -c`, `eval`, a heredoc
fed to a shell). It stops a habit, not someone who hides the command.
"""
import re

SHELLS = {"bash", "sh", "dash", "zsh", "ksh"}
# Words after which a command still starts.
PREFIXES = {"!", "{", "if", "then", "elif", "else", "while", "until", "do", "time",
            "command", "exec", "env", "nohup"}
# The options of a prefix and of a shell whose value is the next word.
PREFIX_VALUED = {"-u", "--unset", "-C", "--chdir", "-a"}
SHELL_VALUED = re.compile(r"^(?:[-+][a-zA-Z]*[oO]|--rcfile|--init-file)$")
GIT_VALUED = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path", "--config-env"}
ASSIGNMENT = re.compile(r"^\w+\+?=")
ANSI_QUOTED = re.compile(r"\$'((?:\\.|[^'\\])*)(?:'|\Z)", re.S)
HEREDOC = re.compile(r"<<(-?)[ \t]*((?:'[^'\n]*'|\"[^\"\n]*\"|\\.|[^\s'\"\\;&|()<>])+)")
REDIRECT = re.compile(r"(?:<<<|&>>?|[<>]&|>>|>\||<>|[<>])[ \t]*")


class Parser:
    """Collects the simple commands of `text`, each a list of unquoted words."""

    def __init__(self, text):
        self.text = text
        self.pipelines = []  # (commands, heredoc bodies)
        self.nested = []     # the text of each substitution in backquotes

    def parse(self, i=0, inside=False):
        """Reads from `i` to the end, or to the `)` of a substitution; returns the index after it."""
        text = self.text
        commands, bodies, pending = [[]], [], []
        self.pipelines.append((commands, bodies))
        word = None      # the word being read, None between words
        target = ""      # the redirection whose operand that word is

        def add(part):
            nonlocal word
            word = [] if word is None else word
            word.append(part)

        def end_word():
            nonlocal word, target
            if word is not None and not target:
                commands[-1].append("".join(word))
            elif word is not None:
                if target == "<<<":
                    bodies.append("".join(word))
                target = ""
            word = None

        while i < len(text):
            c = text[i]
            if c == "\\":
                if text[i + 1:i + 2] != "\n":
                    add(text[i + 1:i + 2])
                i += 2
            elif text.startswith("$'", i):
                quoted = ANSI_QUOTED.match(text, i)
                add(re.sub(r"\\(.)", lambda m: {"n": "\n", "t": "\t"}.get(m.group(1), m.group(1)),
                           quoted.group(1), flags=re.S))
                i = quoted.end()
            elif c == "'":
                end = text.find("'", i + 1)
                end = len(text) if end < 0 else end
                add(text[i + 1:end])
                i = end + 1
            elif c == '"':
                part, i = self.double_quoted(i + 1)
                add(part)
            elif text.startswith("$(", i) or c == "`":
                i = self.substitution(i)
                add("$")
            elif c == "#" and word is None:
                end = text.find("\n", i)
                i = len(text) if end < 0 else end
            elif c in " \t":
                end_word()
                i += 1
            elif c in "<>" or text.startswith("&>", i):
                if word is not None and "".join(word).isdigit():
                    word = None
                end_word()
                heredoc = HEREDOC.match(text, i) if not text.startswith("<<<", i) else None
                if heredoc:
                    delimiter = re.sub(r"\\(.)|['\"]", r"\1", heredoc.group(2))
                    pending.append((delimiter, heredoc.group(1) == "-", bodies))
                    i = heredoc.end()
                elif text[i + 1:i + 2] == "(":
                    i = self.parse(i + 2, True)
                    word = ["$"]
                else:
                    redirect = REDIRECT.match(text, i)
                    target = redirect.group().strip()
                    i = redirect.end()
            elif c in ";&|()\n":
                end_word()
                target = ""
                i += 1
                if c == "\n":
                    for delimiter, tabs, into in pending:
                        body, i = self.heredoc_body(i, delimiter, tabs)
                        into.append(body)
                    pending = []
                if c == ")" and inside:
                    return i
                if c == "(" and text.startswith("(", i):
                    end = text.find("))", i)
                    i = end + 2 if end >= 0 else i
                if c == "|" and not text.startswith("|", i):
                    i += text.startswith("&", i)
                    commands.append([])
                else:
                    commands, bodies = [[]], []
                    self.pipelines.append((commands, bodies))
            else:
                add(c)
                i += 1
        end_word()
        return i

    def double_quoted(self, i):
        text, part = self.text, []
        while i < len(text) and text[i] != '"':
            if text[i] == "\\":
                part.append(text[i + 1:i + 2].strip("\n"))
                i += 2
            elif text.startswith("$(", i) or text[i] == "`":
                i = self.substitution(i)
                part.append("$")
            else:
                part.append(text[i])
                i += 1
        return "".join(part), i + 1

    def substitution(self, i):
        text = self.text
        if text.startswith("$((", i) and text.find("))", i) >= 0:
            return text.find("))", i) + 2
        if text[i] == "$":
            return self.parse(i + 2, True)
        end = text.find("`", i + 1)
        end = len(text) if end < 0 else end
        self.nested.append(text[i + 1:end])
        return end + 1

    def heredoc_body(self, i, delimiter, tabs):
        text, start = self.text, i
        while i < len(text):
            end = text.find("\n", i)
            end = len(text) if end < 0 else end
            line = text[i:end]
            if (line.lstrip("\t") if tabs else line) == delimiter:
                return text[start:i], end + 1
            i = end + 1
        return text[start:], len(text)


def command_words(words):
    """The words from the command's name on, without assignments and prefixes."""
    i, prefixed = 0, False
    while i < len(words):
        if words[i] in PREFIXES:
            prefixed = True
        elif prefixed and words[i].startswith("-"):
            i += words[i] in PREFIX_VALUED
        elif not ASSIGNMENT.match(words[i]):
            break
        i += 1
    return words[i:]


def git_subcommand(args):
    i = 0
    while i < len(args) and args[i].startswith("-"):
        i += 2 if args[i] in GIT_VALUED else 1
    return args[i] if i < len(args) else ""


def shell_text(args):
    """(the text of `-c`, or None; whether the shell reads its commands from stdin)."""
    i, text, stdin = 0, False, False
    while i < len(args) and args[i][:1] in ("-", "+"):
        if re.match(r"^-[a-zA-Z]+$", args[i]):
            text = text or "c" in args[i]
            stdin = stdin or "s" in args[i]
        i += 2 if SHELL_VALUED.match(args[i]) else 1
    if text:
        return (args[i] if i < len(args) else None), False
    return None, stdin or i >= len(args)


def runs_commit_or_merge(text):
    parser = Parser(text)
    parser.parse()
    run = list(parser.nested)
    for commands, bodies in parser.pipelines:
        for words in map(command_words, commands):
            if not words:
                continue
            name, args = words[0].rsplit("/", 1)[-1], words[1:]
            if name == "git" and git_subcommand(args) in ("commit", "merge"):
                return True
            if name == "eval":
                run.append(" ".join(args))
            elif name in SHELLS:
                given, stdin = shell_text(args)
                if given:
                    run.append(given)
                if stdin:
                    run += bodies
    return any(runs_commit_or_merge(one) for one in run)
