"""Tests of the project's own skills, .claude/skills/*/SKILL.md:
`python3 -m unittest discover -s tests`. Every command a skill names runs alone
and is granted by its allowed-tools, so a round asks the owner for no permission
in the turn that invoked it."""

import glob
import os
import re
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SKILLS = os.path.join(ROOT, ".claude", "skills")

# A command a skill names: a code span that starts with a program a shell runs.
PROGRAMS = ("python3", "git", "bash", "sh", "cd", "date", "printenv", "env", "test",
            "ls", "cat", "head", "tail", "grep", "find", "sed", "awk", "mkdir", "rm", "mv", "cp")
COMMAND = re.compile(r"`((?:%s) [^`]*)`" % "|".join(PROGRAMS))
# Commands a skill names only to forbid them; never granted.
FORBIDDEN = ("git merge", "git push")
PLACEHOLDER = re.compile(r"<[^<>]*>")
# What makes a command more than one plain call: a chain, a pipe,
# a redirection, a change of folder, a loop.
COMPOUND = re.compile(r";|&&|\|\||\||>|<|(?:^|\s)cd\s|(?:^|\s)(?:for|while|until)\s")


def allowed_tools(text):
    """The Bash patterns of a skill's allowed-tools, from its front matter."""
    front = text.split("\n---", 1)[0]
    line = next((l for l in front.splitlines() if l.startswith("allowed-tools:")), "")
    return re.findall(r"Bash\(([^)]*)\)", line)


def granted(command, patterns):
    for pattern in patterns:
        if pattern.endswith(":*"):
            prefix = pattern[:-2]
            if command == prefix or command.startswith(prefix + " "):
                return True
        elif command == pattern:
            return True
    return False


def problems(text):
    """What in a skill's text would ask the owner's permission."""
    patterns = allowed_tools(text)
    found = []
    for command in COMMAND.findall(text):
        if command.startswith(FORBIDDEN):
            if granted(command, patterns):
                found.append("forbidden but granted: " + command)
            continue
        program, _, args = command.partition(" ")
        if program not in ("python3", "git", "bash") and not PLACEHOLDER.sub("", args).strip():
            continue  # a line a command prints, as `date <date>`, not one to run
        plain = PLACEHOLDER.sub("x", command)
        if COMPOUND.search(plain):
            found.append("not a single command: " + command)
        elif not granted(plain, patterns):
            found.append("not granted: " + command)
    return found


class Check(unittest.TestCase):
    SKILL = ("---\nname: s\nallowed-tools: Bash(python3 a.py), Bash(git switch:*)\n---\n\n"
             "Never run `git push`.\n")

    def test_a_granted_command_passes(self):
        self.assertEqual(problems(self.SKILL + "Run `python3 a.py`, then `git switch -c <name>`.\n"), [])

    def test_a_command_no_pattern_grants_is_refused(self):
        self.assertEqual(problems(self.SKILL + "Run `git status --short`.\n"),
                         ["not granted: git status --short"])

    def test_an_exact_pattern_takes_no_argument(self):
        self.assertEqual(problems(self.SKILL + "Run `python3 a.py start`.\n"),
                         ["not granted: python3 a.py start"])

    def test_a_chain_a_pipe_a_redirection_or_a_cd_is_refused(self):
        for command in ("python3 a.py && git switch main", "python3 a.py; git switch main",
                        "python3 a.py | head", "python3 a.py >out", "cd x && python3 a.py",
                        "git switch main 2>/dev/null"):
            self.assertEqual(problems(self.SKILL + "Run `%s`.\n" % command),
                             ["not a single command: " + command], command)

    def test_a_printed_line_of_placeholders_is_no_command(self):
        self.assertEqual(problems(self.SKILL + "It prints `date <date>` and `ls <path>`.\n"), [])

    def test_a_loop_is_refused(self):
        command = "bash -c 'for n in 2 3; do git switch x-$n; done'"
        self.assertEqual(problems(self.SKILL + "Run `%s`.\n" % command),
                         ["not a single command: " + command])

    def test_a_forbidden_command_must_not_be_granted(self):
        skill = self.SKILL.replace("Bash(git switch:*)", "Bash(git push:*)")
        self.assertEqual(problems(skill), ["forbidden but granted: git push"])


class ProjectSkills(unittest.TestCase):
    def test_every_command_of_a_project_skill_is_single_and_granted(self):
        skills = sorted(glob.glob(os.path.join(SKILLS, "*", "SKILL.md")))
        self.assertTrue(skills)
        for skill in skills:
            with open(skill) as f:
                self.assertEqual(problems(f.read()), [], os.path.relpath(skill, ROOT))


if __name__ == "__main__":
    unittest.main()
