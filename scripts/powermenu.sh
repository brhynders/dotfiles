#!/usr/bin/env bash
# The "power" tab of rofi (see launcher.sh). rofi runs this with no argument
# to get the entries to list, then again with the entry that was picked.

case ${1:-} in
	'')
		printf '\0no-custom\x1ftrue\n'
		printf '%s\n' Lock Suspend 'Log out' Reboot 'Shut down'
		exit
		;;
esac

# rofi stays open for as long as something holds this script's output.
exec >/dev/null 2>&1

case $1 in
	Lock) swaylock -f -i ~/.backgrounds/snowy-castle.png -s fill ;;
	Suspend) systemctl suspend ;;
	'Log out') swaymsg exit ;;
	Reboot) systemctl reboot ;;
	'Shut down') systemctl poweroff ;;
esac
