# show the deployment, kernel, Secure Boot key and image signature state
[group('system')]
status:
    #!/usr/bin/bash
    set -euo pipefail
    echo "== Deployments"
    # bootc status needs root; rpm-ostree status reads the same deployments
    # without it
    rpm-ostree status
    echo
    echo "== Kernel"
    uname -r
    echo
    echo "== Kernel module signing key"
    cert=/etc/pki/akmods/certs/akmods-ublue.der
    if [[ "$(mokutil --sb-state 2>/dev/null)" != *enabled* ]]; then
        echo "Secure Boot is off; the key is not needed."
    else
        # --test-key exits 0 when the key is enrolled (in the MOK or db),
        # 1 when it is not, and something else when it cannot tell
        rc=0
        mokutil --test-key "$cert" >/dev/null 2>&1 || rc=$?
        case "$rc" in
            0) echo "Enrolled." ;;
            1) echo "Not enrolled. Run 'moon enroll-mok', then reboot." ;;
            *) echo "Could not check (mokutil exit code $rc)." ;;
        esac
    fi
    echo
    echo "== Image"
    ref="$(rpm-ostree status --json 2>/dev/null | jq -r '.deployments[] | select(.booted == true) | ."container-image-reference" // empty')" || ref=""
    echo "${ref:-unknown}"
    if [[ "$ref" != ostree-image-signed:* ]]; then
        echo "WARNING: updates to this deployment are not signature-checked."
        echo "See 'Verifying the signature' in the moonOS README to switch to the signed image."
    fi

# stage the kernel module signing key for enrolment in the MOK
[group('system')]
enroll-mok:
    sudo /usr/libexec/moonos/enroll-akmods-key

# go back to the previous deployment at the next boot
[group('system')]
rollback:
    sudo bootc rollback
    @echo "Reboot to use the previous deployment."

# open the CUPS printer setup in the browser (log in with an administrator account to add a printer)
[group('system')]
printers:
    xdg-open http://localhost:631/admin

# list the package changes between the booted and the staged or previous deployment
[group('system')]
changelog:
    rpm-ostree db diff

# let this account configure Razer devices (adds it to plugdev)
[group('system')]
razer:
    #!/usr/bin/bash
    set -euo pipefail
    if ! grep -q '^plugdev:' /etc/group; then
        if [ ! -f /usr/lib/group ] || ! grep -q '^plugdev:' /usr/lib/group; then
            echo "No plugdev group found (looked in /etc/group and /usr/lib/group)." >&2
            exit 1
        fi
        grep '^plugdev:' /usr/lib/group | sudo tee -a /etc/group >/dev/null
    fi
    sudo usermod -aG plugdev "$USER"
    echo "Log out and back in for this to take effect."

# open a firewalld service (for example kdeconnect or ssh) permanently
[group('system')]
firewall service:
    #!/usr/bin/bash
    set -euo pipefail
    echo "This opens the firewalld service '$1' in the default zone, permanently."
    read -r -p "Continue? [y/N] " answer
    [[ "$answer" == [yY]* ]] || exit 0
    sudo firewall-cmd --permanent --add-service="$1"
    sudo firewall-cmd --reload
