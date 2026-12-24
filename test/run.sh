#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -f "$tmp/result" "$tmp/log"; rmdir "$tmp"' EXIT
export SD_RESULT="$tmp/result"
for suite in unit integration; do
  echo "Running $suite"
  echo "Vim did not finish" > "$SD_RESULT"
  if [ "$suite" = unit ]; then
    vim -Nu NONE -i NONE -n -es -S test/unit.vim >"$tmp/log" 2>&1 || { cat "$tmp/log"; exit 1; }
  else
    TERM=xterm-256color timeout 25 script -qec 'stty rows 24 cols 60; vim -Nu NONE -i NONE -n -S test/integration.vim' /dev/null >"$tmp/log" || { cat "$tmp/log"; exit 1; }
  fi
  cat "$SD_RESULT"
  grep -qx OK "$SD_RESULT"
done
