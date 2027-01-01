# mise-devcontainer

Small dev container images with [mise](https://mise.jdx.dev) and nothing you could add later yourself. Use them for any project that lists its tools in `mise.toml`, for `linux/amd64` and `linux/arm64`.

## Start in one minute

Add two files to your project.

`.devcontainer/devcontainer.json`:

```json
{
  "image": "ghcr.io/timswinkels/mise-devcontainer:ubuntu",
  "postCreateCommand": "mise install"
}
```

`mise.toml`:

```toml
[tools]
jq = "latest"
```

Open the project in your editor and choose to reopen it in the container. Or use the [dev container CLI](https://github.com/devcontainers/cli):

```sh
devcontainer up --workspace-folder .
devcontainer exec --workspace-folder . jq --version
```

`mise install` [trusts the project](#trust), so only do this with projects you trust. The complete example is in [`examples/basic`](examples/basic).

## Images

All tags are on `ghcr.io/timswinkels/mise-devcontainer`.

| Distro | Rolling tag | Version tag | Distro support ends |
|---|---|---|---|
| Ubuntu 26.04 LTS | `ubuntu` | `ubuntu-26.04` | May 2031 |
| Debian 13 | `debian` | `debian-13` | 9 August 2028 (long term support: 30 June 2030) |
| Fedora 45 | `fedora` | `fedora-45` | 8 December 2027 |

- A rolling tag moves to a newer distro version when the maintainers choose to. A version tag stays on its distro version.
- Both get rebuilt every week, but a version tag only while its version is in this table. After a move to a newer version, even before distro support ends, the old tag stays available but gets no more updates, including security updates.
- To pin one build, use a dated tag such as `ubuntu-26.04-20270105.12.1` (date, run number, attempt). It is never reused.
- There is no `latest` tag. You choose the distro.

## What is inside

- mise, with its default settings. The mise shims folder is on the path, so installed tools are found in every shell and in lifecycle commands. This is set up for `vscode` only: with `remoteUser` set to `root`, mise installs in root's home, which is not on the path, so those tools are not found.
- Only the packages `mise install` needs: `ca-certificates`, `curl`, `git` and `libatomic`.
- The user `vscode` (ID 1000), without `sudo` access.
- Only official images as sources: the Docker Official Images for Ubuntu, Debian and Fedora, and `ghcr.io/jdx/mise` from the mise project.

## Keep tools in a volume

Without a volume, a rebuild downloads your tools again. Add this to `devcontainer.json`:

```json
{
  "image": "ghcr.io/timswinkels/mise-devcontainer:ubuntu-26.04",
  "mounts": ["source=mise-data-ubuntu-26.04,target=/home/vscode/.local/share/mise,type=volume"],
  "postCreateCommand": "mise install"
}
```

- Use one volume for each distro version, because tools can depend on system libraries. That is why this example has a version tag: a rolling tag moves to a new version, and the volume would stay.
- Projects that share a volume don't know about each other. `mise prune` in one can remove tools that only another one uses, and `mise upgrade` can later remove an old version that another one still uses. So don't run `mise prune` there, and use `mise upgrade --no-prune`. Or give each project its own volume.
- On Linux, dev container tools can change the ID of `vscode` to match yours. A volume filled under another ID is then not writable. Remove it with `docker volume rm mise-data-ubuntu-26.04`, after removing the containers that use it.

## Add features

[Dev container features](https://containers.dev/features) install as usual:

```json
{
  "image": "ghcr.io/timswinkels/mise-devcontainer:ubuntu",
  "features": {
    "ghcr.io/devcontainers/features/github-cli:1": {}
  },
  "postCreateCommand": "mise install"
}
```

On Fedora, check that a feature supports `dnf`. Many support only `apt`, including the GitHub CLI feature above.

Some features also start a service when the container starts, such as the official [`sshd`](https://github.com/devcontainers/features/tree/main/src/sshd) feature. They install, but a start script that needs root or `sudo` fails, so the service does not run. For `sshd`, two ways around this were tested on the Debian image:

- Add `"containerUser": "root"` to `devcontainer.json`. Your own sessions still run as `vscode`.
- Add the `common-utils` feature, as in [Get `sudo`](#get-sudo).

Both let a program that runs as `vscode` become root. With `common-utils` it uses `sudo`. With `containerUser`, the start script runs as root and looks for programs first in the mise shims folder, which `vscode` can write to.

## Get `sudo`

The images give `vscode` no `sudo` access. The official [`common-utils`](https://github.com/devcontainers/features/tree/main/src/common-utils) feature adds it, on all three distros:

```json
{
  "image": "ghcr.io/timswinkels/mise-devcontainer:ubuntu",
  "features": {
    "ghcr.io/devcontainers/features/common-utils:2": {
      "installZsh": false,
      "installOhMyZsh": false,
      "upgradePackages": false
    }
  }
}
```

The feature also installs a set of command line tools. Leave out the three options if you want zsh and upgraded packages too. Tools that open zsh in the container, such as [devcontainer-dotfiles](https://github.com/timswinkels/devcontainer-dotfiles), need it without `"installZsh": false`.

## Add packages

For a compiler or a system library, build your own image on top. Switch to `root` to install, then back to `vscode`.

`.devcontainer/Dockerfile` on Ubuntu or Debian:

```dockerfile
FROM ghcr.io/timswinkels/mise-devcontainer:ubuntu
USER root
RUN apt-get update \
    && apt-get install -y --no-install-recommends build-essential \
    && rm -rf /var/lib/apt/lists/*
USER vscode
```

On Fedora:

```dockerfile
FROM ghcr.io/timswinkels/mise-devcontainer:fedora
USER root
RUN dnf install -y --setopt=install_weak_deps=False gcc make \
    && dnf clean all
USER vscode
```

Then use it in `.devcontainer/devcontainer.json`:

```json
{
  "build": { "dockerfile": "Dockerfile" },
  "postCreateCommand": "mise install"
}
```

## Activate mise in your shell

Installed tools work without this. But `[env]` values in `mise.toml` only reach tools that mise runs, not your shell itself. To get them in interactive bash shells too:

```json
{
  "image": "ghcr.io/timswinkels/mise-devcontainer:ubuntu",
  "postCreateCommand": "mise install && echo 'eval \"$(mise activate bash)\"' >> ~/.bashrc"
}
```

## Trust

The images trust no project in advance and keep mise's default behavior:

- `mise install`, `mise run` (also as `mise <task>`), `mise exec` and `mise watch` trust the project's configuration themselves.
- In a terminal, commands such as `mise env` do that too, if you own the configuration file and its folder. Without a terminal, `mise env` refuses a `mise.toml` with an `[env]` section until you run `mise trust`.

Code from the project can then run, such as a script in `[env]` or an install hook. So run mise commands, also through `postCreateCommand`, only in projects you trust. For stricter checks, set `MISE_PARANOID`:

```json
{
  "image": "ghcr.io/timswinkels/mise-devcontainer:ubuntu",
  "containerEnv": { "MISE_PARANOID": "1" }
}
```

With it, mise trusts no project by itself. It refuses an untrusted `mise.toml` without a terminal and asks you in a terminal. Leave `mise install` out of `postCreateCommand`, and run `mise trust` and then `mise install` in the container yourself.

## Updates

- All images are rebuilt, tested and published every week, from the current base images. The Ubuntu and Debian builds also install every waiting update that can be installed without removing a package. The Fedora build installs the updates that Fedora marks as security updates.
- New versions of mise and the GitHub Actions arrive as pull requests. Nothing is merged automatically.
- Maintainers choose new distro versions by hand. A new version replaces the old one.

Your computer keeps the image it already has. To get the newest one, pull the tag and then rebuild your container:

```sh
docker pull ghcr.io/timswinkels/mise-devcontainer:ubuntu
```

## Left out on purpose

`sudo` access, SSH agent setup, other command line tools, compilers, language runtimes, Docker in Docker and Docker outside of Docker, editors, agent tools, zsh themes, custom mise settings, Alpine and Arch Linux (its official image has no ARM64 version). Add what you need through `mise.toml`, a feature or your own Dockerfile.

## For maintainers

Pushing and merging start no builds.

- **Test a pull request:** add the label `build`. All six combinations of distro and architecture are built and tested, and nothing is published. To test again after a new push, remove the label and add it again.
- **Publish:** `publish.yml` runs every week. To publish now, start it by hand on `main` from the Actions tab. Don't rerun an older run for this: it changes no tags once a newer run has completed. A cancelled run counts as completed, so if you cancel a waiting run, the run before it doesn't publish either.
- **No new images:** if one of the six builds fails, no tag changes. That also happens when a package list can't be downloaded or an image gets larger than the limit in `test/smoke.sh`.
- **Schedule turned off:** GitHub turns off scheduled workflows after 60 days without activity in the repository. Turn it back on in the Actions tab by selecting the publish workflow and choosing **Enable workflow**.

## License

[MIT](LICENSE)
