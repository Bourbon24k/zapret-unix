# zapret-unix

[English](README.md) | [Русский](README.ru.md)

DPI bypass for Discord and YouTube on macOS, Linux and BSD — a Unix port of
[Flowseal/zapret-discord-youtube](https://github.com/Flowseal/zapret-discord-youtube), built on
top of [bol-van/zapret](https://github.com/bol-van/zapret) (the engine `winws.exe` itself is a
Windows port of).

Replaces the dozen `.bat` files + `service.bat` menu tree from the Windows version with one
command (`zapret`) and a single interactive dashboard.

## Important: macOS limitation

macOS's PF firewall cannot do raw packet injection (`divert-packet` is non-functional on macOS —
this is an Apple/PF limitation, confirmed in upstream zapret's own docs). That means:

- **Works on macOS**: bypass for TCP/TLS traffic — regular websites, YouTube's HTTPS fallback,
  Discord's text chat and web app (`discord.com/app`).
- **Does NOT work on macOS**: Discord voice channels (UDP/STUN) and YouTube's QUIC video
  transport — these need raw UDP packet injection, which only Linux (`nfqws` + NFQUEUE) and
  FreeBSD/OpenBSD (`dvtws` + ipfw/PF) support.

If you need voice/QUIC bypass, use Linux, or run Discord/YouTube through a browser tab where the
QUIC fallback to HTTPS still benefits from the TCP bypass.

On **Linux**, full parity with the Windows strategies is available (UDP/QUIC included), since
`nfqws` is the exact engine `winws.exe` was ported from.

## Install

```sh
git clone <this repo> zapret-unix && cd zapret-unix
./install.sh
```

This installs build dependencies (Xcode CLT on macOS, build-essential + libnetfilter-queue-dev on
Linux), `gum` (for the dashboard), clones+builds `bol-van/zapret` from source, and symlinks the
`zapret` (and `zapret-unix`, same thing) command onto your `PATH`.

## Usage

```sh
zapret                  # interactive dashboard
zapret autofix          # try strategies automatically until Discord/YouTube work
zapret start            # start with the recommended strategy
zapret strategy list    # see available strategies for your OS
zapret strategy use general-alt
zapret status
zapret stop
zapret logs -f
zapret doctor           # diagnostics
```

If you don't want to think about which strategy to pick, just run `zapret autofix` — it cycles
through every strategy, probes Discord/YouTube/Discord CDN for each, and keeps the first one that
fully works (or the best-scoring one if none do).

If a strategy stops working (DPI strategies degrade over time as providers update their
equipment), try another one from `zapret strategy list` — same idea as switching `general*.bat`
files in the original Windows tool.

### Custom domains/IPs

Edit your overrides with:

```sh
zapret lists edit-user
```

This opens `list-general-user.txt` (extra domains to bypass), `list-exclude-user.txt` (domains to
exclude), and `ipset-exclude-user.txt` (IPs/subnets to exclude) in `$EDITOR`. Refresh the bundled
lists (without touching your overrides) with `zapret lists update`.

### Autostart

```sh
zapret autostart on    # launchd on macOS, systemd on Linux
zapret autostart off
```

## How it works

- **Linux**: `nfqws` (upstream zapret's NFQUEUE-based engine — the same codebase `winws.exe` is a
  port of) is started as a daemon; `iptables` redirects the relevant TCP/UDP ports into NFQUEUE.
  Strategies in `strategies/linux/*.conf` are close-to-verbatim translations of
  zapret-discord-youtube's `general*.bat` argument chains.
- **macOS**: `tpws` (upstream zapret's transparent TCP proxy) is started as root; PF `rdr-to`
  rules redirect TCP 80/443/2053/2083/2087/2096/8443 into it (mirroring the macOS example in
  [zapret's own BSD docs](https://github.com/bol-van/zapret/blob/master/docs/bsd.en.md#macos)).
  Strategies in `strategies/macos/*.conf` use tpws's own split/disorder/tlsrec/oob toolkit — they
  approximate the Windows strategies' effect for TCP/TLS but are not literal translations (tpws
  has no raw-packet fake-injection capability).
- Hostlists/ipsets in `strategies/common/` are vendored verbatim from zapret-discord-youtube.

## Troubleshooting

- **`zapret doctor`** first — checks the engine binary, lists, PF/iptables rules, and whether the
  daemon is actually running.
- **A site stops loading after enabling bypass**: add it to `list-exclude-user.txt` via
  `zapret lists edit-user`.
- **macOS: bypass stops working after enabling Internet Sharing**: PF rules get reset; run
  `zapret restart`.
- **A strategy that worked before stopped working**: DPI providers update their equipment over
  time. Try the next strategy in `zapret strategy list`.
- **Permissions**: `tpws`/`nfqws` and firewall rule changes need root; `zapret` will prompt for
  `sudo` individually rather than requiring you to run the whole CLI as root.

## Uninstall

```sh
zapret stop
zapret autostart off
zapret uninstall
rm $(command -v zapret)   # remove the PATH symlink
```

## Credits

- [bol-van/zapret](https://github.com/bol-van/zapret) — the actual DPI-bypass engine.
- [Flowseal/zapret-discord-youtube](https://github.com/Flowseal/zapret-discord-youtube) — curated
  strategies and hostlists this project's presets are derived from.
