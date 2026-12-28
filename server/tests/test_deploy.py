"""Tests of deploy.sh: a fake ssh runs the remote commands here, a fake docker
records its calls, and the verification reaches a real server in a thread."""

import json
import os
import shutil
import stat
import subprocess
import tempfile
import textwrap
import threading
import unittest

import server

SERVER_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

FAKE_SSH = """\
#!/usr/bin/env python3
# Records its arguments, then runs the remote command here with bash.
import json, os, subprocess, sys
args = sys.argv[1:]
with open(os.environ["FAKE_SSH_LOG"], "a") as log:
    log.write(json.dumps(args) + "\\n")
i = 0
while args[i].startswith("-"):
    if args[i] == "-O":
        sys.exit(0)
    i += 2
sys.exit(subprocess.call(["bash", "-c", " ".join(args[i + 1:])]))
"""

FAKE_DOCKER = """\
#!/usr/bin/env python3
# Records its arguments and folder; exits with FAKE_DOCKER_EXIT.
import json, os, sys
with open(os.environ["FAKE_DOCKER_LOG"], "a") as log:
    log.write(json.dumps({"args": sys.argv[1:], "cwd": os.getcwd()}) + "\\n")
sys.exit(int(os.environ.get("FAKE_DOCKER_EXIT", "0")))
"""


class EnvToken:
    """The server's token, read from the remote .env at each request."""

    def __get__(self, app, owner):
        try:
            with open(app.env_path) as f:
                for line in f:
                    if line.startswith("OVERLOAD_ADMIN_TOKEN="):
                        return line.strip().split("=", 1)[1]
        except FileNotFoundError:
            pass
        return ""

    def __set__(self, app, value):
        pass


class EnvApp(server.App):
    token = EnvToken()


class DeployTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.dir)
        self.home = self.path("home")
        self.repo = self.path("repo")
        self.remote = self.path("remote", "overload")
        self.bin = self.path("bin")
        for d in (self.home, self.bin, os.path.join(self.repo, "server")):
            os.makedirs(d)
        self.script("ssh", FAKE_SSH)
        self.script("docker", FAKE_DOCKER)
        for name in ("deploy.sh", "admin.py"):
            shutil.copy2(os.path.join(SERVER_DIR, name), os.path.join(self.repo, "server"))
        self.write_repo("server/compose.yaml", "services: {}\n")
        self.write_repo("server/server.py", "# the api\n")
        self.git("init", "-q", "-b", "main")
        self.commit("first")

        self.app = EnvApp(self.path("db.sqlite"), "")
        self.app.env_path = os.path.join(self.remote, "server", ".env")
        self.httpd = server.make_server(self.app, "127.0.0.1", 0)
        threading.Thread(target=self.httpd.serve_forever,
                         kwargs={"poll_interval": 0.01}, daemon=True).start()
        self.addCleanup(self.httpd.server_close)
        self.addCleanup(self.httpd.shutdown)
        self.env = {
            "PATH": self.bin + os.pathsep + os.environ["PATH"],
            "HOME": self.home,
            "OVERLOAD_ADMIN_URL": "http://127.0.0.1:%d" % self.httpd.server_address[1],
            "OVERLOAD_DEPLOY_DIR": self.remote,
            "FAKE_SSH_LOG": self.path("ssh.log"),
            "FAKE_DOCKER_LOG": self.path("docker.log"),
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@example.com",
            "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@example.com",
        }

    def path(self, *parts):
        return os.path.join(self.dir, *parts)

    def script(self, name, text):
        path = os.path.join(self.bin, name)
        with open(path, "w") as f:
            f.write(textwrap.dedent(text))
        os.chmod(path, 0o755)

    def write_repo(self, relative, text):
        with open(os.path.join(self.repo, relative), "w") as f:
            f.write(text)

    def git(self, *args):
        env = getattr(self, "env", None) or {
            "PATH": os.environ["PATH"], "HOME": self.home, "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@example.com",
            "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@example.com"}
        return subprocess.run(["git", "-C", self.repo] + list(args), env=env, check=True,
                              capture_output=True, text=True).stdout.strip()

    def commit(self, message):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", message)

    def deploy(self, *args, **env):
        result = subprocess.run(
            [os.path.join(self.repo, "server", "deploy.sh")] + list(args),
            cwd=self.repo, env=dict(self.env, **env), capture_output=True, text=True,
            timeout=60)
        return result.returncode, result.stdout + result.stderr

    def deployed(self, *args, **env):
        code, out = self.deploy(*(args or ("host",)), **env)
        self.assertEqual(code, 0, out)
        return out

    def local_token_path(self):
        return os.path.join(self.home, ".config", "overload-admin", "token")

    def write_local_token(self, token, mode=0o600):
        os.makedirs(os.path.dirname(self.local_token_path()), exist_ok=True)
        with open(self.local_token_path(), "w") as f:
            f.write(token + "\n")
        os.chmod(self.local_token_path(), mode)

    def local_token(self):
        with open(self.local_token_path()) as f:
            return f.read().strip()

    def write_remote_env(self, token):
        os.makedirs(os.path.dirname(self.app.env_path), exist_ok=True)
        with open(self.app.env_path, "w") as f:
            f.write("OVERLOAD_ADMIN_TOKEN=%s\n" % token)
        os.chmod(self.app.env_path, 0o600)

    def remote_token(self):
        return EnvToken().__get__(self.app, EnvApp)

    def mode(self, path):
        return stat.S_IMODE(os.stat(path).st_mode)

    def log(self, name):
        try:
            with open(self.path(name)) as f:
                return [json.loads(line) for line in f]
        except FileNotFoundError:
            return []


class Refusals(DeployTest):
    def test_no_target_is_refused_with_the_usage(self):
        code, out = self.deploy()
        self.assertNotEqual(code, 0)
        self.assertIn("usage", out)
        self.assertEqual(self.log("ssh.log"), [])

    def test_a_branch_other_than_main_is_refused(self):
        self.git("checkout", "-q", "-b", "feature/x")
        code, out = self.deploy("host")
        self.assertNotEqual(code, 0)
        self.assertIn("main", out)
        self.assertEqual(self.log("ssh.log"), [])

    def test_uncommitted_changes_are_refused(self):
        self.write_repo("server/server.py", "# changed\n")
        code, out = self.deploy("host")
        self.assertNotEqual(code, 0)
        self.assertIn("uncommitted", out)
        self.assertEqual(self.log("ssh.log"), [])

    def test_a_local_token_others_can_read_is_refused(self):
        self.write_local_token("tok", 0o644)
        code, out = self.deploy("host")
        self.assertNotEqual(code, 0)
        self.assertIn("chmod 600", out)
        self.assertEqual(self.log("ssh.log"), [])

    def test_a_relative_deploy_dir_is_refused(self):
        code, out = self.deploy("host", OVERLOAD_DEPLOY_DIR="opt/overload")
        self.assertNotEqual(code, 0)
        self.assertIn("OVERLOAD_DEPLOY_DIR", out)


class Token(DeployTest):
    def test_with_no_token_anywhere_one_is_made_on_both_sides(self):
        self.deployed()
        token = self.local_token()
        self.assertGreaterEqual(len(token), 32)
        self.assertEqual(self.remote_token(), token)
        self.assertEqual(self.mode(self.local_token_path()), 0o600)
        self.assertEqual(self.mode(self.app.env_path), 0o600)

    def test_the_host_token_is_copied_here(self):
        self.write_remote_env("from-the-host")
        self.deployed()
        self.assertEqual(self.local_token(), "from-the-host")
        self.assertEqual(self.mode(self.local_token_path()), 0o600)

    def test_the_local_token_is_written_to_the_host(self):
        self.write_local_token("from-here")
        self.deployed()
        self.assertEqual(self.remote_token(), "from-here")
        self.assertEqual(self.mode(self.app.env_path), 0o600)

    def test_two_tokens_that_differ_fail_the_verification(self):
        self.write_local_token("here")
        self.write_remote_env("there")
        code, out = self.deploy("host")
        self.assertNotEqual(code, 0)
        self.assertIn("token", out)
        self.assertEqual(self.local_token(), "here")
        self.assertEqual(self.remote_token(), "there")

    def test_the_token_is_never_an_argument_of_ssh(self):
        self.write_local_token("from-here-secret")
        self.deployed()
        self.assertNotIn("from-here-secret", json.dumps(self.log("ssh.log")))


class Deploy(DeployTest):
    def test_the_committed_server_folder_lands_and_compose_is_run_there(self):
        out = self.deployed()
        server_dir = os.path.join(self.remote, "server")
        with open(os.path.join(server_dir, "server.py")) as f:
            self.assertEqual(f.read(), "# the api\n")
        calls = self.log("docker.log")
        self.assertEqual(calls, [{"args": ["compose", "up", "-d", "--build"], "cwd": server_dir}])
        self.assertIn(self.git("rev-parse", "--short", "main"), out)

    def test_a_redeploy_removes_deleted_files_and_keeps_the_env(self):
        self.deployed()
        token = self.local_token()
        os.remove(os.path.join(self.repo, "server", "server.py"))
        self.write_repo("server/store.py", "# new\n")
        self.commit("second")
        self.deployed()
        self.assertEqual(sorted(os.listdir(self.remote)), ["server"])
        names = os.listdir(os.path.join(self.remote, "server"))
        self.assertNotIn("server.py", names)
        self.assertIn("store.py", names)
        self.assertEqual(self.remote_token(), token)

    def test_a_failing_compose_fails_the_deploy(self):
        code, out = self.deploy("host", FAKE_DOCKER_EXIT="1")
        self.assertNotEqual(code, 0)

    def test_every_ssh_call_goes_to_the_target(self):
        self.deployed("my-alias")
        calls = self.log("ssh.log")
        self.assertTrue(calls)
        for args in calls:
            self.assertIn("my-alias", args)


class Key(DeployTest):
    def test_without_a_key_ssh_gets_no_identity(self):
        self.deployed()
        for args in self.log("ssh.log"):
            self.assertNotIn("-i", args)

    def test_a_key_goes_to_every_ssh_call_alone(self):
        key = self.path("key")
        self.deployed(OVERLOAD_DEPLOY_KEY=key)
        calls = self.log("ssh.log")
        self.assertTrue(calls)
        for args in calls:
            self.assertEqual(args[args.index("-i") + 1], key)
            self.assertIn("IdentitiesOnly=yes", args)


if __name__ == "__main__":
    unittest.main()
