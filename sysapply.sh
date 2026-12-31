#!/usr/bin/env bash
# Make this machine match the dotfiles repo: link files, sync packages, enable services.

set -euo pipefail

repo=$HOME/dotfiles
host=$(uname -n)

# Run - show a command, then run it
run() {
	echo "  $*"
	"$@"
}

# Config - read system.ini into want[section], skipping sections tagged @another-host
declare -A want=([packages]="" [services]="")
section=skip
while read -r line; do
	line=${line%%#*}
	if [[ $line =~ ^\[([a-z_]+)(\ ?@(.+))?\]$ ]]; then
		section=${BASH_REMATCH[1]}
		tag=${BASH_REMATCH[3]:-}
		[[ -z $tag || $tag == "$host" ]] || section=skip
	else
		want[$section]+=$line$'\n'
	fi
done <"$repo/system.ini"

# Files - link everything in home/ into ~ (x@host wins over x on that host), then remove stale links
declare -A links=()
while read -r src; do
	dest=$HOME/${src#"$repo/home/"}
	if [[ $dest =~ ^(.*)@([A-Za-z0-9_-]+)$ ]]; then
		[[ ${BASH_REMATCH[2]} == "$host" ]] || continue
		dest=${BASH_REMATCH[1]}
	fi
	links[$dest]=$src
done < <(find "$repo/home" -type f | LC_ALL=C sort)

for dest in "${!links[@]}"; do
	[[ $(readlink "$dest") == "${links[$dest]}" ]] && continue
	[[ -d ${dest%/*} ]] || run mkdir -p "${dest%/*}"
	run ln -sfn "${links[$dest]}" "$dest"
done

while read -r link; do
	[[ -n ${links[$link]:-} ]] && continue
	[[ $(readlink "$link") =~ ^"$repo/home/${link#"$HOME/"}"(@[A-Za-z0-9_-]+)?$ ]] || continue
	run rm "$link"
	rmdir -p --ignore-fail-on-non-empty "${link%/*}"
done < <(find "$HOME" -xdev -type l -lname "$repo/home/*" 2>/dev/null)

# Packages - install what system.ini lists, remove what it does not (pacman asks first)
wanted=$(printf '%s\n' ${want[packages]} | sort -u)
missing=$(comm -23 <(echo "$wanted") <(pacman -Qq | sort))
claim=$(comm -12 <(echo "$wanted") <(pacman -Qqd | sort))
unlisted=$(comm -13 <(echo "$wanted") <(pacman -Qqe | sort))

[[ -z $claim ]] || run sudo pacman -D --asexplicit $claim
[[ -z $unlisted ]] || run sudo pacman -D --asdeps $unlisted
unneeded=$(pacman -Rsu --print --print-format %n $(pacman -Qqd) 2>/dev/null | grep -xFf <(pacman -Qq) || true)
[[ -z $unneeded ]] || run sudo pacman -Rns $unneeded || true
[[ -z $missing ]] || run yay -S --needed --noconfirm $missing

# Services - enable and start the listed units (*unit is a user unit); never disable any
read -ra units <<<"${want[services]//$'\n'/ }"
for unit in "${units[@]}"; do
	[[ $unit == \** ]] && ctl="systemctl --user" || ctl="sudo systemctl"
	${ctl#sudo } is-enabled -q "${unit#\*}" 2>/dev/null || run $ctl enable --now "${unit#\*}"
done
