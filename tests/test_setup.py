"""End to end in a throwaway $HOME: python3 -m unittest discover -s tests

setup.sh --local really runs here, with ../rz-tmux-zengarden. TMUX_TMPDIR points into the throwaway folder, so the
running tmux of the user is out of reach."""

import os
import pty
import re
import select
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
OWN = "# my own line, first\nexport MINE=1\n"
OWN_LAST = "\nalias mine='echo mine'\n"
MAC = os.uname().sysname == "Darwin"
SHELLS = ["zsh"] if MAC else [s for s in ("bash", "zsh") if shutil.which(s)]     # the Mac's own bash is from 2007


def old_rc(shell, home):
    """An RC file as the version before left it, with the user's own lines around the blocks."""
    env = {**os.environ, "HOME": str(home), "CURRENT_SHELL": shell, "ZSH_AUTOSUGGEST_SOURCE": ""}
    text = subprocess.run(["bash", "-c", f". {REPO}/lib/rc.sh; legacy_blocks"], env=env, capture_output=True, text=True, check=True).stdout
    blocks = [b.strip("\n") for b in re.split(r"^%%$", text, flags=re.M) if b.strip() and "# none" not in b]
    assert len(blocks) == 7
    return OWN + "".join(f"\n{b}\n" for b in blocks) + OWN_LAST


class Home(unittest.TestCase):
    def setUp(self):
        self.home = Path(tempfile.mkdtemp(prefix="tz-", dir="/tmp"))
        self.addCleanup(shutil.rmtree, self.home, True)
        self.addCleanup(lambda: subprocess.run(["tmux", "kill-server"], env=self.env(), capture_output=True))

    def env(self, shell="bash", **more):
        keep = {k: v for k, v in os.environ.items() if k in ("PATH", "LANG", "USER", "LOGNAME")}
        path = keep["PATH"] + f":{Path.home()}/.local/bin"
        return {**keep, "PATH": path, "HOME": str(self.home), "SHELL": shutil.which(shell) or "/bin/bash", "TMUX_TMPDIR": str(self.home),
                "TERM": "xterm-256color", "HISTFILE": str(self.home / ".history"), **more}

    def setup_sh(self, *args, shell="bash"):
        done = subprocess.run(["bash", str(REPO / "setup.sh"), "--headless", "--local", *args], env=self.env(shell), stdin=subprocess.DEVNULL,
                              capture_output=True, text=True, timeout=600)
        self.assertEqual(done.returncode, 0, done.stdout[-3000:] + done.stderr[-3000:])
        return done.stdout

    def talk(self, shell, *lines, wait=1.0, **env):
        """What an interactive shell on a terminal prints for these lines."""
        pid, fd = pty.fork()
        if pid == 0:
            os.execvpe(shell, [shell, "-i"], self.env(shell, **env))
        out = b""

        def read(seconds):
            nonlocal out
            end = time.time() + seconds
            while (left := end - time.time()) > 0:
                if select.select([fd], [], [], left)[0]:
                    try:
                        out += os.read(fd, 65536)
                    except OSError:
                        return
        for _ in range(20):                  # until it answers: prompts differ, and a busy machine is slow
            os.write(fd, b"echo rea''dy\r")
            read(0.7)
            if b"ready" in out:
                break
        read(1)
        for line in lines:
            os.write(fd, line.encode() + b"\r")
            read(wait)
        os.close(fd)
        try:
            os.kill(pid, 9)
        except ProcessLookupError:
            pass
        os.waitpid(pid, 0)
        return out


class Setup(Home):
    def test_an_old_rc_file_becomes_one_line_and_keeps_what_is_yours(self):
        for shell in filter(shutil.which, ("bash", "zsh")):
            with self.subTest(shell=shell):
                rc = self.home / f".{shell}rc"
                rc.write_text(old_rc(shell, self.home))
                rc.chmod(0o600)
                self.assertIn("take out 7 old block(s)", self.setup_sh("--dry-run", shell=shell))
                self.assertEqual(rc.read_text(), old_rc(shell, self.home), "a dry run changes nothing")
                self.setup_sh(shell=shell)
                left = [line for line in rc.read_text().splitlines() if line]
                self.assertEqual(left[:3], [*OWN.splitlines(), OWN_LAST.strip()])
                self.assertEqual(len(left), 4)
                self.assertTrue(left[3].endswith("# tui_zening"))
                self.assertEqual(rc.stat().st_mode & 0o777, 0o600)
                self.assertEqual(len(list(self.home.glob(f".{shell}rc.bak.*"))), 1)

    def test_a_second_run_changes_nothing(self):
        self.setup_sh()
        files = lambda: {p: (p.read_bytes(), p.stat().st_mode) for p in self.home.rglob("*") if p.is_file() and ".cache" not in p.parts and "Library" not in p.parts}
        first = files()
        self.setup_sh()
        self.assertEqual(files(), first)

    def test_a_changed_block_stays_and_is_named(self):
        rc = self.home / ".bashrc"
        rc.write_text(old_rc("bash", self.home).replace("exec tmux attach", "exec tmux attach -d"))
        self.assertIn("still has a changed copy of the old block 'tui_zening: auto-attach tmux'", self.setup_sh())
        self.assertIn("exec tmux attach -d", rc.read_text())


class Shell(Home):
    def setUp(self):
        super().setUp()
        for part in (".config/zening", ".local/bin", ".tmux/scripts"):
            (self.home / part).mkdir(parents=True)
        shutil.copy(REPO / "config/shell.sh", self.home / ".config/zening/shell.sh")
        for shell in SHELLS:
            (self.home / f".{shell}rc").write_text("HISTFILE=~/.history\n. ~/.config/zening/shell.sh\n")

    def program(self, name, script):
        path = self.home / ".local/bin" / name
        path.write_text("#!/bin/sh\n" + script)
        path.chmod(0o755)

    def test_ssh_tells_the_truth(self):
        self.program("ssh", "echo answer; exit 7")
        for shell in SHELLS:
            with self.subTest(shell=shell):
                out = self.talk(shell, "ssh x > out; echo code=$?", "ssh x | cat > piped", "ssh x", PATH=f"{self.home}/.local/bin:{os.environ['PATH']}")
                self.assertIn(b"code=7", out)
                self.assertEqual((self.home / "out").read_text() if (self.home / "out").exists() else "", "answer\n")
                self.assertEqual((self.home / "piped").read_text(), "answer\n")
                self.assertIn(b"\x1b[?1000l", out, "on a terminal the mouse is still reset")

    def talk(self, shell, *lines, **more):
        os.chdir(self.home)
        self.addCleanup(os.chdir, REPO)
        return super().talk(shell, *lines, **more)

    def test_a_long_command_rings_and_a_short_one_does_not(self):
        for shell in SHELLS:
            with self.subTest(shell=shell):
                ring = lambda out: len(re.findall(rb"\x07", re.sub(rb"\x1b\][^\x07\x1b]*(\x07|\x1b\\)", b"", out)))
                self.assertEqual(ring(self.talk(shell, "sleep 0.1", "", ZEN_BELL_AFTER="2")), 0)
                self.assertEqual(ring(self.talk(shell, "sleep 3", "", "", wait=3.5, ZEN_BELL_AFTER="2")), 1)

    def test_history_is_written_at_once(self):
        for shell in SHELLS:
            with self.subTest(shell=shell):
                (self.home / ".history").unlink(missing_ok=True)
                self.talk(shell, "echo kept-line", "true")          # then killed
                self.assertIn("echo kept-line", (self.home / ".history").read_text())

    def test_ssh_login_lands_in_tmux_and_a_broken_tmux_does_not_lock_out(self):
        for shell in SHELLS:
            with self.subTest(shell=shell):
                self.talk(shell, SSH_TTY="/dev/pts/x")
                names = subprocess.run(["tmux", "ls", "-F", "#{session_name}"], env=self.env(), capture_output=True, text=True).stdout
                self.assertTrue(names.strip())
                self.talk(shell, SSH_TTY="/dev/pts/x")
                again = subprocess.run(["tmux", "ls", "-F", "#{session_name}"], env=self.env(), capture_output=True, text=True).stdout
                self.assertEqual(again, names, "the second login joins the first session")
                self.program("tmux", "echo 'server version mismatch' >&2; exit 1")
                out = self.talk(shell, "echo still-$((40+2))", SSH_TTY="/dev/pts/x", PATH=f"{self.home}/.local/bin:{os.environ['PATH']}")
                self.assertIn(b"still-42", out)
                (self.home / ".local/bin/tmux").unlink()

    def test_inside_tmux_the_terminal_keeps_its_name(self):
        for shell in SHELLS:
            with self.subTest(shell=shell):
                self.assertIn(b"T=tmux-256color", self.talk(shell, "echo T=$TERM", TMUX="x,1,0", TERM="tmux-256color"))
                self.assertIn(b"T=xterm-256color", self.talk(shell, "echo T=$TERM", TERM="xterm-ghostty"))

    def test_a_script_gets_nothing(self):
        for shell in SHELLS:
            done = subprocess.run([shell, "-c", ". ~/.config/zening/shell.sh; type zen"], env=self.env(shell), capture_output=True, text=True)
            self.assertNotEqual(done.returncode, 0)


if __name__ == "__main__":
    unittest.main()
