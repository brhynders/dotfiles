#!/usr/bin/env bash

# ==========================================
# i3bar - Standalone Bash Status Bar
# ==========================================

# Colors
GREEN="#a6e3a1"
BLUE="#89b4fa"
PURPLE="#cba6f7"
YELLOW="#f9e2af"
PINK="#f5c2e7"
RED="#f38ba8"
TEAL="#94e2d5"
PEACH="#fab387"
WHITE="#ffffff"
GRAY="#6c7086"

# Update interval
INTERVAL=2

# Where the script records its process id, so a key binding can ask for an
# immediate refresh with: pkill -USR1 -F <this file>
PIDFILE="${XDG_RUNTIME_DIR:-/tmp}/statusline.pid"

# ------------------------------------------
# JSON escaping
# ------------------------------------------
json_escape() {
    local s="${1//\\/\\\\}"
    s="${s//\"/\\\"}"
    printf '%s' "$s"
}

# ------------------------------------------
# Battery
# ------------------------------------------
get_battery() {
    local battery
    local capacity
    local status

    for battery in /sys/class/power_supply/BAT*; do
        [[ -f "$battery/capacity" ]] || continue

        capacity=$(<"$battery/capacity")
        status=$(<"$battery/status")

        if [[ "$status" == "Charging" ]]; then
            echo "BAT ${capacity}% +"
        elif [[ "$status" == "Full" ]]; then
            echo "BAT ${capacity}%"
        else
            echo "BAT ${capacity}%"
        fi
        return
    done

    echo "BAT N/A"
}

# ------------------------------------------
# Volume (default output)
# ------------------------------------------
get_volume() {
    # wpctl prints "Volume: 0.55", with " [MUTED]" after it when muted
    local out
    out=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)

    if [[ -z "$out" ]]; then
        echo "VOL N/A"
    elif [[ "$out" == *MUTED* ]]; then
        echo "VOL MUTE"
    else
        awk '{ printf "VOL %.0f%%\n", $2 * 100 }' <<<"$out"
    fi
}

# ------------------------------------------
# Brightness (first backlight)
# ------------------------------------------
get_brightness() {
    local dev
    local cur
    local max

    for dev in /sys/class/backlight/*; do
        [[ -r "$dev/brightness" && -r "$dev/max_brightness" ]] || continue

        cur=$(<"$dev/brightness")
        max=$(<"$dev/max_brightness")
        (( max > 0 )) || continue

        # Rounded to the nearest percent
        echo "BRT $(( (cur * 100 + max / 2) / max ))%"
        return
    done

    echo "BRT N/A"
}

# ------------------------------------------
# WiFi
# ------------------------------------------
get_wifi() {
    local ssid=""

    if command -v iwgetid >/dev/null 2>&1; then
        ssid=$(iwgetid -r 2>/dev/null)
    fi

    if [[ -z "$ssid" ]] && command -v nmcli >/dev/null 2>&1; then
        ssid=$(nmcli -t -f IN-USE,SSID dev wifi 2>/dev/null |
            awk -F: '$1=="*" {sub(/^\*:/, ""); print; exit}')
    fi

    if [[ -n "$ssid" ]]; then
        echo "WIFI $ssid"
    else
        echo "WIFI OFF"
    fi
}

# ------------------------------------------
# RAM
# ------------------------------------------
get_ram() {
    awk '
        /^MemTotal:/ { total=$2 }
        /^MemAvailable:/ { available=$2 }
        END {
            used=total-available
            printf "RAM %.1fG/%.1fG", used/1048576, total/1048576
        }
    ' /proc/meminfo
}

# ------------------------------------------
# CPU
# ------------------------------------------
get_cpu() {
    read -r cpu user nice system idle iowait irq softirq steal _ < /proc/stat

    local total=$((user + nice + system + idle + iowait + irq + softirq + steal))
    local idle_total=$((idle + iowait))

    if [[ -n "${PREV_TOTAL:-}" ]]; then
        local total_diff=$((total - PREV_TOTAL))
        local idle_diff=$((idle_total - PREV_IDLE))

        if (( total_diff > 0 )); then
            CPU_USAGE=$((100 * (total_diff - idle_diff) / total_diff))
        fi
    fi

    PREV_TOTAL=$total
    PREV_IDLE=$idle_total

    CPU_TEXT="CPU ${CPU_USAGE:-0}%"
}

# ------------------------------------------
# Date
# ------------------------------------------
get_date() {
    date '+%m/%d'
}

# ------------------------------------------
# Time (12-hour)
# ------------------------------------------
get_time() {
    date '+%I:%M %p'
}

# ------------------------------------------
# Create JSON block
# ------------------------------------------
make_block() {
    local text="$1"
    local color="$2"

    printf '{"full_text":"%s","color":"%s"}' \
        "$(json_escape "$text")" "$color"
}

# ------------------------------------------
# One round of values, in TEXTS and COLORS
# ------------------------------------------
collect() {
    get_cpu # sets CPU_TEXT; must not run in a subshell, it remembers the last sample
    TEXTS=("$(get_battery)" "$(get_volume)" "$(get_brightness)" "$(get_wifi)" "$(get_ram)" "$CPU_TEXT" "$(get_date)" "$(get_time)")
    COLORS=("$GREEN" "$TEAL" "$PEACH" "$BLUE" "$PURPLE" "$YELLOW" "$PINK" "$RED")
}

CPU_USAGE=0

# SIGUSR1 cuts the wait below short, so the bar redraws straight away
trap : USR1
echo "$$" >"$PIDFILE"

# ------------------------------------------
# i3bar JSON protocol
# ------------------------------------------
echo '{"version":1,"click_events":false}'
echo '['

first=1

while true; do
    collect

    OUTPUT=""
    for i in "${!TEXTS[@]}"; do
        OUTPUT+="${OUTPUT:+,}$(make_block "${TEXTS[i]}" "${COLORS[i]}")"
    done
    OUTPUT="[$OUTPUT]"

    # First update has no comma
    if (( first )); then
        printf '%s\n' "$OUTPUT"
        first=0
    else
        printf ',%s\n' "$OUTPUT"
    fi

    # A signal cannot interrupt a foreground sleep, but it can interrupt wait
    sleep "$INTERVAL" &
    wait "$!"
    kill "$!" 2>/dev/null
done
