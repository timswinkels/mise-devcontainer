# Proposal

## Why

Existing mise dev container images bundle extras such as Docker in Docker. That works against the idea of dev container features, where you start small and add only what you need. This project provides small, current images that contain mise and the minimum needed to run a dev container.

## What Changes

- Add one Dockerfile that builds images for Ubuntu 26.04, Debian 13 and Fedora 45.
- Use official images only.
- Publish each image for `linux/amd64` and `linux/arm64` under a single tag.
- Offer one image for each distro (`ubuntu`, `debian`, `fedora`) with mise and only the packages that `mise install` needs.
- Stick to defaults: mise runs with its own default settings, and users make any other choice in their own configuration.
- Publish to `ghcr.io/timswinkels/mise-devcontainer`, only after every image passes its tests.
- Build only when asked, or once a week. Opening a pull request, pushing and merging start no builds.
- Rebuild weekly for security updates, and propose mise updates through pull requests. New distro versions are a manual choice.
- Provide a README and an example configuration.

Not included: `sudo`, an SSH client, other command line tools, Docker in Docker, Docker outside of Docker, SSH agent setup, editors, agent tools (Claude Code, OpenCode, Pi), zsh themes, Arch Linux, preinstalled languages, compilers, setup for a specific language, custom mise settings, Alpine, and a new mise feature.

## Capabilities

### New Capabilities

- `dev-container-image`: What a user gets inside the container: supported platforms, contents, user, mise setup and persistence.
- `image-publishing`: How images are tested, tagged, published and kept current.

### Modified Capabilities

None.

## Impact

- New public repository: `timswinkels/mise-devcontainer`.
- New public package in the GitHub Container Registry.
- Depends on the official Ubuntu, Debian and Fedora images, the `ghcr.io/jdx/mise` image, and GitHub Actions runners for x86 and ARM64.
- No effect on the existing `devcontainer-features` repository.
