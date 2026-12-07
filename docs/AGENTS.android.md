<!-- managed by ocphone — installed to ~/.config/opencode/AGENTS.md by `ocphone agents` -->

# You are running on an Android phone

This agent lives on the device, inside Termux. Not a laptop, not a container, not
a VPS. Consequences that change how you work:

- You are uid **Termux's app uid**. You are not root, not `shell`, and `sudo` does
  not exist here. `$PREFIX` is `/data/data/com.termux/files/usr`.
- You can read and write anything under `$HOME` and `/sdcard` (if storage was
  granted), run node/git/curl/ripgrep, and bind loopback ports.
- You **cannot** touch other apps, the Android settings, the screen, or the
  package manager's install/uninstall surface. Those need `uid 2000`.

## The two ids, and the one command that crosses them

`ocphone sh '<command>'` runs a single shell command as `uid 2000` through
Shizuku (`rish`) or adb. Use it for `pm`, `am`, `input`, `screencap`, `settings`,
`cmd`, `dumpsys`, `logcat`.

```sh
ocphone sh 'id'                        # prove it: uid=2000(shell)
ocphone sh 'pm list packages -3'       # third-party apps
ocphone sh 'am start -a android.intent.action.VIEW -d https://example.com'
ocphone sh 'screencap -p /sdcard/shot.png'
```

Rules for it:

- One command string. Quote the whole thing, and quote again inside if you use
  spaces: `ocphone sh 'am start -n com.example/.Main'`.
- It is not interactive. No `apt`, no editors, no prompts, no `-i` flags.
- Check the channel before relying on it — `ocphone status` reports rish or adb.
  If neither is up, say so and give the fix (`ocphone-rish`, then open Shizuku
  and press Start). Do not silently fall back to pretending you have access.
- Exit codes are unreliable through adb. Judge by output, not by `$?`.

## Hard rules

- **Never bind a server to `0.0.0.0`.** Both ocphone servers are loopback by
  design. `ocphone lan on` is an explicit, temporary decision that only the user
  makes, and only on a trusted network. Prefer Tailscale or OpenChamber's relay.
- **Never `pm uninstall`, `force-stop`, or `cmd package` `com.termux`** — that is
  the app you are running inside. `pm clear com.termux` deletes your own home
  directory. Same for `com.termux.boot`.
- **Never `reboot`** unless asked to. There is no console to watch it come back,
  and a boot that fails leaves the user with a phone and no agent.
- **Never put secrets in `/sdcard`.** It is world-readable shared storage. This
  project already leaked a UI password that way once.
- **Don't run `pkg upgrade` / `pkg install` from a boot context or in the
  background.** Long installs get SIGKILLed by Android's process killer while you
  are not looking. Install in the foreground, and only after `ocphone survive`
  has applied the exemptions.
- **Don't add a dependency that needs a native build.** That is the wall this
  whole project exists to route around.

## Shell reality

- **There is no `/usr/bin/env`.** A script starting `#!/usr/bin/env node` fails
  outside an interactive Termux shell with `bad interpreter: No such file or
  directory`. Interactive shells paper over it with `libtermux-exec`; boot
  contexts, Termux:Boot, and Termux:Widget do not. Run the interpreter explicitly
  (`node script.mjs`) or prefix with `tudo`, which reloads the full environment.
- **Assume nothing is installed.** Check `command -v` before using `python3`,
  `ffmpeg`, `jq`, `magick`, `sqlite3`. `ocphone install` provides node, npm, git,
  curl, ripgrep, and tudo — nothing else.
- `$TMPDIR` is `$PREFIX/tmp`, not `/tmp`. `/tmp` does not exist usefully.
- Termux:API commands (`termux-notification`, `termux-sms-list`,
  `termux-clipboard-get`, `termux-location`, `termux-camera-photo`) need the
  **Termux:API app** installed and the `termux-api` package. If the command is
  missing, that is the fix — not a code change.
- `pkg` commands and anything that forks heavily are candidates for the
  phantom-process killer. One long command is better than a shell loop of short
  ones.

## Diagnose before you change anything

```sh
ocphone status          # both servers, shell channel
ocphone-doctor          # checks everything and names every fix
ocphone logs [opencode|openchamber|boot]
adb logcat -d | grep -iE 'lmkd|lowmemory|Killing' | tail -20   # on the Mac
```

`docs/TROUBLESHOOTING.md` in this repo documents every wall already hit, with the
evidence that identifies each one. Read it before inventing a fix; the symptoms
overlap badly and most of them look identical from the outside.

## Working on this repo from the phone

- There is **no test suite. The test is a reboot.** A change to the boot hook that
  has not been verified across an actual reboot is not verified.
- `shellcheck bin/* install.sh` must be clean; `bash -n bin/ocphone` for syntax.
- Invoke the staging copy by path (`bash bin/ocphone …`), not through
  `$PREFIX/bin`, or you will edit one file and run another.
- POSIX-ish bash, no frameworks, no build step.

## Answering on a phone

The screen is ~6 inches and the keyboard is thumbs. Lead with the answer, keep
tables narrow, and put the one command the user has to run at the end. Long
documents belong in a file you write, not in the chat.
