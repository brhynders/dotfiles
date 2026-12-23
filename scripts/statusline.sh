#!/usr/bin/env bash
# Status line for swaybar: one line of plain text per update, parts joined
# with " / ". The icons are Nerd Font glyphs (ttf-nerd-fonts-symbols), written
# as \u escapes so this file stays plain ASCII.

INTERVAL=2

# Where the script records its process id, so a key binding can ask for an
# immediate refresh with: pkill -USR1 -F <this file>
PIDFILE=${XDG_RUNTIME_DIR:-/tmp}/statusline.pid

I_BAT=(  $'\uf244' $'\uf243' $'\uf242' $'\uf241' $'\uf240' ) # empty .. full
I_CHARGE=$'\uf0e7'
I_VOL=$'\uf028'
I_MUTE=$'\uf026'
I_BRT=$'\uf185'
I_WIFI=$'\uf1eb'
I_RAM=$'\U000f035b'
I_CPU=$'\uf2db'
I_DATE=$'\uf073'
I_TIME=$'\uf017'

# Each get_* sets REPLY, to "" when there is nothing to show (no battery,
# no backlight), and that part is then left out of the line.

get_battery() {
	local bat capacity
	REPLY=
	for bat in /sys/class/power_supply/BAT*; do
		[[ -f $bat/capacity ]] || continue
		capacity=$(<"$bat/capacity")
		REPLY="${I_BAT[capacity * 4 / 100]} $capacity%"
		[[ $(<"$bat/status") == Charging ]] && REPLY+=" $I_CHARGE"
		return
	done
}

get_volume() {
	# wpctl prints "Volume: 0.55", with " [MUTED]" after it when muted
	local out
	REPLY=
	out=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null) || return
	if [[ $out == *MUTED* ]]; then
		REPLY="$I_MUTE mute"
	else
		REPLY="$I_VOL $(awk '{ printf "%.0f%%", $2 * 100 }' <<<"$out")"
	fi
}

get_brightness() {
	local dev cur max
	REPLY=
	for dev in /sys/class/backlight/*; do
		[[ -r $dev/brightness && -r $dev/max_brightness ]] || continue
		cur=$(<"$dev/brightness")
		max=$(<"$dev/max_brightness")
		(( max > 0 )) || continue
		REPLY="$I_BRT $(( (cur * 100 + max / 2) / max ))%" # rounded
		return
	done
}

get_wifi() {
	local ssid
	ssid=$(nmcli -t -f IN-USE,SSID dev wifi 2>/dev/null |
		awk -F: '$1=="*" { sub(/^\*:/, ""); print; exit }')
	REPLY="$I_WIFI ${ssid:-off}"
}

get_ram() {
	REPLY="$I_RAM $(awk '
		/^MemTotal:/ { total = $2 }
		/^MemAvailable:/ { available = $2 }
		END { printf "%.1fG", (total - available) / 1048576 }
	' /proc/meminfo)"
}

# Usage since the previous call, so the first one reads 0%.
get_cpu() {
	local _ user nice system idle iowait irq softirq steal total idle_total
	read -r _ user nice system idle iowait irq softirq steal _ </proc/stat
	total=$((user + nice + system + idle + iowait + irq + softirq + steal))
	idle_total=$((idle + iowait))
	if (( total > ${PREV_TOTAL:-total} )); then
		CPU_USAGE=$(( 100 * (total - PREV_TOTAL - idle_total + PREV_IDLE) / (total - PREV_TOTAL) ))
	fi
	PREV_TOTAL=$total
	PREV_IDLE=$idle_total
	REPLY="$I_CPU ${CPU_USAGE:-0}%"
}

get_date() { REPLY="$I_DATE $(date '+%b %d')"; }
get_time() { REPLY="$I_TIME $(date '+%I:%M %p')"; }

# SIGUSR1 cuts the wait below short, so the bar redraws straight away
trap : USR1
echo "$$" >"$PIDFILE"

while true; do
	line=
	for part in battery volume brightness wifi ram cpu date time; do
		"get_$part"
		[[ -n $REPLY ]] && line+="${line:+ / }$REPLY"
	done
	printf '%s \n' "$line"

	# A signal cannot interrupt a foreground sleep, but it can interrupt wait
	sleep "$INTERVAL" &
	wait "$!"
	kill "$!" 2>/dev/null
done
