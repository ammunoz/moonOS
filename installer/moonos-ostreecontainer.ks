# moonOS netinstall kickstart, variant A: ostreecontainer + bootc switch.
#
# Injected into Fedora's Everything netinstall ISO by .github/workflows/iso.yml.
# Only the payload is set here; disk, user, time zone and the rest stay
# interactive in Anaconda.
#
# The installer has no copy of the moonOS signing key, so the pull during
# installation is unverified. The %post step then moves the installed system
# onto the signed transport, so every update after installation is checked
# against the policy and key the image ships (the recipe's signing module).
ostreecontainer --url=ghcr.io/ammunoz/moonos:latest --transport=registry --no-signature-verification

%post --erroronfail
for u in $(awk -F: '$3 >= 1000 && $3 < 60000 && $7 ~ /bin\/bash$/ {print $1}' /etc/passwd); do
    usermod -s /bin/zsh "$u"
done
bootc switch --mutate-in-place --enforce-container-sigpolicy --transport registry ghcr.io/ammunoz/moonos:latest
%end
