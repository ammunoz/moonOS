#!/usr/bin/env bash
#
# Install the prebuilt kernel modules from Universal Blue's akmods bundle.
#
# The bundle holds modules prebuilt for the exact kernel of this base image, so
# neither a compiler nor kernel-devel ever ends up in the image. This module
# downloads and signature-verifies the exact bundle for our kernel itself; it
# does not use BlueBuild's moving main-<major> mount.
#
# Only x86_64 is supported. The bundle tag format is shared with
# scripts/resolve-base.py; keep the two in step.
#
# This module replaces the built-in akmods script, which installs through
# rpm-ostree and detours via RPM Fusion. Here dnf5 does the work.

set -euo pipefail

: "${OS_VERSION:?is not set; BlueBuild exports it to modules}"
AKMODS_REPOSITORY="ghcr.io/ublue-os/akmods"
# Universal Blue's signing key for the bundle image, pinned in this repository.
COSIGN_KEY="${MODULE_DIRECTORY:-/tmp/modules}/kernel-modules/cosign.pub"

mapfile -t kernels < <(rpm -q kernel-core --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n')
if [[ "${#kernels[@]}" -ne 1 || "${kernels[0]}" != *.x86_64 ]]; then
	echo "ERROR: expected exactly one x86_64 kernel-core, found: ${kernels[*]}" >&2
	exit 1
fi
image_kernel="${kernels[0]}"
# Same tag format as scripts/resolve-base.py.
bundle_ref="${AKMODS_REPOSITORY}:main-${OS_VERSION}-${image_kernel}"

# Deleted in this same RUN: anything left here would stay in the image layer.
work="$(mktemp -d /tmp/kernel-modules.XXXXXX)"
trap 'rm -rf "${work}"' EXIT
mkdir -p "${work}/registries.d" "${work}/bundle"

cat >"${work}/policy.json" <<EOF
{
  "default": [{"type": "reject"}],
  "transports": {"docker": {"${AKMODS_REPOSITORY}": [{
    "type": "sigstoreSigned",
    "keyPath": "${COSIGN_KEY}",
    "signedIdentity": {"type": "matchRepository"}
  }]}}
}
EOF
cat >"${work}/registries.d/akmods.yaml" <<EOF
docker:
  ${AKMODS_REPOSITORY}:
    use-sigstore-attachments: true
EOF

echo "Fetching ${bundle_ref}"
if ! skopeo --policy "${work}/policy.json" --registries.d "${work}/registries.d" \
	copy --retry-times 3 "docker://${bundle_ref}" "dir:${work}/image"; then
	echo "ERROR: could not fetch or verify ${bundle_ref}." >&2
	echo "       Tag not found: run scripts/resolve-base.py to find a base image that" >&2
	echo "       has a bundle. Signature rejected: Universal Blue may have rotated its" >&2
	echo "       cosign key; see documents/kernel-modules.md before changing cosign.pub." >&2
	exit 1
fi

# Take the layer names from the manifest: the directory also holds the config blob.
mapfile -t layers < <(jq -er '.layers[].digest | sub("^sha256:"; "")' "${work}/image/manifest.json")
if [[ "${#layers[@]}" -eq 0 ]]; then
	echo "ERROR: ${bundle_ref} has no layers" >&2
	exit 1
fi
for layer in "${layers[@]}"; do
	tar --no-same-owner -xf "${work}/image/${layer}" -C "${work}/bundle" rpms
done
BUNDLE="${work}/bundle/rpms"

# The kernel modules themselves.
KMODS=(
	"${BUNDLE}"/kmods/kmod-xone-*.rpm
	"${BUNDLE}"/kmods/kmod-xpadneo-*.rpm
	"${BUNDLE}"/kmods/kmod-v4l2loopback-*.rpm
	"${BUNDLE}"/kmods/kmod-openrazer-*.rpm
	# Broadcom wl: off, all supported hardware is Intel. Uncomment both wl
	# lines (here and in COMMON) to support Broadcom cards. iwd does not work
	# with wl, so those cards also need NetworkManager's wpa_supplicant
	# backend again (see select-wifi-backend in the git history).
	# "${BUNDLE}"/kmods/kmod-wl-*.rpm
)

# Their userspace: modprobe and udev rules, the v4l2loopback control tool,
# and so on.
COMMON=(
	"${BUNDLE}"/common/xone-kmod-common-*.rpm
	# xpadneo 0.10.6 renamed the userspace package from xpadneo-kmod-common
	# to xpadneo (which still provides xpadneo-kmod-common); older bundles
	# the resolver may fall back to still carry the old name.
	"${BUNDLE}"/common/xpadneo-[k0-9]*.rpm
	"${BUNDLE}"/common/v4l2loopback-*.rpm
	"${BUNDLE}"/common/openrazer-*.rpm
	# Broadcom wl: see the note in KMODS.
	# "${BUNDLE}"/common/broadcom-wl-*.rpm
)

# The certificate the modules were signed with. It lives in the addons
# package, which also drops three repository files into /etc/yum.repos.d
# that we do not want in the image, so take the file out of the package
# instead of installing the package.
ADDONS=("${BUNDLE}"/ublue-os/ublue-os-akmods-addons-*.rpm)
CERT_PATH="./etc/pki/akmods/certs/akmods-ublue.der"

for rpm in "${KMODS[@]}" "${COMMON[@]}" "${ADDONS[@]}"; do
	if [[ ! -f "${rpm}" ]]; then
		echo "ERROR: ${rpm} is not in the akmods bundle" >&2
		exit 1
	fi
done

# The modules are built against exactly one kernel, named in the
# "kernel-uname-r" requirement of the module packages. The bundle tag already
# names the image kernel, but this assertion must stay: no other check compares
# the bundle's contents with its tag.
bundle_kernel="$(rpm -qp --requires "${KMODS[0]}" 2>/dev/null | grep -oE 'kernel-uname-r = .*' | head -1 | cut -d' ' -f3 || true)"

if [[ -z "${bundle_kernel}" ]]; then
	echo "ERROR: could not determine the bundle kernel version" >&2
	exit 1
fi

if [[ "${image_kernel}" != "${bundle_kernel}" ]]; then
	echo "ERROR: the bundle's contents do not match its tag: ${bundle_ref}" >&2
	echo "       expects ${image_kernel}, but its modules were built for ${bundle_kernel}" >&2
	exit 1
fi

# The certificate goes in first: a mismatch stops the build before any
# package is installed.
echo "Installing the akmods signing certificate"
if ! command -v cpio >/dev/null 2>&1; then
	echo "ERROR: cpio is not available, cannot extract ${CERT_PATH}" >&2
	exit 1
fi
cd /
rpm2cpio "${ADDONS[0]}" | cpio -idm --quiet "${CERT_PATH}" || true
if [[ ! -f "/etc/pki/akmods/certs/akmods-ublue.der" ]]; then
	echo "ERROR: the akmods signing certificate was not extracted" >&2
	exit 1
fi

# Universal Blue's module-signing certificate is what users enrol in their
# firmware's MOK. Pin it, so a changed or tampered certificate stops the
# build instead of reaching users. The SHA-256 of a DER certificate is its
# SHA-256 fingerprint (what `openssl x509 -fingerprint -sha256` prints).
# When Universal Blue rotates the key, see documents/kernel-modules.md.
EXPECTED_FP="4E5C68474CB133FD8984D9599762CECE9100C3E6CD8A9709AEAABD85DD9E70D1"
actual_fp="$(sha256sum /etc/pki/akmods/certs/akmods-ublue.der | cut -d' ' -f1 | tr 'a-f' 'A-F')"
if [[ "${actual_fp}" != "${EXPECTED_FP}" ]]; then
	echo "ERROR: akmods certificate fingerprint ${actual_fp} does not match the pinned ${EXPECTED_FP}" >&2
	exit 1
fi

echo "Installing kernel modules for ${image_kernel}:"
printf '  %s\n' "${KMODS[@]}" "${COMMON[@]}"

dnf5 -y install "${KMODS[@]}" "${COMMON[@]}"

exit 0
