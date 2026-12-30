#!/usr/bin/env bash
set -euo pipefail
# A new session keyring on the hosted runner. No user credentials or shell tracing.
export XDG_RUNTIME_DIR
XDG_RUNTIME_DIR="$(mktemp -d)"
export XDG_CURRENT_DESKTOP=GNOME
export TMPDIR
TMPDIR="$(mktemp -d)"
mkdir -m 700 -p "$HOME/.local/share/keyrings"
head -c 40 /dev/urandom | base64 | gnome-keyring-daemon --unlock --components=secrets > /dev/null
gnome-keyring-daemon --start --components=secrets >/dev/null
python3 tests/linux-accept.py
