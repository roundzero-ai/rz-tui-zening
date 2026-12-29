"""End to end in a throwaway $HOME: python3 -m unittest discover -s tests

setup.sh --local really runs here, with ../rz-tmux-zengarden. TMUX_TMPDIR points into the throwaway folder, so the
running tmux of the user is out of reach."""

import hashlib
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

    def setup_sh(self, *args, shell="bash", tmux=False, **env):
        done = subprocess.run(["bash", str(REPO / "setup.sh"), "--headless", "--local", *([] if tmux else ["--keep-tmux"]), *args], env=self.env(shell, **env), stdin=subprocess.DEVNULL,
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
        for _ in range(60):                  # until it answers: prompts differ, and a busy machine is slow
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

    def test_a_line_that_your_own_if_needs_stays(self):
        rc = self.home / ".bashrc"
        rc.write_text("if [ -n \"$DISPLAY\" ]; then\nexport TERM=xterm-256color\nfi\n")
        self.setup_sh()
        self.assertIn("then\nexport TERM=xterm-256color\nfi", rc.read_text())
        self.assertEqual(subprocess.run(["bash", "-n", str(rc)]).returncode, 0)

    def test_a_yazi_config_of_your_own_stays(self):
        mine = self.home / ".config/yazi/yazi.toml"
        mine.parent.mkdir(parents=True)
        mine.write_text("# mine\n")
        self.setup_sh()
        self.assertEqual(mine.read_text(), "# mine\n")

    @unittest.skipIf(MAC, "Linux only: on a Mac brew does it")
    def test_a_newer_tmux_waits_for_the_running_one(self):
        """An old tmux (3.4, played by a script), our release from GitHub, and no session that gets lost."""
        bin_ = self.home / ".local/bin"
        old = self.home / "old"
        old.mkdir()
        (old / "tmux").write_text("#!/bin/sh\n[ \"$1\" = -V ] && { echo tmux 3.4; exit; }\n[ -e ~/running ]\n")
        (old / "tmux").chmod(0o755)
        path = f"{bin_}:{old}:{os.environ['PATH']}"
        version = lambda p: subprocess.run([str(p), "-V"], capture_output=True, text=True).stdout.strip()
        (self.home / "running").touch()
        self.assertIn("stays", self.setup_sh(tmux=True, PATH=path))
        self.assertEqual((version(bin_ / "tmux.next"), (bin_ / "tmux").exists()), ("tmux 3.8a", False))
        self.assertIn("waits until", self.setup_sh(tmux=True, PATH=path))
        login = lambda: self.talk("bash", SSH_TTY="/dev/pts/x", PATH=path)
        login()
        self.assertFalse((bin_ / "tmux").exists(), "the old one still runs")
        (self.home / "running").unlink()
        login()
        self.assertEqual((version(bin_ / "tmux"), (bin_ / "tmux.next").exists()), ("tmux 3.8a", False))
        self.assertIn("✓ tmux", self.setup_sh(tmux=True, PATH=path))
        # Yours is to stay: then none waits any longer either
        (bin_ / "tmux.next").write_text("x")
        self.setup_sh(PATH=path)
        self.assertFalse((bin_ / "tmux.next").exists())
        # As over "ssh host command", where ~/.local/bin is not in the PATH
        self.assertIn("✓ tmux", self.setup_sh(tmux=True, PATH=f"{old}:{os.environ['PATH']}"))
        # Nothing runs: in place at once
        subprocess.run([str(bin_ / "tmux"), "kill-server"], env=self.env(), capture_output=True)
        (bin_ / "tmux").unlink()
        self.setup_sh(tmux=True, PATH=path)
        self.assertEqual(version(bin_ / "tmux"), "tmux 3.8a")

    def test_a_running_tmux_older_than_the_installed_one_is_named(self):
        """After an update the old one runs on, with its old faults."""
        for answer, code, says in (("3.6b", 0, "still 3.6b"), ("3.8a", 0, ""), ("3.9", 0, ""), ("next-3.9", 0, ""),
                                   ("server exited unexpectedly", 1, "still an older version"), ("no server running on /tmp/x", 1, "")):
            with self.subTest(answer):
                done = subprocess.run(["bash", "-c", f"""set -euo pipefail; cd '{REPO}'; SCRIPT_DIR=$PWD; . lib/log.sh; . lib/download.sh; . lib/tmux.sh
                    tmux() {{ [[ "$1" = display-message ]] || echo "ALSO ASKED: $*"; echo "{answer}"; return {code}; }}
                    warn_old_server 3.8a; echo done"""], env=self.env(), capture_output=True, text=True)
                self.assertEqual((done.returncode, done.stderr, done.stdout.endswith("done\n")), (0, "", True))
                self.assertEqual(done.stdout.count("\n"), 2 if says else 1, done.stdout)
                self.assertIn(says, done.stdout)

    def download(self, script, content):
        """lib/download.sh for Linux with a pin of our own; curl is played by a script that hands out content."""
        bin_, repo = self.home / "fake", self.home / "repo/lib"
        for d in (bin_, repo):
            d.mkdir(parents=True, exist_ok=True)
        (bin_ / "curl").write_text('#!/bin/sh\nwhile [ $# -gt 0 ]; do [ "$1" = -o ] && cp ~/content "$2"; shift; done\n')
        (bin_ / "curl").chmod(0o755)
        good = "#!/bin/sh\necho 9.1.0\n"
        (self.home / "content").write_text(good if content is None else content)
        total = hashlib.sha256(good.encode()).hexdigest()
        (repo / "pins.txt").write_text(f"oh-my-posh 9.1.0 {total} {'0' * 64}\n")
        script = f"set -euo pipefail; SCRIPT_DIR=~/repo; DRY_RUN=false; ARCH=x86_64; source {REPO}/lib/log.sh; source {REPO}/lib/download.sh; {script}"
        path = f"{self.home}/.local/bin:{bin_}:/usr/bin:/bin:/usr/sbin:/sbin"
        return subprocess.run(["bash", "-c", script], env=self.env(PATH=path), capture_output=True, text=True)

    def test_only_the_file_we_know_is_installed(self):
        ours = self.home / ".local/bin/oh-my-posh"
        bad = self.download("install_program oh-my-posh", "#!/bin/sh\ntouch ~/ran\necho 9.1.0\n")
        self.assertIn("not the file we know", bad.stdout)
        self.assertEqual((ours.exists(), (self.home / "ran").exists()), (False, False))
        self.assertIn("nothing for riscv64", self.download("ARCH=riscv64; install_program oh-my-posh", None).stdout)
        self.assertIn("✓ oh-my-posh 9.1.0", self.download("install_program oh-my-posh", None).stdout)
        self.assertEqual(sorted(p.name for p in ours.parent.iterdir()), ["oh-my-posh"])

    def test_older_is_replaced_newer_and_foreign_stay(self):
        ours = self.home / ".local/bin/oh-my-posh"
        ours.parent.mkdir(parents=True)
        for version, after in (("9.0.12", "9.1.0"), ("11.0.0", "11.0.0")):
            ours.write_text(f"#!/bin/sh\necho {version}\n")
            ours.chmod(0o755)
            self.download("install_program oh-my-posh", None)
            self.assertEqual(subprocess.run([str(ours)], capture_output=True, text=True).stdout, after + "\n")
        # A bad download leaves the old one in place
        ours.write_text("#!/bin/sh\necho 9.0.12\n")
        self.assertIn("9.0.12 stays", self.download("install_program oh-my-posh", "x").stdout)
        self.assertIn("9.0.12", ours.read_text())
        # One from elsewhere is not ours
        ours.rename(self.home / "fake/oh-my-posh")
        self.assertIn("✓ oh-my-posh 9.0.12", self.download("install_program oh-my-posh", None).stdout)
        self.assertFalse(ours.exists())

    def test_versions_are_read_however_they_are_written(self):
        for name, says, version in (("yazi", "Yazi 26.5.6 (aa52643 2026-05-05)", "26.5.6"), ("yazi", "Yazi\\n    Version: 26.9.1 (8dd895c 2026-09-01)\\n    OS: 1.2", "26.9.1"),
                                    ("lazygit", "commit=3c, build date=2026-12-12T15:22:26Z, build source=binaryRelease, version=0.68.0, os=linux, git version=2.43.0", "0.68.0")):
            (self.home / "fake").mkdir(exist_ok=True)
            (self.home / "fake" / name).write_text(f"#!/bin/sh\nprintf '{says}\\n'\n")
            (self.home / "fake" / name).chmod(0o755)
            self.assertEqual(self.download(f"version_of {name}", None).stdout, version + "\n")

    def test_three_old_copies_are_enough(self):
        rc = self.home / ".nanorc"
        for n in range(5):
            (self.home / f".nanorc.bak.2026010{n}_000000").write_text(str(n))
        rc.write_text("mine")
        self.setup_sh()
        kept = sorted(self.home.glob(".nanorc.bak.*"))
        self.assertEqual((len(kept), kept[-1].read_text(), kept[0].read_text()), (3, "mine", "3"))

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

    def test_a_lost_connection_or_a_crash_leaves_nothing_switched_on(self):
        """In a real tmux: what a far tmux or an agent switches on, and then it is gone."""
        modes = "".join(f"\\033[?{n}h" for n in (1049, 1000, 1002, 1003, 1006, 1004, 2004, 1)) + "\\033=\\033[>4;2m\\033[?25l\\033[3;20r\\033[31m"
        self.program("ssh", f"printf '{modes}'; sleep 0.3; [ \"$1\" = crash ] && kill -9 $$; exit ${{1:-255}}")
        self.program("agent", f"printf '{modes.replace(chr(92) + '033[?1049h', '')}'; sleep 0.3; kill -9 $$")
        for shell in SHELLS:
            for command, code in (("ssh", 255), ("ssh crash", 137), ("agent", 137)):
                with self.subTest(shell=shell, command=command):
                    env = self.env(shell, ZEN_NO_TMUX="1", TMUX_TMPDIR=str(self.home), TERM="xterm-256color")
                    tmux = lambda *a: subprocess.run(["tmux", "-L", "lost", *a], env=env, cwd=self.home, capture_output=True, text=True).stdout.rstrip("\n")
                    self.addCleanup(tmux, "kill-server")
                    tmux("-f", "/dev/null", "new-session", "-d", "-x", "100", "-y", "30", f"exec {shell} -i")
                    tmux("set", "-g", "focus-events", "on")
                    for _ in range(60):         # until it answers, as in talk()
                        tmux("send-keys", "echo rea''dy", "Enter")
                        time.sleep(0.7)
                        if "\nready" in tmux("capture-pane", "-p"):
                            break
                    tmux("send-keys", f"clear; {command}; echo code-$?", "Enter")
                    end = time.time() + 15
                    while f"code-{code}" not in tmux("capture-pane", "-p") and time.time() < end:
                        time.sleep(0.2)
                    time.sleep(0.5)
                    self.assertIn(f"code-{code}", tmux("capture-pane", "-p"))
                    state = "alt=#{alternate_on} mouse=#{mouse_any_flag} keys=#{keypad_flag}#{keypad_cursor_flag}"
                    if shell == "bash":              # zsh's own line editor may use the key modes
                        self.assertEqual(tmux("display-message", "-p", state), "alt=0 mouse=0 keys=00")
                    self.assertEqual(tmux("display-message", "-p", "#{alternate_on}#{mouse_any_flag}#{cursor_flag}"), "001")
                    if command != "agent":
                        self.assertEqual(tmux("display-message", "-p", "#{scroll_region_upper}-#{scroll_region_lower}"), "0-29")
                    tmux("kill-server")
                    # Reports of tab changes have no flag to ask for: look at what the shell sends
                    out = self.talk(shell, f"{command}; true", wait=1.5)
                    self.assertGreater(out.rfind(b"\x1b[?1004l"), out.rfind(b"\x1b[?1004h"))

    def test_ssh_at_the_keyboard_notices_a_dead_connection(self):
        """Keepalive at the keyboard only, and never over a value of the user's own."""
        self.program("ssh", 'if [ "$1" = -G ]; then echo "serveraliveinterval $(cat ~/interval)"; else echo "args: $*."; fi')
        for shell in SHELLS:
            with self.subTest(shell=shell):
                (self.home / "interval").write_text("0")
                self.assertIn(b"args: -o ServerAliveInterval=15 -p 22 host.", self.talk(shell, "ssh -p 22 host"))
                self.assertIn(b"args: -p 22 host.", self.talk(shell, "ssh -p 22 host | cat"))
                (self.home / "interval").write_text("30")
                self.assertIn(b"args: -p 22 host.", self.talk(shell, "ssh -p 22 host"))

    def test_ssh_that_ends_well_touches_nothing(self):
        self.program("ssh", "echo hello; exit ${1:-0}")
        for shell in SHELLS:
            out = self.talk(shell, "ssh 3; echo code-$?")
            self.assertIn(b"code-3", out)
            self.assertNotIn(b"\x1b[?1049l", out)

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

    @unittest.skipIf(MAC, "needs a bash newer than the Mac's")
    def test_the_usual_bashrc_cuts_no_long_history(self):
        rc = self.home / ".bashrc"
        rc.write_text("HISTFILE=~/.bash_history\nHISTSIZE=1000\nHISTFILESIZE=2000\n. ~/.config/zening/shell.sh\n")
        old, long = self.home / ".bash_history", self.home / ".bash_history.long"
        old.write_text("".join(f"echo old-{i}\n" for i in range(1500)))
        self.talk("bash", "echo first")
        self.assertIn("echo old-0\n", long.read_text())
        self.assertEqual(long.stat().st_mode & 0o77, 0)
        with long.open("a") as f:
            f.writelines(f"echo more-{i}\n" for i in range(9000))
        self.talk("bash", "echo second")
        got = long.read_text()
        for line in ("echo old-0\n", "echo first\n", "echo more-0\n", "echo more-8999\n", "echo second\n"):
            self.assertIn(line, got)

    def test_a_failed_ssh_does_not_move_the_prompt(self):
        """Leaving a full screen that is not there puts the cursor where the last one began."""
        self.program("ssh", "exit 255")
        for shell in SHELLS:
            with self.subTest(shell=shell):
                env = self.env(shell, ZEN_NO_TMUX="1", TMUX_TMPDIR=str(self.home), TERM="xterm-256color")
                tmux = lambda *a: subprocess.run(["tmux", "-L", "jump", *a], env=env, cwd=self.home, capture_output=True, text=True).stdout.rstrip("\n")
                self.addCleanup(tmux, "kill-server")
                tmux("-f", "/dev/null", "new-session", "-d", "-x", "100", "-y", "40", f"exec {shell} -i")
                for _ in range(20):
                    tmux("send-keys", "echo rea''dy", "Enter")
                    time.sleep(0.7)
                    if "\nready" in tmux("capture-pane", "-p"):
                        break
                tmux("send-keys", "clear; printf '\\033[?1049h\\033[?1049l'; seq 101 115; ssh; echo co''de-$?", "Enter")
                end = time.time() + 10
                while "code-255" not in tmux("capture-pane", "-p") and time.time() < end:
                    time.sleep(0.2)
                text = tmux("capture-pane", "-p")
                self.assertRegex(text, r"(?s)101\n102\n.*115\n+(.*\n)?code-255")
                tmux("kill-server")

    def test_unlimited_history_stays_unlimited(self):
        if "bash" not in SHELLS:
            self.skipTest("needs a modern bash")
        (self.home / ".history").write_text("x\n" * 120000)
        rc = self.home / ".bashrc"
        for value in ("-1", ""):
            rc.write_text(f"HISTFILE=~/.history\nHISTSIZE={value}\nHISTFILESIZE={value}\n. ~/.config/zening/shell.sh\n")
            self.talk("bash", "true")
            self.assertGreaterEqual(len((self.home / ".history").read_text().splitlines()), 120000)

    def test_an_alias_of_your_own_breaks_nothing(self):
        for shell in SHELLS:
            with self.subTest(shell=shell):
                (self.home / f".{shell}rc").write_text("HISTFILE=~/.history\nalias ssh='echo my-own' zen='echo z'\n. ~/.config/zening/shell.sh\n")
                out = self.talk(shell, "ssh host", "type _zen_done")
                self.assertIn(b"my-own host", out)
                self.assertRegex(out, rb"_zen_done is a (shell )?function")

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


class Fleet(Home):
    """bootstrap.sh and sync-fleet.sh with an ssh that runs everything here, and GitHub played by two local repos."""

    def setUp(self):
        super().setUp()
        self.git = lambda *a, cwd=self.home: subprocess.run(["git", *a], cwd=cwd, env=self.env(), check=True, capture_output=True, text=True).stdout.strip()
        (self.home / ".gitconfig").write_text(f"""[user]
name = T
email = t@example.com
[init]
defaultBranch = main
[url "{self.home}/hub/"]
insteadOf = https://github.com/roundzero-ai/
""")
        for name in ("rz-tui-zening", "rz-tmux-zengarden"):
            hub = self.home / "hub" / f"{name}.git"
            shutil.copytree(REPO.parent / name, hub, ignore=shutil.ignore_patterns(".git", ".cache", "__pycache__"), symlinks=True)
            self.git("init", "-q", cwd=hub)
            self.git("add", "-A", cwd=hub)
            self.git("commit", "-qm", "x", cwd=hub)
        (self.home / "bin").mkdir()
        self.ssh("exec bash -c \"$1\"")
        (self.home / ".config/zening").mkdir(parents=True)
        (self.home / ".config/zening/machines").write_text("mini=me@mini.example --headless --keep-tmux  # a comment\n")
        self.checkout = self.home / "Workspace/rz-tui-zening"

    def ssh(self, last):
        (self.home / "bin/ssh").write_text(f"""#!/bin/bash
while [[ "$1" == -* ]]; do shift 2; done
shift
{last}
""")
        (self.home / "bin/ssh").chmod(0o755)

    def sync(self, *args):
        env = self.env()
        env["PATH"] = f"{self.home}/bin:{env['PATH']}"
        done = subprocess.run(["bash", str(REPO / "sync-fleet.sh"), *args], env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=300)
        return done.returncode, done.stdout + done.stderr

    def test_from_nothing_to_current_and_back_behind(self):
        code, out = self.sync("--check")
        self.assertEqual((code, "never set up" in out), (1, True), out)
        code, out = self.sync()
        self.assertEqual(code, 0, out)
        self.assertRegex(out, r"mini +current")
        self.assertEqual(self.sync("--check")[0], 0)
        self.git("commit", "-q", "--allow-empty", "-m", "newer", cwd=self.home / "hub/rz-tui-zening.git")
        code, out = self.sync("--check")
        self.assertEqual((code, "behind" in out), (1, True), out)
        self.assertEqual(self.sync("nobody")[0], 1)

    def test_the_machine_we_are_on_needs_no_ssh(self):
        self.assertEqual(self.sync()[0], 0)
        (self.home / ".config/zening/machines").write_text(f"me@{os.uname().nodename} --headless --keep-tmux\n")
        self.ssh("exit 255")
        code, out = self.sync()
        self.assertEqual(code, 0, out)

    def test_the_old_folder_moves_and_own_changes_stay(self):
        old = self.home / "Workspace/tui-zening"
        self.git("clone", "-q", "https://github.com/roundzero-ai/rz-tui-zening.git", str(old))
        self.assertEqual(self.sync()[0], 0)
        self.assertFalse(old.exists())
        (self.checkout / "config/nanorc").write_text("mine\n")
        code, out = self.sync()
        self.assertEqual((code, "left alone" in out), (1, True), out)
        self.assertEqual((self.checkout / "config/nanorc").read_text(), "mine\n")

    def test_a_failure_is_never_called_current(self):
        self.assertEqual(self.sync()[0], 0)
        self.ssh('case "$1" in *machines.new*) exit 1 ;; esac; exec bash -c "$1"')
        code, out = self.sync()
        self.assertEqual((code, "could not be copied" in out or "failed" in out), (1, True), out)
        self.ssh("exit 255")
        code, out = self.sync("--check")
        self.assertEqual((code, "no connection" in out), (1, True), out)


if __name__ == "__main__":
    unittest.main()
