# opencode-android

Run **[OpenCode](https://opencode.ai)** and **[OpenChamber](https://openchamber.dev)**
natively on an Android phone — no root, no proot, no VM, no laptop in the loop —
and survive a reboot.

```
OpenChamber APK            the app you actually use
      │  http://127.0.0.1:3000
      ▼
OpenChamber server         (Termux)  UI + proxy; upstream won't ship this for Android
      │  http://127.0.0.1:4096
      ▼
OpenCode server            (Termux)  the agent; runs tools against the phone
      │
      ▼
device shell (uid 2000)    Shizuku or adb — pm / am / input / screencap
```

The result is a coding agent that lives on your phone, edits the phone's files,
and can manage the phone's apps — driven from a chat window on the phone.

---

## Why this needs a toolkit

Three walls, in order, each hiding the next:

1. **No Android build exists.** OpenCode ships glibc binaries and its TUI links a
   native Zig library; Android's Bionic linker rejects both. This uses
   [bd-loser/opencode-bionic](https://github.com/bd-loser/opencode-bionic), a
   maintained native-bionic port.
2. **OpenChamber won't install.** It depends on nine native modules with no
   `android-arm64` builds. It still runs — those modules are behind lazy
   `import()`, so installing with `--ignore-scripts` costs you the Terminal tab
   and local dictation, nothing else. (The upstream issue was closed *not planned*.)
3. **Android kills long-running work**, and its boot/plugin context is a stripped
   environment where `#!/usr/bin/env` shebangs don't resolve at all.

Each of those has a documented fix. [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)
records the symptoms, the evidence, and the fix — read it before changing anything.

---

## Requirements

| | |
|---|---|
| CPU | `aarch64` / arm64 only |
| Android | 8.0+ (API 26); 11+ for wireless debugging |
| Termux | **F-Droid or GitHub build** — the Play Store build is frozen |
| Disk | ~2 GB |
| Optional | [Shizuku](https://shizuku.rikka.app) for a device shell without adb |

---

## Install

```sh
pkg update && pkg upgrade -y
curl -fsSL https://raw.githubusercontent.com/BuffMcBigHuge/opencode-android/main/install.sh | bash
ocphone install
```

`ocphone install` is idempotent: it installs packages, fixes shebangs, writes the
boot hook, and starts both servers. It ends by printing a URL and a generated
password.

<details>
<summary>If <code>pkg upgrade</code> is broken with <code>cannot locate symbol SSL_…</code></summary>

A stale Termux bootstrap ships an older OpenSSL than the repo's libcurl. `pkg`
can't repair itself because it shells out to the very `curl` that's broken.
Run `ocphone-repair`, which drives `apt` directly.

</details>

### The app

Install the OpenChamber Android APK from the
[canary release](https://github.com/openchamber/openchamber/releases/tag/canary),
then in the app choose **Connect by address**:

- address `http://127.0.0.1:3000`
- client token: empty
- password: the one printed by `ocphone start` (in `~/.config/ocphone/env`)

> It must be `:3000`, not `:4096`. The app speaks OpenChamber's API, not
> OpenCode's — pointing it at the agent looks like a network failure.

---

## Device shell

Out of the box the agent runs as the Termux app uid: it can read files, run node
and git, and shell out. It **cannot** `pm uninstall`, `am force-stop`, `input
tap`, or `screencap` — those need uid 2000.

**Shizuku (recommended).** No pairing codes, no ports.

```sh
ocphone-rish      # builds rish from your own installed Shizuku APK
rish -c 'id'      # uid=2000(shell)
ocphone sh 'pm list packages -3'
```

`rish` and its dex are extracted from the Shizuku APK already on your device
rather than redistributed — it stays in sync with your Shizuku version and avoids
republishing someone else's binaries.

**adb (fallback).** `ocphone survive` walks through wireless-debugging pairing.
Workable, but adbd takes a new port each boot, so it needs reconnecting.

---

## Teaching the agent it's on a phone

The agent runs as the Termux uid: it cannot see the screen, the other apps, or
the package manager. `ocphone agents` installs a global
`~/.config/opencode/AGENTS.md` — source of truth
[docs/AGENTS.android.md](docs/AGENTS.android.md) — that states the two uids, the
one command that crosses between them, and the handful of things never to do:
rebind the servers, `force-stop com.termux`, write secrets to `/sdcard`, or run
`pkg upgrade` from a boot context.

An `AGENTS.md` you already had is backed up, not replaced. Edits apply live;
`/reload` forces a full reload.

## MCP servers and skills

**Skills are just files.** A skill is a `SKILL.md` (plus optional scripts) under
`~/.config/opencode/skills`, `~/.claude/skills`, or `~/.agents/skills`. Copy the
directory to the phone and it works. The scripts beside it are the real limit:
anything that shells out to `ffmpeg`, Playwright, or a desktop app needs that
installed in Termux too.

**MCP servers come in three kinds**, and only two are worth porting:

| Kind | What it is | On the phone |
|---|---|---|
| `remote` | Streamable HTTP URL | works as-is; OAuth opens Chrome on the device |
| `local`, pure JS/Python | API wrappers started with `npx -y …` | works, after `pkg install nodejs` / `python` |
| `local`, native or desktop-bound | a macOS app, a browser extension, a Rust binary | can't run — bridge it instead |

Don't port the third kind. Run it on the machine that has the thing and expose
its stdio transport over HTTP:

```sh
npx -y supergateway --config mcp.json
```

One port, one path per server. Give each entry `"outputTransport":
"streamableHttp"`, bind `--host 127.0.0.1`, and reach it over Tailscale — never a
forwarded public port. The phone then adds it like any other remote server:

```sh
opencode mcp add <name> --global --url http://<host>:8000/<name>/mcp
```

## From another machine

Both servers bind loopback by default, so nothing on your network can reach them.
To drive the phone from your laptop's OpenChamber:

```sh
# on the phone
ocphone lan on          # binds 0.0.0.0 and prints http://<phone-ip>:3000
openchamber connect-url --port 3000 --server http://<phone-ip>:3000 --qr
```

Then on the laptop: **Settings → Remote Instances → Other OpenChamber servers →
Import Link**, and paste the one-time link. When you're done, `ocphone lan off`.

> **Prefer the relay if you don't need LAN.** OpenChamber's end-to-end-encrypted
> relay (`openchamber connect-url --port 3000 --relay --qr`) works from anywhere
> with the server still bound to loopback — no `lan on`, no open port. That's the
> better default on untrusted networks.

> Use *external* / Import Link. The *managed* SSH mode tries to install
> OpenChamber on the remote host — which here means npm-installing over the
> Android workaround in this repo. It will fight you.

If you only want the agent and not OpenChamber's own tooling, point your desktop
OpenChamber straight at the phone's OpenCode server instead:

```sh
OPENCODE_HOST=http://<phone-ip>:4096 OPENCODE_SKIP_START=true openchamber
```

Sessions then execute on the phone, but OpenChamber's tools (browser, preview,
worktrees) are unavailable against a remote server — documented behaviour, not a
bug.

## After a reboot

| | |
|---|---|
| OpenCode + OpenChamber | ✅ automatic, ~35 s, via Termux:Boot |
| Credentials, sessions, config | ✅ |
| Phantom-process / doze / standby exemptions | ✅ persisted |
| Shizuku | ⚠️ one tap: open it, press Start |
| adb channel | ⚠️ `ocphone reconnect`, or just use rish |

Install **Termux:Boot** from F-Droid and open it once, or nothing auto-starts.

---

## Commands

```sh
ocphone install     # one-time setup (idempotent)
ocphone start       # start both servers; prints URL + password
ocphone restart
ocphone stop
ocphone status
ocphone logs [opencode|openchamber|boot]
ocphone sh '<cmd>'  # run a command as uid 2000 (rish or adb)
ocphone agents      # install the Android AGENTS.md the agent reads every session
ocphone boot        # rewrite the boot hook, sync to $PREFIX/bin
ocphone lan [on|off] # bind 0.0.0.0 (laptop access) or loopback only
ocphone update      # upgrade the scripts from this repo
ocphone-doctor      # check everything, name every fix
```

---

## Security

This agent has a shell on a device holding your provider keys and your messages.

- Both servers bind **127.0.0.1** only. Keep it that way. Never `--host 0.0.0.0`
  outside a private network (Tailscale/WireGuard).
- `~/.config/openchamber/relay-identity.json` *is* your server's identity on
  OpenChamber's relay. Never paste it into an issue or a shared backup.
- The UI password is generated into `~/.config/ocphone/env` (mode 600).
- The boot log lives at `~/.config/ocphone/logs/boot.log` (mode 600) and contains
  **no credentials**. Earlier versions wrote it to `/sdcard`, which leaked the
  password into shared storage — `ocphone-doctor` flags leftovers and tells you
  to delete them.
- uid 2000 can uninstall apps. Treat anything that reaches the shell channel as
  something that can brick a device you depend on.

## Limits

- OpenChamber's **Terminal** tab and on-device **dictation** are dead on Android —
  native modules with no build. Everything else works.
- **Don't swipe Termux out of Recents.** That kills the wakelock and both
  servers until the next boot.
- On aggressive OEM skins, also add Termux to "never sleeping apps".
- A proposed AOSP change would bind adbd to `wlan0` only, which would break
  on-device adb *and* Shizuku. Track it if this matters to you.

## Credits

Standing on other people's work, all of it good:

- [opencode](https://github.com/anomalyco/opencode) / [opentui](https://github.com/anomalyco/opentui)
- [bd-loser/opencode-bionic](https://github.com/bd-loser/opencode-bionic) and
  [bd-loser/bun-termux](https://github.com/bd-loser/bun-termux) for the Android runtime work
- [OpenChamber](https://github.com/openchamber/openchamber)
- [Termux](https://termux.dev) and its maintainers — `tudo`, `termux-fix-shebang`,
  and the plugin-environment documentation this relies on
- [Shizuku](https://github.com/RikkaApps/Shizuku)

## License

MIT — see [LICENSE](LICENSE).
