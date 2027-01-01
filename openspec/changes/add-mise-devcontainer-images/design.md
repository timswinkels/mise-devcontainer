# Design

## Context

See proposal.md for the motivation. Prototypes were built and run with mise 2026.12.15, on amd64 (22 December 2026) and on ARM64 (23 December 2026, Tim's Mac). They shaped the decisions below.

| Image | Compressed, amd64 | Compressed, ARM64 |
|---|---|---|
| Ubuntu 26.04 | 171 MB | 157 MB |
| Debian 13 | 163 MB | 148 MB |
| Fedora 45 | 176 MB | 161 MB |

The ARM64 sizes use the package list in decision 4. The amd64 sizes are from an earlier, longer list. mise itself is about 78 MB of each ARM64 download.

For comparison, the Microsoft base images for amd64 are 280 MB (`ubuntu-24.04`) and 389 MB (`debian`). Microsoft has no Fedora base image.

On ARM64, the images in this design started with the dev container CLI on all three distros, ran `mise install` as `vscode`, and accepted one feature each: GitHub CLI on Ubuntu and Debian, Go on Fedora.

## Goals / Non-Goals

**Goals:**

- Work for any project that uses mise, whatever its language.
- Stick to defaults. The image gets a dev container with mise running, and the rest is up to the user.
- One Dockerfile and one test script for all distros, so a fix lands everywhere at once.
- Nothing to host or pay for beyond a public GitHub repository.

**Non-Goals:**

- Byte-for-byte reproducible builds. Current security patches matter more here.
- Several versions of the same distro at once.

## Decisions

### 1. Start from the official distro images

Use `ubuntu:26.04`, `debian:13-slim` and `fedora:45`.

- **Rule:** Only Docker Official Images, which people from each distro maintain. Users of these images should not have to trust an unknown third party.
- **Why these:** All three exist for both architectures, and they start small.
- **Not included: Arch Linux.** Its official image is amd64 only, and ARM64 would need a community image.
- **Alternative:** Microsoft's base images. They are larger, include shell themes, and do not cover Fedora.

### 2. Copy the mise binary from the official mise image

Add the stage `FROM ghcr.io/jdx/mise:<version>@sha256:<digest> AS mise`, then use `COPY --from=mise` to place the binary in `/usr/local/bin/mise`. Write the version and digest directly in the `FROM` line, not in an `ARG`. Dependabot reads only `FROM` lines. Use the digest of the multi-platform index, not of one platform, or the other architecture breaks.

- **Why:** The binary is static, so the same step works on all three distros and both architectures. The digest guarantees we get the file we reviewed. Dependabot can update it.
- **Alternatives:** The install script needs a shell download step. The apt and dnf packages differ for each distro and can move to a new version without review.
- **Cost:** The binary is about 247 MB before compression, so it is a large part of each image.

### 3. One Dockerfile with a stage for each base

Write a literal `FROM` line for each distro (`base-ubuntu`, `base-debian`, `base-fedora`), then select one with `FROM base-${DISTRO}` for the final stage.

- **Why:** All versions are visible in one place, and no build tool beyond Docker is needed. The stage selection was tested and works.
- **Package differences** between apt and dnf live in one script, `scripts/install-packages.sh`.

### 4. One image per distro, without a compiler

- **Why:** Most tools that mise installs are prebuilt and need no compiler. Projects that do need one can add it through mise, a dev container feature or their own Dockerfile.
- **Alternative:** A second `-build` image for each distro. It adds 73 to 87 MB per image and doubles the number of images to build, test and tag.
- **Rule for packages:** Add a package only if `mise` or `mise install` fails without it. Each one below was tested that way.

  | Package | What fails without it |
  |---|---|
  | `ca-certificates` | Plugin downloads and the attestation check for tools such as `jq` |
  | `git` | Tools that come from a plugin, because mise cannot list their versions |
  | `curl` | Plugins that are shell scripts, such as the asdf plugin for Poetry |
  | `libatomic` | Node 25 and later, which mise cannot install without it |

  - Ubuntu and Debian: `ca-certificates curl git libatomic1`
  - Fedora: `git-core libatomic`. Its base image already has certificates and `curl`.
  - Dependencies of these packages are fine.
  - Not needed, so not installed by name: `less openssh-client procps sudo unzip xz-utils` and their Fedora equivalents. mise unpacks zip and xz archives itself.
  - Install the waiting updates first, see decision 10.
  - Install without recommended or weak packages. Remove package lists and caches in the same layer.

### 5. Keep mise's own settings and folders

Set no `MISE_*` variables and add no mise configuration file. Tools go where mise puts them by default.

- **Why:** Where to store tools is the user's choice. Users who want something else can set it in their own `devcontainer.json`.
- **Create `~/.local/share/mise` in the image as `vscode`** (`USER vscode`, then `mkdir -p`). This changes no setting. Without it, Docker creates a new volume there as `root` and mise cannot write to it. The prototype confirmed both cases.
- **Do not add a volume to the image.** The README shows how to add one. Volumes should not be shared between distros or distro versions, because tools can depend on the system libraries. Projects that share one don't know about each other, so `mise prune` or `mise upgrade` in one can remove tools of another. The README says how to avoid that.

### 6. Use shims, and add them to the path twice

Set `PATH` with `ENV`, and add `/etc/profile.d/mise.sh`.

- **Why this is not left to the user:** Without it, tools that mise installs are not found in lifecycle commands. Shims work without shell activation, which those commands need. Debian login shells reset `PATH`, so `ENV` alone fails there. The prototype confirmed this.
- **The script must not add the path a second time** if it is already there.
- **Trade-off:** `[env]` values from `mise.toml` reach tools that run through mise, but not the shell itself. The README gives the one-line `mise activate` option.

### 7. User `vscode`, set through image metadata

Create `vscode` with ID 1000 and set the `devcontainer.metadata` label with `remoteUser`. Ubuntu already has a user named `ubuntu` with ID 1000, so remove that user first.

- **Why:** This is the name that dev container users and features expect.
- **End the Dockerfile with `USER vscode`**, so that a plain `docker run` also uses this user. The README notes that a Dockerfile based on these images needs `USER root` to install packages.
- **No `sudo`:** mise does not need it. Users who want to install system packages can use a feature or a Dockerfile with `USER root`. Setting `remoteUser` to `root` is not an option: the path is set up for `vscode`, so tools that mise installs as root are not found. The Fedora base image already contains `sudo`, but the image does not give `vscode` access to it.
- **On Linux the ID can change.** GitHub runners do not use ID 1000, so dev container tests there must check the user name, not the ID.

### 8. Keep mise's default trust behavior

The image does not trust any project in advance, and it does not make mise stricter either.

- **What the default does:** In mise 2026.12.16, `mise install`, `mise run`, `mise <task>`, `mise exec` and `mise watch` trust the project's configuration themselves, and code from the project can then run. Commands such as `mise env` do that too in a terminal, if the user owns the file and its folder. Without a terminal, `mise env` refuses a file that sets `[env]` and is not trusted.
- **Why this is fine:** Opening a project with its own `devcontainer.json` already lets that project run commands.
- **In practice:** The README says to run mise commands only in projects you trust. Users who want stricter checks can set `MISE_PARANOID=1` in their own configuration.

### 9. Build on native runners, then join the results

- Six build jobs: three distros on `ubuntu-24.04` and `ubuntu-24.04-arm`. Each job builds and tests one image.
- The build jobs live in one reusable workflow, `build.yml`. It sets no permissions of its own, so it gets those of the workflow that calls it.
  - `pull-request.yml` calls it with read-only permissions when someone adds the label `build` to a pull request. Images are loaded locally and tested.
  - `publish.yml` calls it with `packages: write`. It runs on the weekly schedule and when started by hand, not on a push to `main`.
- **Why builds are manual:** Six builds for every push are more than this project needs. Publishing tests everything before it changes a tag, so an untested merge cannot replace a working image.
- **Why a label for pull requests:** Use `on: pull_request` with `types: [labeled]`, and run the job only if the added label is `build`. A manual run (`workflow_dispatch`) works only when the workflow is already on `main`, so it could not test the first pull request. Only people with triage access or higher can add labels, so a fork cannot start builds. To build again after a new push, remove the label and add it again.
- When publishing, each job first pushes its image by digest, without a tag. It uses `--provenance=false --sbom=false`, so that the pushed digest is the platform digest that later appears under the tag. It then pulls and tests that exact digest. A second build after the tests could contain different packages.
- Each job uploads one artifact with a unique name, `digests-<distro>-<arch>`. It holds the image digest and the distro version. Do not use job outputs, because matrix jobs overwrite them. The final job stops if it does not have 6 digests.
- One final job waits for all six, then creates the tags with `docker buildx imagetools create`. This gives the "all or nothing" behavior.
- `publish.yml` uses one `concurrency` group and does not cancel a run in progress.
- Before the final job creates tags, it checks that its commit is still the latest on `main` and that no newer run of `publish.yml` on `main` has completed, whatever its result. Otherwise it skips tagging and prints a notice. The second check is needed because weekly runs can share a commit, and a run that failed can have moved some tags.
- No layer cache is saved or restored. Each job starts on an empty runner, so no old package layer is reused. Build with `--pull`.
- Pushing by digest needs a `docker-container` builder, which cannot see locally loaded images. The step that runs `test/devcontainer.sh` therefore sets `BUILDX_BUILDER: default`. Set this in the workflow, not in the script, because Colima uses another builder name.
- A failed run can leave images without a tag in the registry. They do no harm.
- **Alternative:** Emulation with QEMU. It is slower and does not prove that ARM64 works on real hardware.

### 10. Dependabot for updates

- **Why:** It is built into GitHub, so there is no app to install.
- **Settings:** Check mise and GitHub Actions weekly. Ignore version changes for `ubuntu`, `debian` and `fedora`. Dependabot could otherwise propose a short-term Ubuntu release or the Fedora development version, which already has the tag `fedora:46`.
- Base images use version tags without a digest, so the weekly rebuild starts from the newest base image.
- A base image can be weeks old, so each build also installs the waiting updates. Ubuntu and Debian get all of them, except an update that would remove a package. Fedora gets only the updates that it marks as security updates, because all updates would probably push the amd64 image over the limit of 200 MB.
- A build fails when it can't download a package list, and on Fedora also when it can't install a security update. By default, `apt-get` and `dnf` go on without them. `apt-get upgrade` still leaves out an update when a package that it needs is missing.
- No test fails when updates are waiting. An update that comes out during a build would otherwise stop all three distros.

### 11. Run the work with Sonnet subagents

The lead session reads the spec, hands out task groups, and reviews the results. Two agent definitions in `.claude/agents/` set the model to Sonnet:

- `implementer`: builds one task group and edits only that group's files.
- `verifier`: has no edit tools. It checks the result against the specs with fresh eyes.

| Wave | Task groups | Agents |
|---|---|---|
| 0 | Group 0: preparation | Lead session with Tim |
| 1 | Group 1: image and tests | 1 implementer |
| 2 | Group 2: automation, and Group 3: documentation | 2 implementers at the same time |
| 3 | Group 4: checks before release | 1 verifier |
| 4 | Group 5: release | Lead session with Tim |

Group 1 is not split up. The Dockerfile, package script and tests depend on each other too closely.

### 12. Scripts must run on macOS and Linux

The work is done on a Mac with Colima, and the checks run on Linux.

- Scripts must work with bash 3.2 and BSD tools as well as GNU tools.
- Temporary workspaces go in `test/.tmp/` inside the repository, not in `/tmp`. Colima mounts only the home folder, and other folders appear empty without an error.
- Local builds use the published names, for example `ghcr.io/timswinkels/mise-devcontainer:ubuntu`. Examples and README commands then work before the release. Never push these local images: the workflow must create the package, or its token may lack access.

### 13. Keep agent files out of git

`.claude/` and `.agents/` are in `.gitignore`, as in the `devcontainer-features` repository. The agent definitions exist only on Tim's Mac, so run the implementation from that folder, not from a new clone or worktree.

## Risks / Trade-offs

- **ARM64 has only been run as a prototype** → Wave 1 runs the real tests on Tim's Mac, and the labeled build of the first pull request runs them on ARM64 runners.
- **GitHub turns off scheduled workflows in public repositories after 60 days without activity** → Merging Dependabot pull requests counts as activity. The README explains how to turn the schedule back on.
- **New GitHub packages start as private** → Group 5 includes a manual step to make the package public.
- **Updates make an image grow until its base image is renewed** → On 1 January 2027 the amd64 downloads were 171 MB (Ubuntu), 145 MB (Debian) and 176 MB (Fedora). Over the limit of 200 MB, the size check fails and no tag changes. Then wait for a new base image, or raise the limit.
- **Mise releases often** → Weekly checks limit the number of pull requests.
- **Fedora 45 security support ends on 8 December 2027** → Move to the next version by hand before that date. After the move, `fedora-45` is no longer rebuilt. The README says so and lists the end date of each distro version.
- **Many official dev container features support only apt**, including the GitHub CLI feature → Tests on Fedora use a feature that supports dnf. The README explains the limit.
- **A feature's start script that needs root or `sudo` fails**, so its service does not start, as with `sshd` → The README explains two ways around it and what they cost.
- **Docker Hub limits anonymous downloads** → Rerun a failed job only if no newer run has completed. Otherwise start a manual run. If it happens often, use the Amazon ECR mirror of the official images.
- **A volume filled under one user ID is not writable after the ID changes** → This can happen on Linux hosts only. The README explains it.
- **Some features and editors expect tools that are not in the image**, such as `su` on Fedora → Users add them with a feature or a Dockerfile. The README lists what is left out.
