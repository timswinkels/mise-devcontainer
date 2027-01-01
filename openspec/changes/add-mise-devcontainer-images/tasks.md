# Tasks

Files listed in a group belong to that group. An agent must not edit files from another group.

## 0. Preparation (Wave 0, lead session with Tim)

- [x] 0.1 Install the check tools `shellcheck` and `arbitre` with `mise install`. The versions are in `mise.toml`. Verify that both print a version.
- [x] 0.2 Commit `.gitignore` and `openspec/` to `main` and push, with Tim's approval. The GitHub repository is empty, and a pull request needs an existing `main` branch to merge into. Verify that `git ls-remote origin main` prints a commit, and that `.claude/` and `.agents/` are not in it.

## 1. Image and tests (Wave 1, one implementer)

Files: `Dockerfile`, `.dockerignore`, `scripts/`, `test/`

- [x] 1.1 Check the tools on this computer: `docker`, `docker buildx version`, `devcontainer`, `shellcheck` and `arbitre`. Verify that each one prints a version. If one is missing, report it to the lead session and stop.
- [x] 1.2 Write `scripts/install-packages.sh` for apt and dnf, using the package lists in design decision 4. Verify that `shellcheck` reports no problems and that an unknown distro exits with an error.
- [x] 1.3 Write the `Dockerfile` with three base stages, all from official images, the mise stage and one final stage, following design decisions 1 to 8. Tag local builds with their published names (design decision 12). Verify that all three images build.
- [x] 1.4 Write `test/smoke.sh <image>` to cover the scenarios in `specs/dev-container-image/spec.md` that need only Docker: user ID 1000, no `sudo` access, excluded tools, default mise settings, path in each shell type, mise install, volume use, and trust. Use a small tool, such as `jq`, for the path, volume and trust checks. Test the install itself with several unrelated tools: `node`, `python`, `go` and `terraform`, all at their latest version, and one tool from a plugin (`vfox:mise-plugins/vfox-yarn`). Do not pass `CI` into the container, because it turns off the mise trust check. Verify that it passes for all three images, and fails against plain `debian:13-slim`.
- [x] 1.5 Add the size check to `test/smoke.sh`. Measure with `docker save "$image" | gzip | wc -c`, where 1 MB is 1,000,000 bytes. Always print the size. Enforce 200 MB on amd64 only, unless `MAX_SIZE_MB` is set, which applies on any architecture. Verify that `MAX_SIZE_MB=1` makes it fail. The real amd64 limit is first checked in the pull request.
- [x] 1.6 Write `test/devcontainer.sh <image>` with the dev container CLI. Cover the one-line configuration and one feature: the GitHub CLI feature on Ubuntu and Debian, and `ghcr.io/devcontainers/features/go:1` with `"installGoTools": false` on Fedora. Check the user name, not the ID. Verify that it passes for all three images.
- [x] 1.7 Confirm that the results above are for ARM64. Verify that `uname -m` prints `aarch64` in all three images. If this computer is not ARM64, say so in the report.

## 2. Automation (Wave 2, implementer A)

Files: `.github/`

- [x] 2.1 Write the reusable workflow `.github/workflows/build.yml` and `pull-request.yml`, which calls it only when the label `build` is added to a pull request. Build and test three distros on two native runners. Set `BUILDX_BUILDER: default` on the step that runs `test/devcontainer.sh`. Verify that `arbitre` finds no mistakes in the workflows (its advice about a lock file, concurrency and a longer cooldown is not followed on purpose), and that opening or updating a pull request, or adding another label, starts no build job.
- [x] 2.2 Write `publish.yml` for a weekly schedule and manual runs, not for pushes to `main`, with one `concurrency` group. Push images by digest without provenance, pull and test those digests, and pass them on as artifacts, following design decision 9. Then create all tags in one final job that needs every build job. Verify by review that no step before the final job creates a tag, and that the final job cannot run after a failed test.
- [x] 2.3 In the final job, compare `GITHUB_SHA` with the result of `git ls-remote` for `refs/heads/main` before creating tags. If they differ, skip tagging and print a notice. Verify the comparison locally with a matching and a different commit.
- [x] 2.4 Set read-only permissions by default and `packages: write` only in `publish.yml`. Pin every action to a full commit ID. Verify that no job triggered by a pull request can write packages.
- [x] 2.5 Add the labels `org.opencontainers.image.source`, `org.opencontainers.image.revision` and `io.github.timswinkels.mise-devcontainer.mise-version`. Read the mise version from the `FROM` line. Verify the labels with `docker inspect` on a local image built with the same options.
- [x] 2.6 Write a tag script in `.github/scripts/`. Read the distro version from the built image, not from a second list. Include the run number and attempt in the dated tag. Verify by running it on this computer against one image and comparing the output with the tag scenario in the spec.
- [x] 2.7 Keep the build free of layer caches. Verify that no workflow contains `cache-from` or `cache-to`.
- [x] 2.8 Write `.github/dependabot.yml` for Docker and GitHub Actions, weekly, without automatic merges, ignoring version changes for the three distros. Verify it against the Dependabot options reference.

## 3. Documentation (Wave 2, implementer B)

Files: `README.md`, `LICENSE`, `examples/`

- [x] 3.1 Write `examples/basic/` with a `devcontainer.json` that sets `image` to the `ubuntu` tag and `postCreateCommand` to `mise install`, and a `mise.toml` with one language-neutral tool (`jq`). Verify that it starts with the dev container CLI against the locally built image and that `jq --version` works.
- [x] 3.2 Write `README.md`: a one-minute start, the tag table, how to keep tools in a volume, how to add features, how to add packages with `USER root` (for projects that need a compiler or a system library), a short note that the images have no `sudo` and that the official `common-utils` feature adds it, the `mise activate` option, how trust works (including that mise commands can trust the project by themselves), how updates work, how maintainers start a build, the end date of each distro version, the feature limits on Fedora, the limit for features that start a service, that only official images are used, and what is left out on purpose. Verify that every command in it runs as written against the locally built images.
- [x] 3.3 Add an MIT `LICENSE` with the same copyright line as the `devcontainer-features` repository: `Copyright (c) 2026 Tim Swinkels`. Verify that the README links to it.

## 4. Checks before release (Wave 3, verifier)

- [x] 4.1 Rebuild all three images and run all tests. Verify that every scenario in `specs/dev-container-image/spec.md` maps to a passing test, and list any that do not. Mark scenarios that need amd64 or published images as "checked in group 5".
- [x] 4.2 Review the workflows against `specs/image-publishing/spec.md`. Verify each scenario with a file and line reference, and report gaps to the lead session.

## 5. Release (Wave 4, lead session with Tim)

- [x] 5.1 Push the implementation on a branch and open a pull request. Verify that no build starts. Create the label `build` and add it to the pull request. Verify that all six build jobs pass, including the three on ARM64, that the amd64 logs show the size check, and that nothing was published.
- [x] 5.2 Tim merges the pull request. Verify that the merge starts no build. Then start `publish.yml` by hand on `main`, and verify that the final job creates all 9 tags (three for each of the three images).
- [ ] 5.3 Check the published tags with `docker buildx imagetools inspect`. Verify that each tag has amd64 and arm64, that the digests match those in the test logs, that the labels in the requirement 'Public access and traceable source' are present, and that `latest` does not exist.
  - Still open: the title, description, build time and maintainer labels were added after the run of 28 December 2026. Check them after the first publish that includes them. Everything else in this task was checked for the runs of 24 and 28 December.
- [x] 5.4 Tim sets the package to public in its GitHub settings. Verify that `docker pull ghcr.io/timswinkels/mise-devcontainer:ubuntu` works after `docker logout ghcr.io`.
- [x] 5.5 Start a second manual run on `main`. Verify that the rolling tags move to new images.
  - Done by the weekly run of 28 December 2026 instead of a second manual run.
- [ ] 5.6 Run `docker pull ghcr.io/timswinkels/mise-devcontainer:ubuntu` first, so that the local test image is not used. Then start `examples/basic` on Tim's Mac. Verify that `jq --version` works and the container reports `aarch64`.
  - Still open: the container started and reported `aarch64`, but the install of `jq` could not be finished on the network of that computer. Check `jq --version` on another network.

## Workflow follow-up

- Archive the change with `/openspec-archive-change` after all tasks are done.
