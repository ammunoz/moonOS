# moonOS netinstall kickstart, variant B: the native bootc command
# (Anaconda 44+, which runs bootc install to-filesystem).
#
# Injected into Fedora's Everything netinstall ISO by .github/workflows/iso.yml.
# Only the payload is set here; disk, user, time zone and the rest stay
# interactive in Anaconda.
#
# Under evaluation against variant A (moonos-ostreecontainer.ks). Ship this
# one only if an installed system refuses to switch to an unsigned image;
# otherwise updates would not be signature checked. The checks are in
# documents/building.md, "Netinstall ISO".
bootc --source-imgref=registry:ghcr.io/ammunoz/moonos:latest --target-imgref=ghcr.io/ammunoz/moonos:latest

# this install path has been seen to leave files under /etc and /var with the
# wrong SELinux labels
%post --erroronfail
for u in $(awk -F: '$3 >= 1000 && $3 < 60000 && $7 ~ /bin\/bash$/ {print $1}' /etc/passwd); do
    usermod -s /bin/zsh "$u"
done
restorecon -RF /etc /var
%end
