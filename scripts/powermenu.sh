#!/usr/bin/env bash
# The "power" tab of rofi (see launcher.sh). rofi runs this with no argument
# to get the entries to list, then again with the entry that was picked.

if [[ -z ${1:-} ]]; then
	printf '\0no-custom\x1ftrue\n'
	# An icon can be a file: our own, since icon themes draw these dark.
	icons=$HOME/.config/rofi/icons
	printf "%s\\0icon\\x1f$icons/%s.svg\\n" \
		Lock lock Suspend suspend 'Log out' logout Reboot reboot 'Shut down' shutdown
	exit
fi

# rofi stays open for as long as something holds this script's output.
exec >/dev/null 2>&1

case $1 in
	Lock) swaylock -f -i ~/.backgrounds/snowy-castle.png -s fill ;;
	Suspend) systemctl suspend ;;
	'Log out') swaymsg exit ;;
	Reboot) systemctl reboot ;;
	'Shut down') systemctl poweroff ;;
esac
