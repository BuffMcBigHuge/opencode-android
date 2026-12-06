# Contributing

Issues and PRs welcome. This project is a thin, opinionated scaffold around other
people's software, so the most useful contributions are usually **new failure
modes** rather than new features.

## Reporting a problem

Open an issue with the output of:

```sh
ocphone-doctor
```

…redacted of anything you consider private (paths, hostnames). If the problem is
at boot, include the output of `ocphone logs boot`. If something was killed,
include:

```sh
adb logcat -d | grep -iE 'lmkd|lowmemory|Killing' | tail -20
```

That command is usually what distinguishes "our script is wrong" from "Android
killed it", which are very different bugs.

## Testing a change

There is no test suite. There is a reboot.

```sh
shellcheck bin/* install.sh      # required, must be clean
bash -n bin/ocphone              # syntax
ocphone start                    # works interactively?
ocphone boot && reboot           # works unsupervised?
```

A change to the boot hook that isn't verified across an actual reboot isn't
verified. Reboots are the test.

## Ground rules

- **Don't bind the servers to anything but loopback** in default config.
- **Don't break the boot path** for an interactive improvement. The boot context
  is a stripped environment with a process killer aimed at it; it is not a normal
  shell and must not be treated as one.
- **Don't add a dependency that needs a native build** — that's the exact wall
  this project exists to route around.
- Keep `--ignore-scripts` in the OpenChamber install. Removing it reintroduces
  the build failure it avoids.

## Style

POSIX-ish bash, no frameworks, no build step. Scripts must run on a phone with
nothing installed beyond Termux's base packages plus what `ocphone install` adds.
