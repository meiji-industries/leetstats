# sys-status

A BBS-style status panel for Linux and macOS terminal logins. It shows 1-, 5-, and 15-minute load averages, space used on `/`, RAM, swap, and uptime. It reads the host directly and runs once per invocation.

```text
┌─[ 4d 6h 12m ]──────────────────────────────────────────────────────┐
│ LOAD         ▓░░░░░░░░░░░  0.12 / 0.08 / 0.06   •   8 CPUs         │
│ DISK      3% ▓░░░░░░░░░░░  13.4 GiB / 512.0 GiB                    │
│ RAM       2% ▓░░░░░░░░░░░  768.0 MiB / 32.0 GiB                    │
│ SWAP      0% ░░░░░░░░░░░░  0 KiB / 8.0 GiB                         │
└────────────────────────────────────────────────────────────────────┘
```

## Install

Download `SHA256SUMS` and the binary for your OS and architecture from the [release page](https://github.com/meiji-industries/sys-status/releases/latest). Linux builds are static. macOS builds use the system libraries.

For Linux x86-64, run the following in the download directory. On Linux ARM64, set `asset=sys-status-linux-aarch64`. On an Intel Mac, use `asset=sys-status-macos-x86_64`. On Apple silicon, use `asset=sys-status-macos-aarch64`. Use `shasum -a 256 -c -` in place of `sha256sum -c -` on macOS.

```sh
asset=sys-status-linux-x86_64
grep "  $asset\$" SHA256SUMS | sha256sum -c - &&
mkdir -p "$HOME/.local/bin" &&
install -m 0755 "$asset" "$HOME/.local/bin/sys-status" &&
"$HOME/.local/bin/sys-status" --version
```

## Run at login

Put this after any hostname banner in `~/.zlogin` (zsh) or in the active Bash login file (`~/.bash_profile`, `~/.bash_login`, or `~/.profile`).

```sh
if [ -t 1 ] && [ -x "$HOME/.local/bin/sys-status" ]; then
    "$HOME/.local/bin/sys-status"
fi
```

The panel uses 70 columns and switches to a three-line summary on narrower terminals. Use `--compact` to request the summary. Use `--no-color` or set `NO_COLOR` to turn off ANSI colors. Redirected output is colorless. The load meter uses the one-minute load divided by the online CPU count, and the filesystem percentage follows `df`. Linux RAM usage excludes available memory. On macOS it combines anonymous memory, minus purgeable pages, with wired and compressed memory.

## Build

Run `mise run build` to compile for the current machine with Zig 0.17.1. Run `mise run check` to build and check formatting. The output is `zig-out/bin/sys-status`. macOS builds require an SDK from Xcode or the Command Line Tools.

To select the architecture explicitly, build with Zig directly.

```sh
zig build -Dtarget=x86_64-linux-musl -Doptimize=ReleaseSmall
zig build -Dtarget=aarch64-linux-musl -Doptimize=ReleaseSmall

sdk=$(xcrun --show-sdk-path)
zig build -Dtarget=x86_64-macos.11.0 -Dmacos-sdk="$sdk" --sysroot "$sdk" -Doptimize=ReleaseSmall
zig build -Dtarget=aarch64-macos.11.0 -Dmacos-sdk="$sdk" --sysroot "$sdk" -Doptimize=ReleaseSmall
```
