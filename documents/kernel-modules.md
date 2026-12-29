# Kernel modules

moonOS ships the kernel modules that desktop users actually need — gamepad
drivers, virtual cameras, Razer device support — but does not compile them.

## Why they are prebuilt

The modules are prebuilt by Universal Blue for the exact kernel of the base
image, so the image needs neither a compiler nor `kernel-devel`. The price is
that the modules only work on the kernel they were built for.

| Module | For |
|---|---|
| `xone` | Xbox One controllers over USB |
| `xpadneo` | Xbox One controllers over Bluetooth |
| `v4l2loopback` | virtual cameras |
| `openrazer` | Razer devices (with the daemon from Terra) |
| `wl` | Broadcom wireless cards — off: its two lines in `modules/kernel-modules/kernel-modules.sh` are commented out. Uncommenting them needs NetworkManager's `wpa_supplicant` Wi-Fi backend as well, since iwd does not work with `wl` |

## How they get installed

The recipe uses a local module of type `kernel-modules`, so BlueBuild runs
[`modules/kernel-modules/kernel-modules.sh`](../modules/kernel-modules/kernel-modules.sh).
The script downloads and signature-verifies the exact bundle for the image's
kernel itself, then installs the packages with `dnf5`. It does not use
BlueBuild's moving `main-<major>` bundle mount, and it replaces the built-in
`akmods` script, which installs through `rpm-ostree` and detours via RPM
Fusion.

The bundle tag is shared with `scripts/resolve-base.py` and includes the
architecture:

```
ghcr.io/ublue-os/akmods:main-<fedora major>-<kernel version>-<kernel release>.<arch>
```

Only `x86_64` is supported. The script reads the Fedora major from
`OS_VERSION` and the kernel from `rpm -q kernel-core`. It fetches the bundle
with `skopeo` under a policy that accepts only images signed by the key in
`modules/kernel-modules/cosign.pub`, extracts `rpms/` from the layers, and
deletes its temporary download in the same build layer so it does not stay
in the image.

The script picks the packages out of the bundle:

| Bundle path | Contents |
|---|---|
| `kmods/kmod-*.rpm` | the kernel modules themselves |
| `common/*.rpm` | their userspace: modprobe and udev rules, the v4l2loopback control tool (and the Broadcom `wl` configuration, when `wl` is turned on) |
| `ublue-os/ublue-os-akmods-addons-*.rpm` | the signing certificate, plus three repository files that are not wanted in the image |

The addons package is not installed. The certificate is taken out of it
instead, with `rpm2cpio` and `cpio`, and lands at
`/etc/pki/akmods/certs/akmods-ublue.der`.

## Why not the built-in module

BlueBuild ships a built-in `akmods` module, documented on its
[reference page](https://blue-build.org/reference/modules/akmods/).
moonOS does not use it: the recipe has its own `kernel-modules` module, and
the type must not be renamed back to `akmods`, since that would make
BlueBuild stage the moving `main-<major>` bundle again and expect the
built-in module's options. The built-in script also differs in ways that
matter here:

- The built-in script installs through `rpm-ostree` and temporarily installs
  **RPM Fusion**, which the `wl` and `v4l2loopback` akmods need. moonOS
  takes the packages out of the bundle and installs them with `dnf5`, so no
  RPM Fusion repository ever enters the image.
- The built-in script resolves the userspace packages — the "common" ones
  with the modprobe and udev rules — from the `ublue-os/akmods` COPR. Here
  they are installed from the bundle. That is what the upstream
  documentation's *"some akmods are not installing due to lack of some
  additional akmod package"* problem is about: with the built-in script the
  image needs a second repository in the `rpm-ostree` module. It does not
  apply to moonOS.
- The built-in script does not take the signing certificate out of the
  addons package, which the [Secure Boot](#secure-boot) section needs.
- The built-in script has no kernel-match check. Upstream lists the
  resulting build failure as a known issue: the transaction dies with a
  dependency solving error when the bundle is older than the base image's
  kernel. moonOS checks the match itself, before the build and during the
  install — see [Choosing the base image](#choosing-the-base-image).

## Why the bundle goes in first

The `kernel-modules` module runs **before** the `dnf` module in the recipe,
and that order matters.

`openrazer-daemon` depends on the `openrazer` package, which in turn needs
something to provide the virtual `openrazer-kmod`. Two packages provide it:

- `kmod-openrazer` — the prebuilt module from the bundle, which is what
  moonOS ships
- `akmod-openrazer` — the source package from Terra, whose install script
  compiles the module on the spot and refuses to run as root

Until the bundle is installed, dnf can only see the second one, pulls it in,
and the transaction dies with (output from a Fedora 44 build):

```
Building /usr/src/akmods/openrazer-kmod-3.12.4-2.fc44.src.rpm for kernel 7.2.11-200.fc44.x86_64
ERROR: Not to be used as root; start as user or 'akmodsbuild' instead.
```

Installing the prebuilt module first means dnf finds the provider it needs
among the installed packages and never pulls in the akmod package. Moving
the `kernel-modules` module back below the `dnf` module brings that failure
back.

## Choosing the base image

The bundle is built for one kernel at a time, so a base image and a bundle
can disagree when either is published first. Two checks keep the image from
being published without matching modules:

**Before the build** — [`scripts/resolve-base.py`](../scripts/resolve-base.py)
picks the base image. It starts from `latest`, reads the base image's
`ostree.linux` label and Fedora major version, and checks for the bundle
tag named above (`ghcr.io/ublue-os/akmods:main-<major>-<kernel>`). If
`latest` has no bundle, it tries the dated `YYYYMMDD` base tags newest
first. A fallback base image may be at most **7 days** old; past that the
resolver fails and names the tag, its build date and the limit instead of
picking an even older base. A fallback emits a GitHub warning and a job
summary entry. If `latest` itself is over 7 days old but has a bundle, it
warns that BlueBuild may have stopped publishing, without failing.

Only an HTTP 404 means "no bundle". Any other registry error is retried and
then fails the build, never treated as a missing bundle, so a transient
error cannot silently select an older base. The resolver only starts from
`latest`; a pinned `image-version` in the recipe is an error. CI runs it
with `--write`, which changes `image-version` in the runner's workspace
only. The committed recipe stays on `latest`.

**During the install** — `kernel-modules.sh` reads the `kernel-uname-r`
requirement of the bundle's module RPMs (from the first one) and compares it
with the image's kernel, aborting if they differ. This assertion must not be
removed: no other check compares the bundle's contents with its tag. The
script also expects exactly one `x86_64` `kernel-core` in the image.

## Secure Boot

The modules are signed with Universal Blue's key, which a Secure Boot system
has to trust before the kernel will load them. moonOS ships the certificate
and stages it for enrolment on first boot. The procedure the *user* follows
on their machine is in the [root README](../README.md#secure-boot).

### The certificate is pinned

`modules/kernel-modules/kernel-modules.sh` compares the extracted
certificate's SHA-256 fingerprint with `EXPECTED_FP` and fails the build when
they differ. A certificate that changes without notice would otherwise be
staged into every user's MOK on their next boot.

When Universal Blue rotates their certificate:

1. Confirm the rotation upstream (an announcement or a commit to
   `certs/public_key.der` in `ublue-os/akmods`).
2. Compute the new fingerprint from the certificate itself:
   `sha256sum public_key.der | cut -d' ' -f1 | tr a-f A-F`. That is the
   same value as `openssl x509 -inform der -in public_key.der -noout
   -fingerprint -sha256 | cut -d= -f2 | tr -d ':'`.
3. Update `EXPECTED_FP` and say in the commit message where the new
   certificate came from. Users have to enrol the new key (`moon enroll-mok`).

### Rotating `cosign.pub`

The module also verifies the bundle image's signature against
`modules/kernel-modules/cosign.pub` before extracting anything. These are two
separate keys: `cosign.pub` signs the bundle image, while `EXPECTED_FP` pins
the Secure Boot certificate above. A signature rejection does not mean the
certificate changed.

When a bundle download fails its signature check, confirm the new key in
Universal Blue's repositories and announcements before replacing
`modules/kernel-modules/cosign.pub` with it, and say in the commit message
where the key came from.

## See also

- [image-composition.md](image-composition.md) — the rest of what goes into the image
- [building.md](building.md) — how the image gets built and published
