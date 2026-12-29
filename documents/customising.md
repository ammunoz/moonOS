# Customising

Edit `recipes/recipe.yml` — it is validated on every pull request, so mistakes
are caught before a build starts.

- **Packages**: add to the `dnf` module's `install.packages` list. Anything in
  Fedora's repositories works without extra configuration. Third-party repos go
  under `repos.files` and `repos.keys`.
- **Fonts**: the `fonts` module installs Nerd Fonts and Google Fonts. They are
  downloaded during the build and registered with the font cache.
- **Flatpaks**: the `default-flatpaks` module installs them from Flathub, in
  `system` scope (for every user) and `user` scope (for each user, on their
  first login). Every ID is checked against Flathub when the build runs.
- **Files and scripts**: see [`files/README.md`](../files/README.md).
- **Base image**: leave `image-version` on `latest`, which follows the
  current Fedora release. When `latest` has no kernel module bundle yet, CI
  swaps in a recent dated tag in its own workspace before building; the
  committed recipe stays on `latest`. A pinned tag makes the resolver stop
  with an error, because it only starts from `latest`.

Where the packages in those lists come from is covered in
[image-composition.md](image-composition.md).

## See also

- [image-composition.md](image-composition.md) — what goes into the image and why
- [building.md](building.md) — how the image gets built and published
