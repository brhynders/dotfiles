#!/usr/bin/env bash
# The "projects" tab of rofi. rofi runs this with no argument to get the
# entries to list (every folder in ~/Projects), then again with the entry
# that was picked, which is opened in the editor.

DIR=$HOME/Projects

if [[ -z ${1:-} ]]; then
	printf '\0no-custom\x1ftrue\n'
	shopt -s nullglob
	for project in "$DIR"/*/; do
		project=${project%/}
		printf '%s\0icon\x1f%s\n' "${project##*/}" "$HOME/.config/rofi/icons/folder.svg"
	done
	exit
fi

# rofi stays open for as long as something holds this script's output.
exec >/dev/null 2>&1

[[ -d $DIR/$1 ]] && setsid -f foot -D "$DIR/$1" ttt "$DIR/$1"
