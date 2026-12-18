#!/usr/bin/env python3
"""
Verify that a script(1) binary propagates terminal resizes (SIGWINCH) to
the program running inside it.

Usage: winch_test.py /path/to/script
Exit status: 0 = resize propagated, 1 = not propagated, 2 = test error.
"""
import fcntl
import os
import pty
import select
import signal
import struct
import sys
import termios
import time

INITIAL = (24, 80)
RESIZED = (40, 120)


def main() -> int:
    if len(sys.argv) != 2:
        print(f"usage: {sys.argv[0]} /path/to/script", file=sys.stderr)
        return 2
    binary = sys.argv[1]
    if not os.access(binary, os.X_OK):
        print(f"not executable: {binary}", file=sys.stderr)
        return 2

    cmd = ('trap "stty size" WINCH; stty size; i=0; '
           'while [ $i -lt 30 ]; do sleep 0.1; i=$((i+1)); done')

    pid, fd = pty.fork()
    if pid == 0:
        fcntl.ioctl(0, termios.TIOCSWINSZ,
                    struct.pack("HHHH", *INITIAL, 0, 0))
        os.execv(binary, [binary, "-q", "/dev/null", "/bin/sh", "-c", cmd])

    time.sleep(0.5)
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", *RESIZED, 0, 0))

    out = b""
    end = time.time() + 4
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.2)
        if r:
            try:
                data = os.read(fd, 1024)
            except OSError:
                break
            if not data:
                break
            out += data
    try:
        os.kill(pid, signal.SIGTERM)
        os.waitpid(pid, 0)
    except OSError:
        pass

    tokens = out.decode(errors="replace").split()
    want = [str(RESIZED[0]), str(RESIZED[1])]
    seen = any(tokens[i:i + 2] == want for i in range(len(tokens) - 1))
    status = "PASS" if seen else "FAIL"
    print(f"{status}: {binary} -> sizes seen: {' '.join(tokens)}")
    return 0 if seen else 1


if __name__ == "__main__":
    sys.exit(main())
