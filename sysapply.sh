#!/usr/bin/env bash
# sysapply.sh: make this machine match the dotfiles repo this script lives in.
#
#   system.ini   [packages], [services] and [user_services] are lists of names.
#                [setup] is lines of shell, each one "is it done? || do it".
#                A section tagged [packages @laptop] only counts on the
#                machine named laptop.
#   home/        a mirror of ~. Every file is linked into place. A file named
#                x@laptop is linked as x, on laptop only, and wins over a plain x.
#
# Nothing is remembered between runs. Packages that system.ini does not name
# are removed (pacman asks first). Services are enabled, never disabled.
# Links into home/ that no longer belong are deleted.

set -euo pipefail

repo=$HOME/dotfiles
host=$(uname -n)

# run CMD...: show the command, then run it.
run() {
	echo "  $*"
	"$@"
}

# ---- system.ini: collect the lines of each section --------------------------

declare -A want=([packages]="" [setup]="" [services]="" [user_services]="")
section=skip
while read -r line; do
	line=${line%%#*}
	if [[ $line =~ ^\[([a-z_]+)(\ @(.+))?\]$ ]]; then
		section=${BASH_REMATCH[1]}
		tag=${BASH_REMATCH[3]:-}
		[[ -z $tag || $tag == "$host" ]] || section=skip # another machine's
	else
		want[$section]+=$line$'\n'
	fi
done <"$repo/system.ini"

# ---- packages ---------------------------------------------------------------

wanted=$(printf '%s\n' ${want[packages]} | sort -u)
missing=$(comm -23 <(echo "$wanted") <(pacman -Qq | sort))   # wanted, not installed
claim=$(comm -12 <(echo "$wanted") <(pacman -Qqd | sort))    # wanted, here as a dependency
unlisted=$(comm -13 <(echo "$wanted") <(pacman -Qqe | sort)) # installed by hand, not wanted

[[ -z $claim ]] || run sudo pacman -D --asexplicit $claim
# Unlisted packages become dependencies; then everything that nothing needs goes.
[[ -z $unlisted ]] || run sudo pacman -D --asdeps $unlisted
unneeded=$(pacman -Qdtq || true)
[[ -z $unneeded ]] || run sudo pacman -Rns $unneeded || true # answering no is fine
[[ -z $missing ]] || run yay -S --needed --noconfirm $missing

# ---- setup: after the packages are there, before the services start ---------

eval "${want[setup]}"

# ---- services ---------------------------------------------------------------

for unit in ${want[services]}; do
	systemctl is-enabled -q "$unit" 2>/dev/null || run sudo systemctl enable --now "$unit"
done
for unit in ${want[user_services]}; do
	systemctl --user is-enabled -q "$unit" 2>/dev/null || run systemctl --user enable --now "$unit"
done

# ---- files ------------------------------------------------------------------

# links[destination]=source. Sorted, x comes before x@host, so the host's own
# file is seen second and takes the destination over.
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

# Links into home/ that this run did not ask for: delete them, and the
# folders that leaves empty.
while read -r link; do
	[[ -n ${links[$link]:-} ]] && continue
	# Only links that mirror their own place are ours: ~/x -> home/x or home/x@host.
	[[ $(readlink "$link") =~ ^"$repo/home/${link#"$HOME/"}"(@[A-Za-z0-9_-]+)?$ ]] || continue
	run rm "$link"
	rmdir -p --ignore-fail-on-non-empty "${link%/*}"
done < <(find "$HOME" -xdev -type l -lname "$repo/home/*" 2>/dev/null)
