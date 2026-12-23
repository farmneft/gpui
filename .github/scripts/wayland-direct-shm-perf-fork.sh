#!/usr/bin/env bash
set -euo pipefail
build() {
  local name="$1" report="$RUNNER_TEMP/wayland-probe-$1.jsonl"
  cargo test --locked --release -p gpui_platform --no-default-features --features wayland --test native --no-run --message-format=json > "$report"
  local binary
  binary=$(jq -r 'select(.reason == "compiler-artifact" and .target.name == "native" and .executable != null) | .executable' "$report")
  test -x "$binary"
  install -m 755 "$binary" "$RUNNER_TEMP/wayland-probe-$name"
}
build direct
git apply --reverse --check .github/scripts/wayland-direct-shm-fork.patch
git apply --reverse .github/scripts/wayland-direct-shm-fork.patch
build retained
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET
export LIBGL_ALWAYS_SOFTWARE=1 GPUI_TEST_COMPOSITOR=Wayland
export XDG_RUNTIME_DIR
XDG_RUNTIME_DIR=$(mktemp -d)
pid=
cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  rm -rf "$XDG_RUNTIME_DIR"
}
trap cleanup EXIT
printf 'xwayland disable\noutput HEADLESS-1 resolution 1600x1000\nfor_window [app_id="^gpui-native-test$"] floating enable\n' > "$XDG_RUNTIME_DIR/sway.conf"
WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 WLR_RENDERER=pixman sway -c "$XDG_RUNTIME_DIR/sway.conf" > "$XDG_RUNTIME_DIR/sway.log" 2>&1 &
pid=$!
for _ in {1..100}; do
  for socket in "$XDG_RUNTIME_DIR"/wayland-*; do
    if [[ -S "$socket" ]]; then export WAYLAND_DISPLAY="${socket##*/}"; break 2; fi
  done
  kill -0 "$pid" || break
  sleep 0.1
done
if [[ -z "${WAYLAND_DISPLAY:-}" ]]; then cat "$XDG_RUNTIME_DIR/sway.log" >&2; exit 1; fi
for variant in retained direct direct retained; do
  GPUI_RENDERER=cpu /usr/bin/time -f "probe variant=$variant rss_kib=%M user_s=%U sys_s=%S elapsed_s=%e"     "$RUNNER_TEMP/wayland-probe-$variant" wayland_renderer_probe
done
