# The moonOS defaults for a new account.
#
# The prompt, the type-ahead completion and the shell history options are
# set up system-wide in /etc/zsh/moonos.zsh, which zsh reads before this
# file, so they are not repeated here. Use this file for your own settings.
#
# Note that there is no compinit call here: the type-ahead completion
# takes over zsh's completion system, and the two do not go together.
# When the type-ahead plugin cannot load, /etc/zsh/moonos.zsh runs compinit
# itself.
