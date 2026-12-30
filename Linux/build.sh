#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../Windows"
[[ "$(uname -s)" == Linux ]]
case "$(uname -m)" in
  x86_64) export PUER_ARCH=x64 ;;
  aarch64) export PUER_ARCH=arm64 ;;
  *) echo "需要 x86_64 或 aarch64" >&2; exit 1 ;;
esac
export ELECTRON_SKIP_BINARY_DOWNLOAD=1
export XZ_OPT="-T2 -3"
npm ci --ignore-scripts --no-audit --no-fund
node prepare.cjs
node --test ../Tests/Account/*.test.cjs ../Tests/*.test.cjs tests/*.test.cjs
node build-desktop.cjs linux
python3 build-linux.py
node tests/package-digests.cjs
