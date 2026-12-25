# The gcr SSH agent's socket, for login shells that did not inherit the
# environment from the user manager; /usr/lib/environment.d sets the same
# for graphical sessions. Anything the user sets is left alone.
if [ -z "${SSH_AUTH_SOCK:-}" ] && [ -S "${XDG_RUNTIME_DIR:-}/gcr/ssh" ]; then
	export SSH_AUTH_SOCK="${XDG_RUNTIME_DIR}/gcr/ssh"
fi
