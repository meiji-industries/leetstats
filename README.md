# sys-status

A BBS-style Linux status panel for terminal logins. It shows 1-, 5-, and 15-minute load averages, space used on `/`, RAM, swap, the number of visible processes, and uptime. It reads the host directly and runs once per invocation.

```text
┌─[ SYS STATUS ]─────────────────────────────────────────────────────┐
│ LOAD         ▓░░░░░░░░░░░  0.12 / 0.08 / 0.06   •   8 CPUs         │
│ DISK      3% ▓░░░░░░░░░░░  13.4 GiB / 512.0 GiB                    │
│ RAM       2% ▓░░░░░░░░░░░  768.0 MiB / 32.0 GiB                    │
│ SWAP      0% ░░░░░░░░░░░░  0 KiB / 8.0 GiB                         │
│ PROCS        ············  195                                     │
│ UPTIME       ············  4d 6h 12m                               │
└────────────────────────────────────────────────────────────────────┘
```

## Install

Download the static binary for your Linux architecture and `SHA256SUMS` from the [release page](https://github.com/meiji-industries/sys-status/releases/latest). For x86-64, run these commands in the download directory. For ARM64, replace `x86_64` with `aarch64`.

```sh
grep '  sys-status-linux-x86_64$' SHA256SUMS | sha256sum -c - &&
install -D -m 0755 sys-status-linux-x86_64 "$HOME/.local/bin/sys-status" &&
"$HOME/.local/bin/sys-status" --version
```

## Run at login

Put this after any hostname banner in `~/.zlogin` (zsh) or in the active Bash login file (`~/.bash_profile`, `~/.bash_login`, or `~/.profile`).

```sh
if [ -t 1 ] && [ -x "$HOME/.local/bin/sys-status" ]; then
    "$HOME/.local/bin/sys-status"
fi
```

The panel uses 70 columns and switches to a three-line summary on narrower terminals. Use `--compact` to request the summary. Use `--no-color` or set `NO_COLOR` to turn off ANSI colors. Redirected output is colorless. The load meter uses the one-minute load divided by the online CPU count. RAM usage excludes available memory, and the filesystem percentage follows `df`'s treatment of reserved blocks.

## Build

Use Zig 0.17.1. The output is `zig-out/bin/sys-status`.

```sh
zig build -Dtarget=x86_64-linux-musl -Doptimize=ReleaseSmall
zig build -Dtarget=aarch64-linux-musl -Doptimize=ReleaseSmall
```
