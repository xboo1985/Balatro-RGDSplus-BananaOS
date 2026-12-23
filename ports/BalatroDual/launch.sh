#!/bin/bash
set -u
APP_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P) || exit 1
export BALATRO_RGDS_ROOT="$APP_DIR"
unset BALATRO_RGDS_TEST BALATRO_DUAL_TEST BALATRO_DUAL_FIXTURE BALATRO_IMPORT_TEST
unset BALATRO_PM_PERF_HUD BALATRO_DUAL_BACKGROUND_MOTION
export SDL_VIDEO_DOUBLE_BUFFER=1
export SDL_RENDER_VSYNC=1
export LOVE_GRAPHICS_USE_OPENGLES=1
# Only the adapter's own native libraries precede the system ones: BananaOS's
# patched libSDL2 must stay in charge of the two-panel presentation.
export LD_LIBRARY_PATH="$APP_DIR/runtime/libs.aarch64:/usr/lib:/lib"

BANANA_PORT=0
if [ -r /etc/os-release ] && grep -q '^NAME=BananaOS' /etc/os-release; then BANANA_PORT=1; fi
if [ "$BANANA_PORT" = 1 ]; then
    # BananaOS 0.8.1: patched SDL2 offscreen backend presents both panels as
    # one 2048x768 GLES window (top left, bottom right). GBM zero-copy and
    # touch-to-window mapping are provided by SDL patches 0001~0004.
    export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run}"
    export SDL_VIDEODRIVER=offscreen
    export SDL_BANANA_PANELS=side
    # Dual-model panel geometry: RG DS is 640x480 x2 (1280x480 combined),
    # RG DS Plus is 1024x768 x2 (2048x768 combined). Both are 4:3, ratio 0.625.
    # The game adapter keeps its 1024x768 logical viewport and scales to the
    # physical window; these variables are the single source of truth.
    RGDS_BOARD=$(/usr/libexec/banana/board 2>/dev/null || true)
    export RGDS_BOARD
    if [ "$RGDS_BOARD" = rgds ]; then
        export RGDS_PANEL_W=640 RGDS_PANEL_H=480
    else
        export RGDS_PANEL_W=1024 RGDS_PANEL_H=768
    fi
    export SDL_AUDIODRIVER=alsa
    export ALSOFT_DRIVERS=alsa
    # SDL synthesizes lower-panel touch as SDL touch/mouse events. Leave evdev
    # and tpctrl alone: bananad owns those devices (no EVIOCGRAB).
    export BALATRO_DUAL_EVDEV_TOUCH=0
    unset WAYLAND_DISPLAY PULSE_SERVER
    # The patched offscreen backend has no keyboard focus (SDL_GetKeyboardFocus()
    # returns NULL). SDL 2.32's SDL_PrivateJoystickShouldIgnoreEvent() then drops
    # every SDL_PRESSED joystick/controller button event, so love.gamepadpressed
    # never fires even though SDL already maps retrogame_joypad as a GameController.
    # Touch events take a different path, which is why the lower panel still works.
    # This is SDL's official hint for exactly that situation; no firmware knob,
    # no EVIOCGRAB and no gptokeyb needed.
    export SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS=1
    # On an RG DS Plus, ABS_RX/ABS_RY are empty ADC multiplexer channels, not a
    # second stick. SDL's builtin mapping exposes them as rightx/righty, and
    # Balatro's Controller:update_axis() polls them every frame with a 0.2
    # deadzone: the cursor drifts and button focus jumps ("串键"). Use the
    # firmware's Plus mapping, which omits rightx/righty (and has the correct
    # A/B order). Read the two lines instead of sourcing the whole mod file:
    # it references DISPLAY_WIDTH/HEIGHT, which run-port does not export under
    # `set -u`.
    BANANA_MOD=/usr/share/banana/portmaster/mod_BananaOS.txt
    if [ -r "$BANANA_MOD" ]; then
        # Plus has no real right stick (ADC mux empty channels); the original
        # RG DS does, so it must keep rightx/righty.
        if [ "$RGDS_BOARD" = rgds-plus ]; then
            BANANA_PAD_KEY=BANANA_PAD_MAPPING_ONE_STICK
        else
            BANANA_PAD_KEY=BANANA_PAD_MAPPING
        fi
        BANANA_PAD_GUID=$(sed -n 's/^BANANA_PAD_GUID="\(.*\)"$/\1/p' "$BANANA_MOD" | head -1)
        BANANA_PAD_LINE=$(sed -n "s/^${BANANA_PAD_KEY}=\"\(.*\)\"\$/\1/p" "$BANANA_MOD" | head -1)
        BANANA_PAD_LINE=${BANANA_PAD_LINE//\$\{BANANA_PAD_GUID\}/$BANANA_PAD_GUID}
        [ -n "$BANANA_PAD_LINE" ] && export SDL_GAMECONTROLLERCONFIG="$BANANA_PAD_LINE"
    fi
    # --- BananaOS rumble kill switch --------------------------------------
    # The adapter ships require "portmaster/rumble" (payload 2fb8c42c...):
    # it sets G.F_RUMBLE=0.7 and drives love.joystick.setVibration(). On
    # BananaOS 0.8.1 the EV_FF/FF_RUMBLE effect reaches the kernel
    # rocknix-singleadc-joypad driver: rumble_play_effect() schedules
    # pwm_vibrator_play_work() -> pwm_apply_might_sleep() on pwm14.
    # Cut the user-space end only, so Lua/payload/recipe stay byte-identical
    # (G6 single variable). Do NOT write rumble_enable=0 here:
    # joypad_store_rumble_enable() holds joypad->lock while calling
    # cancel_work_sync(play_work), and pwm_vibrator_play_work() needs that
    # same lock -> ABBA self-deadlock, before this script opens its log.
    export BALATRO_PM_SKIP_RUMBLE=1
else
    export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/var/run}"
    export WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-0}"
    export SDL_VIDEODRIVER=wayland
    export SDL_AUDIODRIVER=pulse
    export ALSOFT_DRIVERS=pulse
    export PULSE_SERVER=unix:/tmp/pulse-socket
fi
export BALATRO_PM_PERF_OPTIMIZATIONS=1
export BALATRO_PM_FPS_CAP="${BALATRO_PM_FPS_CAP:-60}"
export XDG_DATA_HOME="$APP_DIR/saves"
export XDG_CONFIG_HOME="$APP_DIR/saves"
mkdir -p "$APP_DIR/logs" "$APP_DIR/cache" "$XDG_DATA_HOME" || exit 1
export BALATRO_RGDS_SESSION="$APP_DIR/logs/$(date +%Y%m%d-%H%M%S)-$$"
LOG="$BALATRO_RGDS_SESSION.log"
printf '%s\n' "$LOG" > "$APP_DIR/logs/latest-path.txt"
exec >> "$LOG" 2>&1
printf '[launcher] date=%s\n' "$(date -Iseconds)"
printf '[launcher] app=%s\n' "$APP_DIR"
printf '[launcher] banana_port=%s sdl_video=%s panels=%s evdev_touch=%s audio=%s\n' \
    "$BANANA_PORT" "$SDL_VIDEODRIVER" "${SDL_BANANA_PANELS:-none}" \
    "${BALATRO_DUAL_EVDEV_TOUCH:-default}" "$SDL_AUDIODRIVER"
if [ -n "${SDL_GAMECONTROLLERCONFIG:-}" ]; then PAD_STATE=set; else PAD_STATE=unset; fi
printf '[launcher] pad_background_events=%s pad_config=%s pad_guid=%s rumble_skip=%s rumble_sysfs=untouched\n' \
    "${SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS:-unset}" "$PAD_STATE" \
    "${BANANA_PAD_GUID:-none}" "${BALATRO_PM_SKIP_RUMBLE:-unset}"
printf '[launcher] board=%s panel=%sx%s window=%sx%s\n' \
    "${RGDS_BOARD:-unknown}" "${RGDS_PANEL_W:-1024}" "${RGDS_PANEL_H:-768}" \
    "$(( ${RGDS_PANEL_W:-1024} * 2 ))" "${RGDS_PANEL_H:-768}"
printf '[launcher] firmware='
uname -a
cat "$APP_DIR/build-manifest.json"
if [ ! -f "$APP_DIR/runtime/love.aarch64" ]; then
    echo "[launcher] Missing ARM64 runtime."
    exit 2
fi
# FAT/exFAT extraction may not preserve archive executable permission bits.
chmod +x "$APP_DIR/runtime/love.aarch64" 2>/dev/null || true
BUILD_ID=$(cat "$APP_DIR/installer/build-id.txt") || exit 2
case "$BUILD_ID" in
    *[!a-f0-9]*|"") echo "[launcher] Invalid build ID."; exit 2 ;;
esac
[ "${#BUILD_ID}" -eq 64 ] || exit 2
GAME_DIR="$APP_DIR/cache/love/balatro-dual-installer/builds/$BUILD_ID/game"
cd "$APP_DIR" || exit 1
if [ "$BANANA_PORT" = 1 ]; then
    echo '[touch] BananaOS: SDL supplies synthesized touch; tpctrl untouched'
else
    . "$APP_DIR/dual_touch.sh"
fi
# The installer writes only to its cache identity, never the player's save identity.
XDG_DATA_HOME="$APP_DIR/cache" XDG_CONFIG_HOME="$APP_DIR/cache" \
    "$APP_DIR/runtime/love.aarch64" "$APP_DIR/installer" &
INSTALL_PID=$!
trap 'kill -TERM "$INSTALL_PID" 2>/dev/null || true' TERM INT
wait "$INSTALL_PID"
rc=$?
if kill -0 "$INSTALL_PID" 2>/dev/null; then
    wait "$INSTALL_PID"
    rc=$?
fi
if [ "$rc" -ne 0 ] || [ ! -f "$GAME_DIR/main.lua" ] || \
   [ "$(cat "$GAME_DIR/../ready.txt" 2>/dev/null)" != "$BUILD_ID" ]; then
    echo "[launcher] Installer did not produce a verified game (exit=$rc)."
    exit 2
fi
"$APP_DIR/runtime/love.aarch64" "$GAME_DIR" &
GAME_PID=$!
printf '%s\n' "$GAME_PID" > "$APP_DIR/logs/game.pid"
(
    while kill -0 "$GAME_PID" 2>/dev/null; do
        printf '\n[resources] %s\n' "$(date -Iseconds)"
        awk '/^(VmRSS|VmHWM|VmSize|Threads):/ {print}' "/proc/$GAME_PID/status" 2>/dev/null
        awk '/^(MemAvailable|SwapFree):/ {print}' /proc/meminfo
        sleep 10
    done
) >> "$BALATRO_RGDS_SESSION.resources.log" 2>&1 &
MONITOR_PID=$!
trap 'kill -TERM "$GAME_PID" 2>/dev/null || true' TERM INT
wait "$GAME_PID"
rc=$?
if kill -0 "$GAME_PID" 2>/dev/null; then
    wait "$GAME_PID"
    rc=$?
fi
kill -TERM "$MONITOR_PID" 2>/dev/null || true
wait "$MONITOR_PID" 2>/dev/null || true
printf '[launcher] love_exit_rc=%s date=%s\n' "$rc" "$(date -Iseconds)"
if [ "$rc" -ne 0 ]; then
    {
        printf 'exit_code=%s\n' "$rc"
        tail -120 "$LOG"
        echo '[kernel tail]'
        dmesg | tail -80
    } > "$BALATRO_RGDS_SESSION.crash.txt" 2>&1
fi
sync
exit "$rc"
