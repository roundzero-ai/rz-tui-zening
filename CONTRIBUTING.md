# Taking part

Faults and ideas are welcome as [issues](https://github.com/roundzero-ai/rz-tui-zening/issues). For a fault, say which system it is and
add what setup printed (without names or addresses you want to keep to yourself).

**Here or there?** Installing, shell, prompt, Ghostty's look: here. Keys, tabs, status bar, marks for agents, `zen`:
[tmux-zengarden](https://github.com/roundzero-ai/rz-tmux-zengarden). From there this repo uses only
[a short list of files and commands](https://github.com/roundzero-ai/rz-tmux-zengarden/blob/main/AGENTS.md#the-boundary).

## A change

1. One topic per pull request. A new behaviour brings a test that fails without it.
2. `bash verify.sh` must pass (`--quick` leaves the tests out). GitHub runs the same.
3. Every step can run again at any time, asks for no password when nothing is missing, and does nothing under `--dry-run`.
4. This is a public repo: no addresses, host names or user names in code, tests or texts. `verify.sh` looks for them.

`main` is what everyone gets at the next update; there are no numbered releases.
[AGENTS.md](AGENTS.md) has the details, for people and for coding agents.

The tests need a checkout of tmux-zengarden beside this one. They set up a home folder of their own; yours is not touched.
