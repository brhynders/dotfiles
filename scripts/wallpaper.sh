#!/usr/bin/env bash
# wallpaper [IMAGE]: make IMAGE the wallpaper and recolour everything from it
# with matugen. IMAGE is a path, or the name of a file in ~/.backgrounds.
# Without IMAGE the current wallpaper is applied again (the first one in
# ~/.backgrounds if there is none yet), which regenerates the colours.
#
# Also the "wallpaper" tab of rofi, which runs this with no argument to get
# the entries to list, then again with the entry that was picked.

DIR=$HOME/.backgrounds
# A link to the wallpaper in use. This is what sway shows, and how the choice
# is remembered.
CURRENT=${XDG_STATE_HOME:-$HOME/.local/state}/wallpaper
# What swaylock shows: the wallpaper with a line of text drawn on it, since
# swaylock cannot draw text itself.
LOCKSCREEN=${CURRENT%/*}/lockscreen
LOCK_TEXT='Screen is locked'

if [[ -n ${ROFI_RETV:-} && -z ${1:-} ]]; then
	printf '\0no-custom\x1ftrue\n'
	printf '\0theme\x1felement-icon { size: 4em; }\n' # thumbnails, not icons
	for img in "$DIR"/*; do
		printf '%s\0icon\x1f%s\n' "${img##*/}" "$img"
	done
	exit
fi

# rofi stays open for as long as something holds this script's output.
[[ -n ${ROFI_RETV:-} ]] && exec >/dev/null 2>&1

if [[ -z ${1:-} ]]; then
	img=$(readlink -e "$CURRENT") || for img in "$DIR"/*; do break; done
elif [[ -f $1 ]]; then
	img=$(realpath "$1")
else
	img=$DIR/$1
fi
[[ -f $img ]] || { printf 'wallpaper: no such image: %s\n' "${1:-$DIR/*}" >&2; exit 1; }

mkdir -p "${CURRENT%/*}"
ln -sfn "$img" "$CURRENT"
matugen image "$img" || exit

# The text sits above the middle, clear of the ring swaylock draws there, and
# is sized from the image so it looks the same on any wallpaper. White with a
# dark outline, to stay readable on a light image.
h=$(magick identify -format %h "$img[0]")
magick "$img[0]" -font "$(fc-match -f '%{file}' sans:bold)" -pointsize $((h / 18)) -gravity center \
	-fill none -stroke '#000000a0' -strokewidth $((h / 120)) -annotate +0-$((h / 5)) "$LOCK_TEXT" \
	-fill white -stroke none -annotate +0-$((h / 5)) "$LOCK_TEXT" \
	"jpg:$LOCKSCREEN" || ln -sfn "$img" "$LOCKSCREEN" # no text beats no picture

# Outside sway there is nothing to redraw: it reads the new files when it starts.
if [[ -n ${SWAYSOCK:-} ]]; then
	swaymsg "output * bg '$img' fill"
	swaymsg reload
fi
