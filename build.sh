#!/usr/bin/env bash
#
# Rebuild macOS script(1) from Apple's open source with the SIGWINCH fix.
#
# Usage: ./build.sh [--ref <tag-or-branch>] [--prefix <dir>] [--no-install] [--keep]
#   --ref         upstream ref to build (default: main, e.g. shell_cmds-329)
#   --prefix      install directory (default: $HOME/bin)
#   --no-install  build and test only
#   --keep        keep the temporary build directory
#
set -euo pipefail

UPSTREAM="https://github.com/apple-oss-distributions/shell_cmds.git"
REF="main"
PREFIX="${HOME}/bin"
INSTALL=1
KEEP=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --ref)        REF="$2"; shift 2 ;;
    --prefix)     PREFIX="$2"; shift 2 ;;
    --no-install) INSTALL=0; shift ;;
    --keep)       KEEP=1; shift ;;
    -h|--help)    sed -n '2,11p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

HERE="$(cd "$(dirname "$0")" && pwd)"
PATCH="${HERE}/script-sigwinch.patch"
TEST="${HERE}/test/winch_test.py"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/script-sigwinch.XXXXXX")"

cleanup() { [[ $KEEP -eq 1 ]] && echo "==> kept build dir: ${WORK}" || rm -rf "${WORK}"; }
trap cleanup EXIT

echo "==> Cloning ${UPSTREAM} (${REF})"
git -c advice.detachedHead=false clone --quiet --depth 1 --branch "${REF}" "${UPSTREAM}" "${WORK}/shell_cmds"
cd "${WORK}/shell_cmds"
echo "    upstream: $(git describe --tags --always 2>/dev/null)"

echo "==> Checking stock /usr/bin/script"
if python3 "${TEST}" /usr/bin/script; then
  echo "    NOTE: stock /usr/bin/script already handles resizes."
  echo "    Apple may have fixed this; ~/bin/script may no longer be needed."
fi

echo "==> Applying patch"
if ! git apply --check "${PATCH}" 2>/dev/null; then
  echo "ERROR: patch no longer applies cleanly to ${REF}." >&2
  echo "       Upstream script.c changed; update script-sigwinch.patch." >&2
  git apply --check -v "${PATCH}" || true
  exit 1
fi
git apply "${PATCH}"

echo "==> Building"
clang -O2 -Wall -o script/script script/script.c

echo "==> Testing patched build"
if ! python3 "${TEST}" ./script/script; then
  echo "ERROR: patched build does not propagate resizes." >&2
  exit 1
fi

if [[ $INSTALL -eq 1 ]]; then
  echo "==> Installing to ${PREFIX}/script"
  mkdir -p "${PREFIX}"
  install -m 755 script/script "${PREFIX}/script"
  hash -r
  echo "    'which script' -> $(command -v script)"
else
  echo "==> Skipping install (--no-install)"
fi

echo "==> Done"
