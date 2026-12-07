# TROUBLESHOOTING — every wall we hit, in the order we hit it

Each entry is a real failure with its evidence, because most of these look
identical from the outside ("it doesn't start") and cost a reboot each to
separate.

---

## 1. `pkg update` dies with `[Process completed (signal 9)]`

**Symptom**

```
  .. updating package index
[Process completed (signal 9) - press Enter]
```

Signal 9 is SIGKILL from the OS, not a package error. Termux itself survives and
prints that line; only the child was killed.

**Cause** — Android's phantom-process reaper. `pkg`/`apt` fork a tree of helper
processes, and several OEMs ship a low limit.

**Confirm**

```sh
adb logcat -d | grep -i lmkd | tail
# lmkd: Reclaim 'com.termux.boot' ... oom_score_adj 905, reason: low watermark is breached
```

**Fix** — needs a device shell once, then it persists:

```sh
settings put global settings_enable_monitor_phantom_procs false
cmd deviceidle whitelist +com.termux
cmd appops set com.termux RUN_IN_BACKGROUND allow
cmd appops set com.termux WAKE_LOCK allow
```

`ocphone survive` does this. If you have no shell at all yet, do the install in
small steps (`pkg install -y android-tools` first) so each one finishes before
it can be killed.

---

## 2. `curl: cannot locate symbol SSL_set_quic_tls_early_data_enabled`

**Symptom**

```
CANNOT LINK EXECUTABLE "curl": cannot locate symbol
"SSL_set_quic_tls_early_data_enabled" referenced by ".../lib/libcurl.so"
```

**Cause** — a stale bootstrap. Termux 0.118.3 (F-Droid, 2022-era) ships an old
`libssl`; the repo's `libcurl` is built against a newer one. Classic partial
upgrade.

**Why `pkg upgrade` can't fix it** — `pkg` is a wrapper that shells out to
`curl` to auto-select a mirror. With curl dead, `pkg` prints

```
No mirror or mirror group selected. You might want to select one by running 'termux-change-repo'
Failed to run the 'curl' command.
```

…and no apt sources exist, so `apt update` has nothing to read. Chicken and egg.

**Fix** — write the source by hand and drive `apt`, which uses its own HTTPS
transport:

```sh
echo "deb https://packages-cf.termux.dev/apt/termux-main stable main" > $PREFIX/etc/apt/sources.list
apt update
apt -y -o Dpkg::Options::=--force-confnew full-upgrade
apt install -y --reinstall curl libcurl openssl   # if curl is still broken
```

`bin/repair-termux` is this, scripted.

---

## 3. Boot hook runs, but OpenChamber never starts

**Symptom** — `~/.config/ocphone/logs/boot.log`:

```
  ok opencode up
  .. starting openchamber on 127.0.0.1:3000
  !! openchamber did not answer within 300s
nohup: failed to run command 'openchamber': No such file or directory
```

**Cause** — `ENOENT` from the *interpreter*, not the file. `openchamber` is an
npm bin shim starting `#!/usr/bin/env node`, and Android has no `/usr/bin/env`.
In an interactive Termux shell this is papered over by `libtermux-exec`, an
`LD_PRELOAD` that rewrites shebangs on `exec`. **Termux:Boot does not get that
environment.**

`opencode` was fine throughout because it is a real ELF binary with no shebang
to resolve.

**Authoritative sources**

- Termux:Widget README → *Termux Environment*: *"Termux does not load the
  environment fully for external plugins or RUN_COMMAND Intent commands, like
  setting `LD_PRELOAD` … you will get `bad interpreter: No such file or
  directory` errors. Simply setting `LD_PRELOAD` will not work either without
  starting a new shell."*
- u/agnostic-apollo (Termux maintainer): *"termux-exec will not work for termux
  plugin commands, you can use `tudo` or call wrapper script that exports
  `LD_PRELOAD`."*
- @kazuho on X: *"termux-exec is an LD_PRELOAD library that papers over the
  shebang; if the environment variable is missing it breaks."*

**Fix — use both documented routes**

```sh
pkg install tudo
termux-fix-shebang "$(readlink -f "$(command -v openchamber)")"   # absolute interpreter
# boot hook:  tudo /path/to/ocphone start
```

Also make the server run under node explicitly, which bypasses shebangs entirely:

```sh
nohup node "$(command -v openchamber)" --port 3000 --foreground
```

---

## 4. The boot hook is killed ~4 seconds after boot

**Symptom** — logcat:

```
I termux : Executed files at boot: ocphone.sh
I lmkd   : Reclaim 'com.termux.boot' ... oom_score_adj 905 ... low watermark is breached
I ActivityManager: Process com.termux.boot has died
```

**Cause** — low-memory killer. Right after boot Android is still reclaiming
memory and the boot process is a top candidate. Anything that *waits* before
doing work gets shot first. (We had added `sleep 12` "for safety" — the delay
was the bug.)

**Fix** — spawn immediately, detach, and exit:

```sh
setsid sh -c "$LAUNCH start" >> $LOG 2>&1 < /dev/null &
```

No sleep. Nothing left to kill.

---

## 5. Fixes "don't apply" — stale `$PREFIX/bin/ocphone`

**Symptom** — you patch the script, reboot, and the boot log shows behaviour
from an old version.

**Cause** — a self-install guard:

```sh
[ "$(readlink -f "$0")" = "$dst" ] && return 0
```

If you invoke `ocphone …` (rather than running the script by path, e.g.
`bash bin/ocphone …`), `$0` *is* the installed path, so the copy is skipped —
and you're running the stale binary. Every "I ran it" then edits a file the boot
path never reads.

**Fix** — verify after copying, and always invoke the staging copy by path:

```sh
cp -f "$0" "$dst" && grep -qs "OCPHONE_VER=$OCPHONE_VER" "$dst" \
  && ok "synced (v$OCPHONE_VER)" || warn "FAILED to sync"
```

---

## 6. `adb reconnect` → `could not find the device over mDNS`

**Cause** — adbd picks a **new random port every boot**; the pairing key
persists but the port does not. Termux's `adb mdns services` is unreliable
on-device even though the `_adb-tls-connect._tcp` record is published (a Mac on
the same Wi-Fi discovers it instantly).

**Fix** — don't use adb. Shizuku (`rish`) needs no port at all. If you must:

```sh
adb connect 127.0.0.1:<port>       # port from the Wireless debugging screen
```

Do **not** use `adb tcpip 5555` to pin the port. It restarts adbd on
`0.0.0.0:5555` in plaintext across every interface, which is the most-scanned
port on shared Wi-Fi. Wireless debugging's TLS transport is the only adb worth
using — and Shizuku avoids adb entirely.

---

## 7. `run-as com.termux` → `package not debuggable`

**Cause** — F-Droid builds are release builds. Consequence: you cannot read or
write `/data/data/com.termux` from `adb shell`.

**Workaround used during development** — log to `/sdcard`, which is readable from
adb without `run-as`:

```sh
LOG=/sdcard/ocphone-boot.log
```

That is how these failures became diagnosable at all. It was also **wrong to
ship**: `/sdcard` is shared storage, and the boot path printed the UI password
into it on every boot. The final design logs to
`~/.config/ocphone/logs/boot.log` (mode 600, no credentials), which you read with
`ocphone logs boot` in Termux. The cost is that `adb shell` can no longer tail it
— an acceptable trade for not publishing a live password to every app with
storage access.

---

## 8. The app can't connect to `:4096`

The OpenChamber app speaks **OpenChamber's** API (`/health`,
`/api/config/settings`). It is not an OpenCode client. It needs an OpenChamber
server, which in turn talks to OpenCode.

```
app → :3000 (OpenChamber) → :4096 (OpenCode)
```

If you point the app at `:4096` you get a connection failure that looks like a
network problem.

---

## 9. CORS from the app's WebView

The Android build loads from the `https://localhost` origin. Verify the server
accepts it:

```sh
curl -i -X OPTIONS http://127.0.0.1:3000/api/config/settings \
  -H 'Origin: https://localhost' \
  -H 'Access-Control-Request-Method: GET' \
  -H 'Access-Control-Request-Headers: authorization'
# expect: 204 + Access-Control-Allow-Origin: https://localhost
```

---

## 10. `opencode` is running but `:4096` is closed — the service drifted

**Symptom** — OpenChamber says OpenCode is down, `ocphone status` agrees, but the
process is plainly alive:

```
  PID  PPID     ELAPSED NAME
 2330     1       09:35 opencode
$ cat /proc/2330/cmdline | tr '\0' ' '
opencode serve --service
```

**Cause** — in v2 the HTTP port does not belong to the process `opencode serve`
starts. It belongs to the shared background **service**, which persists
`hostname`, `port` and `password` in `~/.config/opencode/service.json` and
rebinds from that file every time it restarts itself.

A self-restart triggered by a plain CLI call (`opencode mcp add`, `opencode mcp
list`) inherits none of `ocphone start`'s arguments or environment. It comes back
on a **fresh ephemeral port** with a **fresh random password**, writes both into
`service.json`, and every later restart honours them. OpenChamber is still told
`OPENCODE_HOST=http://127.0.0.1:4096`, so it goes dark while OpenCode is healthy.

**Confirm** — read the listening sockets, not the process list:

```sh
cat /proc/net/tcp | awk 'NR>1 && $4=="0A" {split($2,a,":"); print strtonum("0x" a[2])}'
opencode service status          # what port it thinks it is on
```

OpenCode's UI answers on whichever port that prints:

```sh
curl -s http://127.0.0.1:52031/ | head -3   # <!doctype html> … opencode v2
```

**Fix** — pin all three, then restart:

```sh
opencode service set hostname 127.0.0.1
opencode service set port 4096
. ~/.config/ocphone/env
opencode service set password "$OC_PASSWORD"
opencode service restart
```

**Permanent** — `ocphone start` now pins hostname/port/password before launching,
notices a service answering on the wrong port and re-binds it, and `ocphone
status` / `ocphone-doctor` name the drift instead of a bare "down".

> The general lesson, which cost a reboot to learn the first time: when a process
> is alive but its port is closed, the process list is the wrong instrument.
> `/proc/net/tcp` and the service's own `status` are the instruments.

---

You do not need to be at the phone. With one adb connection:

```sh
# reach the phone's loopback from your laptop
adb forward tcp:13000 tcp:3000
adb forward tcp:14096 tcp:4096
curl -s http://127.0.0.1:13000/health | jq '{status, openCodeReady}'

# see the screen
adb exec-out screencap -p > shot.png

# read the boot log (private now; run it in Termux)
ocphone logs boot

# find a device that moved to a new port
adb mdns services | grep _adb-tls-connect

# what killed something
adb logcat -d | grep -iE 'lmkd|lowmemory|Killing'
```

## Version notes

Verified against the versions below in December 2026. These move; `bin/doctor`
checks the constraints that actually matter (`node >= 24.14`, API 26+,
aarch64), not these exact numbers.

| Component | Version at time of writing |
|---|---|
| opencode ([bd-loser/opencode-bionic](https://github.com/bd-loser/opencode-bionic)) | 2.4.5 |
| @openchamber/web | 2.9.0 |
| node (Termux) | 24.x / 25.x |
| Termux (F-Droid) | 0.118.3 bootstrap, upgraded via apt |
| Termux:Boot | 0.8.1 (F-Droid — must share the app's signing key) |
| Shizuku | 13.x, `rish` taken from the installed APK |
| Android | 17 (tested), 8.0+ (required) |
