# moonOS netinstall kickstart, variant A with a verified pull. EXPERIMENTAL.
#
# Same as moonos-ostreecontainer.ks, except the image Anaconda pulls during
# installation is checked against the moonOS signing key. Built on request as
# moonos-netinstall-signed.iso, but not the default yet: it replaces
# moonos-ostreecontainer.ks only after a VM test shows that
#   1. an install from :latest succeeds, and
#   2. an install pointed at an unsigned tag (a PR build) fails.
#
# %pre runs in the live installer environment, before any target exists, so
# the files it writes are the container policy the installer's own pull
# uses. That is what makes the pull verified; no --nochroot is involved.
ostreecontainer --url=ghcr.io/ammunoz/moonos:latest --transport=registry

%pre --erroronfail
mkdir -p /etc/pki/containers /etc/containers/registries.d

# the contents of cosign.pub in the repository root
cat > /etc/pki/containers/moonos.pub <<'KEY'
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEi4wGwJW2DlUCJDZUpw1gQHR7uvCX
MiBUfrhs1aVoK60Hvj8bcLH7rWKrbDXmZZHfjYlWXWLWqsRnBaM/X0ki8w==
-----END PUBLIC KEY-----
KEY

# fetch the cosign signatures from the registry as OCI attachments
cat > /etc/containers/registries.d/moonos.yaml <<'YAML'
docker:
  ghcr.io/ammunoz/moonos:
    use-sigstore-attachments: true
YAML

# moonOS must be signed by that key; anything else the installer pulls
# keeps the installer's default behaviour
cat > /etc/containers/policy.json <<'JSON'
{
    "default": [{ "type": "insecureAcceptAnything" }],
    "transports": {
        "docker": {
            "ghcr.io/ammunoz/moonos": [
                {
                    "type": "sigstoreSigned",
                    "keyPath": "/etc/pki/containers/moonos.pub",
                    "signedIdentity": { "type": "matchRepository" }
                }
            ]
        },
        "docker-daemon": { "": [{ "type": "insecureAcceptAnything" }] }
    }
}
JSON
%end

%post --erroronfail
for u in $(awk -F: '$3 >= 1000 && $3 < 60000 && $7 ~ /bin\/bash$/ {print $1}' /etc/passwd); do
    usermod -s /bin/zsh "$u"
done
bootc switch --mutate-in-place --enforce-container-sigpolicy --transport registry ghcr.io/ammunoz/moonos:latest
%end
