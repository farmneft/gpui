#!/usr/bin/env bash
set -euo pipefail
cargo test --locked --release -p gpui_platform --no-default-features --features wayland --test native --no-run --message-format=json > "$RUNNER_TEMP/wayland-probe-build.jsonl"
binary=$(jq -r 'select(.reason == "compiler-artifact" and .target.name == "native" and .executable != null) | .executable' "$RUNNER_TEMP/wayland-probe-build.jsonl")
test -x "$binary"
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
printf 'xwayland disable\noutput HEADLESS-1 resolution 1024x768\nfor_window [app_id="^gpui-native-test$"] floating enable\n' > "$XDG_RUNTIME_DIR/sway.conf"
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
for renderer in wgpu cpu cpu wgpu; do
  GPUI_RENDERER="$renderer" /usr/bin/time -f "probe renderer=$renderer rss_kib=%M user_s=%U sys_s=%S elapsed_s=%e" \
    "$binary" wayland_renderer_probe
done
