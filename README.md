# tui_zening

One-command terminal environment setup for a consistent coding experience across **Macs**, **NVIDIA DGX Spark**, **Jetson**, **Raspberry Pi** and **Ubuntu** machines (amd64/arm64).

Installs and configures:
- **Ghostty** — terminal (transparency, blur, font)
- **oh-my-posh** — shell prompt (path · python · exit status)
- **tmux ZenGarden** — modern tmux with colored tabs, mouse-clickable outer/inner tabs, system stats, vim navigation, marks for coding agents that wait for you

---

## Quick Start

One line for everything, also on a machine that has nothing yet: it installs what is missing (on a new Mac also Homebrew and Apple's command line tools), fetches this repo to `~/Workspace/rz-tui-zening` and [tmux-zengarden](https://github.com/roundzero-ai/rz-tmux-zengarden), and sets both up. It asks for your password at most once; the same line updates later.

```bash
curl -fsSL https://raw.githubusercontent.com/roundzero-ai/rz-tui-zening/main/bootstrap.sh | bash
# headless server:
curl -fsSL https://raw.githubusercontent.com/roundzero-ai/rz-tui-zening/main/bootstrap.sh | bash -s -- --headless
```

No `curl` yet (Ubuntu desktop)? `sudo apt-get install -y curl` first. Every change is tested on [new machines](.github/workflows/fresh.yml):
Ubuntu 22.04 and 24.04, Debian 12, Fedora (seconds), and macOS 15 and 26 without Homebrew and Apple's tools (about five minutes).

Or manually:

```bash
git clone https://github.com/roundzero-ai/rz-tui-zening.git
cd rz-tui-zening
bash setup.sh
```

Reload your shell after:
```bash
source ~/.zshrc    # macOS (zsh)
source ~/.bashrc   # Linux (bash)
```

---

## Options

```
bash setup.sh [--headless] [--no-ghostty] [--no-fonts] [--yazi] [--local] [--dry-run]
```

| Flag | Effect |
|---|---|
| `--headless` | SSH-only mode: skip Ghostty install and fonts. Use on machines accessed only via SSH. |
| `--no-ghostty` | Skip Ghostty installation and config deployment |
| `--no-fonts` | Skip JetBrainsMono Nerd Font installation |
| `--yazi` | Install [yazi](https://github.com/sxyazi/yazi) + [lazygit](https://github.com/jesseduffield/lazygit), deploy yazi config to `~/.config/yazi/`, add `y` shell wrapper, and add in-yazi `g l` lazygit shortcut (opt-in) |
| `--keep-tmux` | Leave the tmux of this machine as it is |
| `--local` | Use a sibling `../rz-tmux-zengarden` checkout instead of the GitHub cache — for testing unpushed tmux-zengarden changes end-to-end |
| `--dry-run` | Report every install/deploy/RC-patch that would happen without changing anything |

---

## Per-machine Usage

### MacBook Pro (local, zsh)

```bash
bash setup.sh
```

- Installs Ghostty via Homebrew cask
- Deploys Ghostty config with inner-tmux keybindings (transparency, blur, JetBrainsMono)
- Installs zsh-autosuggestions
- Patches `~/.zshrc`
- Sets up tmux auto-attach: opens Ghostty → attaches to live tmux session if any, else outer tmux session named after the short hostname

### Mac Studio Ultra (local or remote via SSH, zsh)

Full setup (when connected to display):
```bash
bash setup.sh
```

SSH-only headless setup:
```bash
bash setup.sh --headless
```

Or deploy from your MacBook (see also [Fleet Sync](#fleet-sync)):
```bash
ssh mac-studio "curl -fsSL https://raw.githubusercontent.com/roundzero-ai/rz-tui-zening/main/bootstrap.sh | bash -s -- --headless"
```

### DGX Spark GB10 (Ubuntu, bash)

**Headless SSH-only** (recommended for server-only use):
```bash
bash setup.sh --headless
```

**Full setup** (with Ghostty when using DGX Spark with a display):
```bash
bash setup.sh
```

On Linux, the script first tries to install Ghostty via the system package manager (`apt install ghostty`). If that fails (package not available), it falls back to **snap** (`snap install ghostty --classic`). If neither works, the script warns you and skips Ghostty — install it manually from [ghostty.org](https://ghostty.org/docs/install/binary).

### amd64 / arm64 Ubuntu (remote via SSH, bash)

```bash
bash setup.sh --headless
```

With yazi:
```bash
bash setup.sh --yazi
```

---

## What Gets Installed

| Component | macOS (zsh) | Linux (bash) | Headless (`--headless`) |
|---|---|---|---|
| tmux | ✓ (brew) | ✓ current¹ | ✓ current¹ |
| oh-my-posh | ✓ | ✓ | ✓ |
| tmux ZenGarden config | ✓ | ✓ | ✓ |
| zsh-autosuggestions | ✓ | — (bash) | — |
| JetBrainsMono Nerd Font | ✓ | ✓ | — |
| Ghostty | ✓ brew cask | ✓ pkg manager / snap | — |
| yazi | opt-in `--yazi` | opt-in `--yazi` | opt-in `--yazi` |
| lazygit | opt-in `--yazi` | opt-in `--yazi` | opt-in `--yazi` |

¹ Distributions ship a tmux that is years old. On Linux (x86_64, aarch64) setup puts [our build](build/tmux.sh) of the official
release into `~/.local/bin`, checked by its SHA-256 and without sudo; `--keep-tmux` leaves yours alone. While an old tmux runs,
the new one waits and takes over at the first login after that has ended. On a Mac you are only told: `brew upgrade tmux`.

---

## Workflow: Nested tmux via SSH

The intended workflow:

1. **Local device** (MacBook Pro / Mac Studio): Ghostty opens → outer tmux session named `hostname`
2. **Each tmux window** SSHs to a remote device
3. **Remote device** runs inner tmux session named `hostname` (same rule — attach to any live session, else create one)

One rule for both local and SSH entry points: attach to whatever tmux session is live on the machine, else create one named after the short hostname.

One rule for the keys:

- `Option+key`: the tmux in front of you
- `Ctrl+Option+key`: the tmux on the remote machine; without one, the same as `Option+key`
- `Option+0` (REMOTE mode): all keys go to the remote one, until `Option+0` again

In Ghostty nothing else is needed: no prefix, no Shift, no F-key.

---

## What Gets Added to Your Shell

One line in `~/.zshrc` or `~/.bashrc`:

```bash
[ -f "$HOME/.config/zening/shell.sh" ] && . "$HOME/.config/zening/shell.sh"  # tui_zening
```

Everything else is in [`config/shell.sh`](config/shell.sh), which each setup run replaces, so a fix reaches every machine. Your own
settings stay in the RC file. The first run takes out the blocks that earlier versions pasted there (exact copies only; one you
changed stays, and setup names it) and keeps a copy of the file beside it.

| Part | What it does |
|---|---|
| tmux by itself | In Ghostty and over ssh: joins the live session, else starts one named after the machine. When tmux cannot start you get a plain shell. Once without: `ZEN_NO_TMUX=1` |
| `ssh` | After a lost connection the terminal is clean again: no stray characters from mouse, tab changes or keys, no leftover full screen. At the keyboard it notices a dead connection (a closed lid, lost Wi-Fi) within a minute instead of hanging, unless your `~/.ssh/config` sets `ServerAliveInterval`. Keeps ssh's exit status and adds nothing to piped output, so scripts and agents can rely on it |
| `zen` | `zen keys`, `zen go NAME`, `zen ssh TARGET` ([more](https://github.com/roundzero-ai/rz-tmux-zengarden#machines)) |
| `y` | yazi, staying in the folder where you left it |
| Long commands | 30 s or more (`ZEN_BELL_AFTER`): marks the window `●` if you are elsewhere |
| History | 50,000 lines, written at once; a closed window loses nothing. Where `.bashrc` allows less, bash gets a file of its own, `~/.bash_history.long`, since it cuts `~/.bash_history` before we can say so |
| Prompt, suggestions | oh-my-posh; zsh-autosuggestions in zsh |
| `TERM` | `xterm-256color` outside tmux; inside, tmux's own |

---

## tmux ZenGarden

The tmux config is sourced from **[roundzero-ai/rz-tmux-zengarden](https://github.com/roundzero-ai/rz-tmux-zengarden)** — cloned into `./.cache/tmux-zengarden` on first run and updated on every subsequent run via `git pull`.

### Key Bindings

The rule is above; every key is in **[tmux-zengarden's README](https://github.com/roundzero-ai/rz-tmux-zengarden#key-bindings)**
and, drawn as a keyboard, under `Option+i`. That repo owns the keymap (`tmux.conf` + `ghostty-keys.conf`); this one only deploys it.
To begin with: `Option+a` goes to the next agent that waits for you, `Option+s` to a machine, `Option+1..9` to a window.

Ghostty keybindings are deployed as `zengarden-keys.conf` next to the Ghostty
config (see below) — sourced from `rz-tmux-zengarden/ghostty-keys.conf`.

---

## oh-my-posh Theme

Prompt shows only what the tmux banner doesn't already display:

```
 ~/Projects/myproject   3.12.2  ✓
```

| Segment | What it shows |
|---|---|
| `root` | Lightning bolt when running as root |
| `path` | Current directory (agnoster style) |
| `python` | Active venv + Python version |
| `status` | Exit code on failure only |

> git branch and hostname are intentionally absent — they live in the tmux status bar.

Theme source: `config/oh-my-posh.json` (this repo) → deployed to `~/.config/oh-my-posh/zengarden.json`

---

## Ghostty Config

Deployed to:
- **macOS**: `~/Library/Application Support/com.mitchellh.ghostty/config`
- **Linux**: `~/.config/ghostty/config`

Key settings:
```
theme              = Bright Lights
font-family        = JetBrainsMono NFM Regular
font-size          = 13
background-opacity = 0.8
background-blur    = 90
macos-titlebar-style = transparent
```

The blur + transparency is what makes tmux's `bg=default` pane backgrounds look frosted against the wallpaper.

`config/ghostty` in this repo holds **appearance only**. All keybindings come from
`rz-tmux-zengarden/ghostty-keys.conf`, deployed alongside as `zengarden-keys.conf` and
pulled in by the `config-file = ?zengarden-keys.conf` include (the `?` keeps Ghostty
booting even if the keys file is missing). That file also unbinds Ghostty's default
`Ctrl+Tab` / `Ctrl+Shift+Tab` so `Ctrl+Alt+Tab` can cycle inner tmux windows.

---

## SSH Typing Lag

If keystrokes feel laggy when working inside tmux over SSH, the tmux side is already tuned: `escape-time 0` and `focus-events on` are set in the server scope by tmux-zengarden (so there is no ESC-meta wait, and pane/app focus events still flow through). Any remaining lag is network latency between local Ghostty and the remote shell.

What helps further (configure on your local Mac, not the remote):

1. **SSH ControlMaster** — reuses a single TCP/encryption channel across all connections to the same host. Add to `~/.ssh/config`:
   ```
   Host *
     ControlMaster auto
     ControlPath ~/.ssh/cm-%r@%h:%p
     ControlPersist 10m
     ServerAliveInterval 30
     ServerAliveCountMax 3
   ```
   First SSH to a host pays the handshake cost; subsequent connections (including the ones tmux opens for new windows) reuse the existing channel.
2. **TCP keepalive** — `ServerAliveInterval 30` above also prevents idle-disconnects that look like sudden lag spikes.
3. **Compression** — only useful on slow links; on a LAN it adds CPU cost without benefit. Add `Compression yes` per-host if needed.
4. **Avoid double-nested status bars** — if you SSH from a remote tmux back into another tmux, every keystroke crosses two status-redraw paths. Use `Ctrl+Alt+key` or F12 REMOTE mode instead of opening yet another wrapping tmux.

---

## Re-running / Updating

All steps are idempotent. To update one machine:

```bash
cd ~/Workspace/rz-tui-zening
git pull
bash setup.sh           # full
bash setup.sh --headless  # headless
```

This will pull the latest `tmux-zengarden`, re-deploy configs, and skip already-installed tools.

---

## Fleet Sync

```bash
mkdir -p ~/.config/zening && cp machines.example ~/.config/zening/machines   # once: list your machines
bash sync-fleet.sh               # all of them, at the same time
bash sync-fleet.sh studio        # only those whose name or target contains "studio"
bash sync-fleet.sh --check       # change nothing: which machine runs what
```

One `[name=]ssh-target [setup.sh flags...]` per line. The same list is the menu of `Option+s`, and is copied to every machine in it.
It is private and stays out of this repo.

Each machine gets GitHub `main`, so push first. No password is needed unless a system package is missing; sync names that machine,
and `setup.sh` in a terminal there installs it. A checkout with changes of its own is left alone.

---

## Development

- `bash verify.sh` — the verification gate: syntax, shellcheck, a dry run, nothing private, and end-to-end tests (a real setup in a
  throwaway `$HOME`, real bash and zsh). CI runs the same script. Needs `../rz-tmux-zengarden` beside this checkout.
- `bash setup.sh --local --dry-run` — test unpushed `../rz-tmux-zengarden`
  changes end-to-end without touching your system.
- Agent workflow and cross-repo rules: see [CLAUDE.md](CLAUDE.md) (`AGENTS.md` links to it).

---

## Yazi + LazyGit

Installed opt-in via `--yazi`. Configures:

| File | Purpose |
|---|---|
| `~/.config/yazi/yazi.toml` | Manager layout, sorting, preview settings |
| `~/.config/yazi/keymap.toml` | Custom keybindings (adds to defaults, never replaces) |
| `~/.config/yazi/theme.toml` | Color theme stub (points to flavor docs) |

Use the `y` shell function instead of `yazi` to automatically `cd` into the directory you were browsing when you quit.

`lazygit` is also installed, and is bound in yazi to `g l` (press `g`, then `l`) using a blocking shell command.

### Launch Flow

```bash
y                    # or: yazi /path/to/repo
# inside yazi, press g then l
```

In lazygit, press `q` to return to yazi.

### Key Bindings Added

| Key | Action |
|---|---|
| `.` | Toggle hidden files |
| `c c` / `c d` / `c f` / `c n` | Copy full path / dir / filename / name-no-ext |
| `, m` / `, s` / `, n` / `, e` | Sort by modified / size / natural / extension |
| `g h` / `g d` / `g w` / `g p` / `g c` / `g t` | Jump to home / Downloads / Workspace / Projects / .config / /tmp |
| `g l` | Open lazygit (returns to yazi on quit) |
| `Ctrl+t` | New tab (current directory) |
| `←` / `→` | Parent dir / enter directory (arrow-key fallback) |

All default yazi bindings (`hjkl`, `q`, `y`/`x`/`p`, `d`, etc.) remain unchanged.

---

## Project Structure

```
rz-tui-zening/
├── setup.sh          # orchestrator — flags, ordering, summary
├── bootstrap.sh      # curl-able first-run entry (clone + setup)
├── sync-fleet.sh     # update all machines via SSH, or --check them
├── verify.sh         # verification gate (also run by CI)
├── machines.example  # template for ~/.config/zening/machines
├── tests/            # end-to-end tests
├── lib/
│   ├── log.sh        # logging, dry-run helpers, deploy_file
│   ├── detect.sh     # OS/arch/shell detection, package-manager plumbing
│   ├── packages.sh   # Homebrew, core tools, oh-my-posh, fonts
│   ├── ghostty.sh    # Ghostty install + config deploy
│   ├── zengarden.sh  # tmux-zengarden clone/update/--local + deploy
│   ├── yazi.sh       # yazi + lazygit (opt-in)
│   └── rc.sh         # the one line in the shell RC file
├── config/
│   ├── shell.sh         # everything we do in bash and zsh
│   ├── ghostty          # Ghostty appearance config (keybinds live in tmux-zengarden)
│   ├── oh-my-posh.json  # prompt theme
│   ├── nanorc           # nano editor config
│   └── yazi/
│       ├── yazi.toml    # manager, preview, tasks settings
│       ├── keymap.toml  # custom keybindings (prepend_keymap)
│       └── theme.toml   # theme/flavor stub
├── CLAUDE.md         # agent instructions (AGENTS.md symlinks here)
└── README.md
```

tmux config, status scripts, and the full keymap (including Ghostty keybindings):
→ **[roundzero-ai/rz-tmux-zengarden](https://github.com/roundzero-ai/rz-tmux-zengarden)**

---

## Licence

[MIT](LICENSE). The programs that setup installs have licences of their own; those of what is linked into the tmux we build are in
[its release](https://github.com/roundzero-ai/rz-tui-zening/releases/tag/tmux-3.8a) (`LICENSES-tmux.txt`).
