#!/usr/bin/env bash
set -euo pipefail

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
source_sha=d71be3a7b3f93b534a2823fd68cabd7ac2a02359
curl -fsSL "https://codeload.github.com/atx/wtype/tar.gz/$source_sha" |
    tar -xz -C "$work" --strip-components=1
python3 - "$work/main.c" <<'PY'
from pathlib import Path
import sys

file = Path(sys.argv[1])
source = file.read_text()
needle = "print_keysym_name(wtype->keymap[i].xkb, f);"
assert source.count(needle) == 1
with_shift_levels = needle + '\n\t\tif (wtype->keymap[i].xkb == XKB_KEY_1) fputs(", exclam", f);'
with_shift_levels += '\n\t\tif (wtype->keymap[i].xkb == XKB_KEY_2) fputs(", at", f);'
file.write_text(source.replace(needle, with_shift_levels))
PY
meson setup "$work/build" "$work"
meson compile -C "$work/build"
mkdir -p "$RUNNER_TEMP/gpui-shift-test"
install -m 755 "$work/build/wtype" "$RUNNER_TEMP/gpui-shift-test/wtype"
printf '%s\n' "$RUNNER_TEMP/gpui-shift-test" >> "$GITHUB_PATH"
