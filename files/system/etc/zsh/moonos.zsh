# The moonOS shell setup for zsh.
#
# This file is sourced from /etc/zshrc, which zsh reads for every
# interactive shell, so it applies to every account - the ones created
# before the image was built as well as the ones created after it.
#
# A user's own ~/.zshrc is read after this, so anything set here can be
# overridden there.

# The starship prompt.
#
# starship's init is idempotent - it registers its hooks with add-zsh-hook,
# which does not add the same function twice - so running it again in a
# ~/.zshrc is harmless.
if (( $+commands[starship] )); then
	eval "$(starship init zsh)"
fi

# Use the prompt theme the image ships, unless the user has a config of
# their own. starship has no system-wide configuration path, so this is
# how the theme reaches every account.
if [[ -z "${STARSHIP_CONFIG:-}" && ! -f "${XDG_CONFIG_HOME:-$HOME/.config}/starship.toml" ]]; then
	export STARSHIP_CONFIG=/usr/share/moonos/starship.toml
fi

# Type-ahead completion: the completion menu appears while you type, Tab
# inserts the top match and the arrow keys pick another one.
#
# It replaces zsh's own completion setup, so it must not be combined with
# a compinit call.
#
# zsh-autocomplete 26.08 autoloads its async helper from the z-async folder
# inside the plugin, and Terra's package has shipped without it: every
# completion then prints "z-async: function definition file not found".
# Load the plugin only when the helper is there (or when a release no longer
# uses that folder); otherwise zsh's own Tab completion stays in place.
_moonos_ac=/usr/share/zsh-autocomplete
if [[ -r $_moonos_ac/zsh-autocomplete.plugin.zsh ]] &&
	{ [[ -r $_moonos_ac/z-async/z-async ]] ||
		[[ ! -r $_moonos_ac/Functions/Init/.autocomplete__async ]] ||
		[[ "$(<$_moonos_ac/Functions/Init/.autocomplete__async)" != *'~autocomplete/z-async'* ]] }; then
	source $_moonos_ac/zsh-autocomplete.plugin.zsh
else
	autoload -Uz compinit && compinit
fi
unset _moonos_ac

# zoxide: `z dir` jumps to a frequently used directory, `zi` picks one with
# fzf.
if (( $+commands[zoxide] )); then
	eval "$(zoxide init zsh)"
fi

# fzf key bindings: Ctrl+R searches the history (this replaces
# zsh-autocomplete's Ctrl+R, which is why it comes after the block above),
# Ctrl+T inserts a file path and Alt+C changes into a directory.
if [[ -r /usr/share/fzf/shell/key-bindings.zsh ]]; then
	source /usr/share/fzf/shell/key-bindings.zsh
fi

# btop replaces htop; the alias only covers interactive shells.
if (( $+commands[btop] )); then
	alias htop=btop
fi

# history, for every account
HISTFILE=${HISTFILE:-$HOME/.zsh_history}
HISTSIZE=100000
SAVEHIST=100000
setopt SHARE_HISTORY HIST_IGNORE_ALL_DUPS HIST_SAVE_NO_DUPS HIST_REDUCE_BLANKS HIST_IGNORE_SPACE
setopt NO_BEEP

for k in '^[[H' '^[OH' '^[[1~'; do bindkey "$k" beginning-of-line; done
for k in '^[[F' '^[OF' '^[[4~'; do bindkey "$k" end-of-line; done
bindkey '^[[3~' delete-char
bindkey '^[[1;5D' backward-word
bindkey '^[[1;5C' forward-word
unset k

# the gcr SSH agent's socket, for shells that did not inherit the environment
if [[ -z "${SSH_AUTH_SOCK:-}" && -S "${XDG_RUNTIME_DIR:-}/gcr/ssh" ]]; then
	export SSH_AUTH_SOCK="${XDG_RUNTIME_DIR}/gcr/ssh"
fi
