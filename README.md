# macos-script-sigwinch

A patch that makes macOS `/usr/bin/script` pass terminal resizes (`SIGWINCH`) through to the program running inside it.

## Problem

The stock `script(1)` copies the terminal window size to its pseudo-terminal only once, at startup. It never handles `SIGWINCH`. If you resize the window after starting `script`, the shell and full-screen programs inside it (`vim`, `less`, `top`, etc.) keep using the old size. Both the on-screen output and the recorded typescript are wrong.

## Fix

`script-sigwinch.patch` changes `script/script.c` from [apple-oss-distributions/shell_cmds](https://github.com/apple-oss-distributions/shell_cmds):

- Adds an async-signal-safe `SIGWINCH` handler that only sets a flag.
- Adds `sync_winsize()`, which reads the real terminal size (`TIOCGWINSZ` on stdin) and applies it to the pty master (`TIOCSWINSZ`). The kernel then delivers `SIGWINCH` to the child's foreground process group.
- Installs the handler after `fork()`, only when stdin is a tty, without `SA_RESTART`, so `select()` wakes up immediately on a resize.
- Checks the flag before and after `select()` in the main loop.

The patch was created against tag `shell_cmds-329` (macOS 27.2.1).

## Usage

```sh
./build.sh                       # build from upstream main, test, install to ~/bin
./build.sh --ref shell_cmds-329  # build a specific upstream tag
./build.sh --no-install          # build and test only
./build.sh --prefix /usr/local/bin
```

`build.sh` does the following:

1. Shallow-clones the upstream `shell_cmds` repository.
2. Tests the stock `/usr/bin/script`. If it passes, Apple has probably fixed the bug and you can remove `~/bin/script`.
3. Applies the patch. It fails loudly if the patch no longer applies cleanly.
4. Builds with `clang` and tests the patched binary.
5. Installs it to `~/bin/script` (or `--prefix`).

`~/bin` must come before `/usr/bin` in your `PATH`. System Integrity Protection prevents replacing `/usr/bin/script` itself.

## Test

```sh
python3 test/winch_test.py /usr/bin/script   # FAIL on affected macOS versions
python3 test/winch_test.py ~/bin/script      # PASS
```

The test starts `script` in a 24x80 pty, resizes it to 40x120, and checks that the inner shell sees the new size. Exit status: `0` pass, `1` fail, `2` test error.

## Requirements

- Xcode or Command Line Tools (`clang`, `git`)
- `python3`

## Upstream

- Apple Feedback: _FB number TBD_

## License

The patch modifies BSD-3-Clause licensed code from Apple/FreeBSD/UC Berkeley. It is distributed under the same license.
