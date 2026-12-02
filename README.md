<h1 align="center">
 <img src="docs/images/leetstats-wordmark.png" width="680" alt="leetstats" />
</h1>

<p align="center">
 <a href="https://github.com/meiji-industries/leetstats/releases/latest"><img src="https://img.shields.io/github/v/release/meiji-industries/leetstats" alt="Latest release" /></a>
 <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License" /></a>
 <a href="#build"><img src="https://img.shields.io/badge/core-Zig-f7a41d" alt="Zig core" /></a>
 <img src="https://img.shields.io/badge/platform-macOS%20%7C%20Linux-lightgrey" alt="macOS and Linux" />
 <a href="#homebrew"><img src="https://img.shields.io/badge/install-Homebrew-fbb040" alt="Install with Homebrew" /></a>
 <a href="#debian-and-ubuntu"><img src="https://img.shields.io/badge/install-APT-a81d33" alt="Install with APT on Debian and Ubuntu" /></a>
</p>

A BBS-style status panel with a built-in ANSI hostname banner for Linux and macOS terminal logins. It shows 1-, 5-, and 15-minute load averages, space used on `/`, RAM, swap, and uptime. It reads the host directly and runs once per invocation.

```text
┌─[ 4d 6h 12m ]──────────────────────────────────────────────────────┐
│ LOAD         ▓░░░░░░░░░░░  0.12 / 0.08 / 0.06   •   8 CPUs         │
│ DISK      3% ▓░░░░░░░░░░░  13.4 GiB / 512.0 GiB                    │
│ RAM       2% ▓░░░░░░░░░░░  768.0 MiB / 32.0 GiB                    │
│ SWAP      0% ░░░░░░░░░░░░  0 KiB / 8.0 GiB                         │
└────────────────────────────────────────────────────────────────────┘
```

## Install

### Homebrew

```sh
brew install meiji-industries/tap/leetstats
```

### Debian and Ubuntu

Add the Meiji Industries APT repository on amd64 or arm64. The archive key fingerprint is `9082 40D6 EBE2 E520 D48A 2437 2F7A 55DF 8C50 7613`.

```sh
curl -fsSLO https://meiji-industries.github.io/leetstats/leetstats-archive-keyring.gpg &&
sudo install -D -m 0644 leetstats-archive-keyring.gpg /etc/apt/keyrings/leetstats.gpg
sudo tee /etc/apt/sources.list.d/leetstats.sources >/dev/null <<'EOF'
Types: deb
URIs: https://meiji-industries.github.io/leetstats/
Suites: stable
Components: main
Signed-By: /etc/apt/keyrings/leetstats.gpg
EOF
sudo apt update && sudo apt install leetstats
```

You can also download a `.deb` from the release and install it with `sudo apt install ./leetstats_<version>_<architecture>.deb`.

### Direct download

Download `SHA256SUMS` and the binary for your OS and architecture from the [release page](https://github.com/meiji-industries/leetstats/releases/latest). Linux builds are static. macOS builds use the system libraries.

For Linux x86-64, run the following in the download directory. On Linux ARM64, set `asset=leetstats-linux-aarch64`. On an Intel Mac, use `asset=leetstats-macos-x86_64`. On Apple silicon, use `asset=leetstats-macos-aarch64`. Use `shasum -a 256 -c -` in place of `sha256sum -c -` on macOS.

```sh
asset=leetstats-linux-x86_64
grep "  $asset\$" SHA256SUMS | sha256sum -c - &&
mkdir -p "$HOME/.local/bin" &&
install -m 0755 "$asset" "$HOME/.local/bin/leetstats" &&
"$HOME/.local/bin/leetstats" --version
```

## Run at login

Put this in `~/.zprofile` (zsh) or in the active Bash login file (`~/.bash_profile`, `~/.bash_login`, or `~/.profile`).

```sh
if [ -t 1 ] && [ -z "${_leetstats_login_shown:-}" ] && command -v leetstats >/dev/null 2>&1; then
    _leetstats_login_shown=1
    leetstats
fi
```

For a direct download, use `"$HOME/.local/bin/leetstats"` if that directory is outside your `PATH`.

The built-in Body Count C banner uses the machine's short hostname. Use `leetstats --hostname SUPLEX` to supply a display name or `--no-banner` to show only the stats. Narrow terminals use plain hostname text and a three-line summary. `--compact` selects that layout explicitly. Use `--no-color` or set `NO_COLOR` to turn off ANSI colors. Redirected output is colorless and includes the banner only when you supply `--hostname`. [Font source and license](THIRD_PARTY_NOTICES)

The load meter uses the one-minute load divided by the online CPU count, and the filesystem percentage follows `df`. Linux RAM usage excludes available memory. On macOS it combines anonymous memory, minus purgeable pages, with wired and compressed memory.

## Build

Run `mise run build` to compile for the current machine with Zig 0.17.1. Run `mise run check` to build and check formatting. The output is `zig-out/bin/leetstats`. macOS builds require an SDK from Xcode or the Command Line Tools.

To select the architecture explicitly, build with Zig directly.

```sh
zig build -Dtarget=x86_64-linux-musl -Doptimize=ReleaseSmall
zig build -Dtarget=aarch64-linux-musl -Doptimize=ReleaseSmall

sdk=$(xcrun --show-sdk-path)
zig build -Dtarget=x86_64-macos.11.0 -Dmacos-sdk="$sdk" --sysroot "$sdk" -Doptimize=ReleaseSmall
zig build -Dtarget=aarch64-macos.11.0 -Dmacos-sdk="$sdk" --sysroot "$sdk" -Doptimize=ReleaseSmall
```
