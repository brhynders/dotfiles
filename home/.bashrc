#
# ~/.bashrc
#

# If not running interactively, don't do anything
[[ $- != *i* ]] && return

alias ls='ls --color=auto'
alias grep='grep --color=auto'
alias ff='fastfetch'

sysa() {
    ~/dotfiles/sysapply.sh
    ~/.config/rofi/wallpaper
}

sysp() {
    pushd ~/dotfiles >/dev/null || return
    git pull origin master && sysa
    popd >/dev/null
}

syss() {
    pushd ~/dotfiles >/dev/null || return
    git add .
    git commit -m "updated dotfiles"
    git push origin master
    popd >/dev/null
}

export PATH="$HOME/.local/bin:$PATH"
export EDITOR="vim"
export BROWSER="firefox"

# Prompt: the directory, the git branch (with * when something is uncommitted)
# and a mark that turns red when the last command failed, with an empty line
# above to set it apart from the last output. The colours are the terminal's
# own, which matugen generates from the wallpaper.
PROMPT_DIRTRIM=3 # show at most the last three folders
prompt() {
	local failed=$? blue='\[\e[1;34m\]' purple='\[\e[35m\]' off='\[\e[0m\]'
	local mark='\[\e[1;36m\]'
	((failed)) && mark='\[\e[1;31m\]'
	# The branch is shown through a variable, not pasted into PS1, so that
	# nothing in its name is run as part of the prompt.
	PROMPT_BRANCH=$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null)
	if [[ -n $PROMPT_BRANCH && -n $(git status --porcelain 2>/dev/null | head -c1) ]]; then
		PROMPT_BRANCH+='*'
	fi
	local branch=
	[[ -n $PROMPT_BRANCH ]] && branch="$purple\${PROMPT_BRANCH}$off "
	PS1="${PROMPT_SEEN:+\n}$blue\w$off $branch$mark❯$off "
	PROMPT_SEEN=1 # no empty line above the very first prompt
}
PROMPT_COMMAND=prompt
# An emptied screen needs no empty line above its first prompt either.
clear() { command clear "$@" && PROMPT_SEEN=; }
