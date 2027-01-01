## Purpose

Defines what a developer gets when they use one of the mise dev container images: the platforms, contents, user account, mise setup and storage behavior they can rely on.

## ADDED Requirements

### Requirement: Supported distros and architectures

The project SHALL provide images based on Ubuntu, Debian and Fedora, and each image MUST run natively on `linux/amd64` and `linux/arm64`.

#### Scenario: Pull on an ARM64 computer

- **WHEN** a user pulls any published tag on an ARM64 computer
- **THEN** they receive the native ARM64 image without setting a platform

#### Scenario: Pull on an x86 computer

- **WHEN** a user pulls the same tag on an x86 computer
- **THEN** they receive the native amd64 image without setting a platform

### Requirement: Official images only

Every distro image MUST start from a Docker Official Image, and mise MUST come from the image that the mise project publishes. The project MUST NOT use community images.

#### Scenario: Check the sources

- **WHEN** the external images in the `FROM` lines of the Dockerfile are listed
- **THEN** they are only `ubuntu`, `debian`, `fedora` and `ghcr.io/jdx/mise`

### Requirement: Mise is ready to use

Each image SHALL include a pinned version of mise that the default user can run without further setup.

#### Scenario: Install project tools

- **GIVEN** a workspace with a `mise.toml` that lists one or more tools that mise supports on this platform
- **WHEN** the user runs `mise install`
- **THEN** the install succeeds as the default user
- **AND** each tool runs and reports the requested version

#### Scenario: Install a tool that uses a plugin

- **GIVEN** a workspace with a `mise.toml` that lists a tool from a mise plugin
- **WHEN** the user runs `mise install`
- **THEN** mise can download and run the plugin

### Requirement: Mise tools are on the path in every shell

Tools that `vscode` installs with mise MUST be found when `vscode` runs them in login shells, interactive shells and commands run without a shell profile.

#### Scenario: Login shell on Debian

- **GIVEN** a tool was installed with mise
- **WHEN** the user runs that tool with `bash -lc` in the Debian image
- **THEN** the command is found and runs

#### Scenario: Command without a profile

- **GIVEN** a tool was installed with mise
- **WHEN** a dev container lifecycle command runs that tool
- **THEN** the command is found and runs

### Requirement: Mise keeps its default settings

Images SHALL leave mise's settings at their defaults. They MUST NOT set `MISE_*` environment variables or include a mise configuration file. Adding the mise shims folder to the path is allowed.

#### Scenario: No custom settings

- **WHEN** the user looks for `MISE_*` environment variables and for system or user mise configuration files in a new container
- **THEN** none are found

### Requirement: Images contain only what mise needs

A package SHALL be added to the base image only if `mise` or `mise install` fails without it. Packages that it or a distro update depends on are allowed. Apart from those, images MUST NOT add Docker, a compiler, language runtimes, editors, agent tools, `sudo` or an SSH client.

#### Scenario: Only the listed packages are requested

- **WHEN** the packages that the build installs by name are compared with the list in the design
- **THEN** they are the same, and each package has a documented reason

#### Scenario: Excluded tools are absent

- **WHEN** the user looks for `docker`, `gcc`, `node`, `nvim` and `claude` in a new container
- **THEN** none of these commands is found

### Requirement: Non-root default user

Each image SHALL contain the user `vscode` with user ID 1000 and group ID 1000, and SHALL run dev container sessions as `vscode` without extra configuration. On Linux, dev container tools MAY change these IDs to match the host user. Images MUST NOT give this user root access through `sudo`.

#### Scenario: Start from a one-line configuration

- **GIVEN** a `devcontainer.json` that sets only `image`
- **WHEN** the dev container starts
- **THEN** commands run as `vscode`
- **AND** `sudo -n true` does not succeed

### Requirement: The mise folder works with a volume

An empty named volume mounted at `/home/vscode/.local/share/mise`, mise's default data folder, MUST be writable by `vscode`.

#### Scenario: First use of an empty volume

- **WHEN** a container starts with a new, empty named volume at that path
- **THEN** `vscode` can write to it

#### Scenario: Rebuild with a volume

- **GIVEN** a named volume mounted at that path
- **AND** a tool was installed with mise in an earlier container
- **WHEN** a new container starts with the same volume and a workspace `mise.toml` that lists the same tool and version
- **THEN** the tool works without a new download

### Requirement: Mise trust stays with the user

Images MUST NOT mark workspace configuration files as trusted in advance.

#### Scenario: Untrusted configuration

- **GIVEN** a workspace `mise.toml` with an `[env]` section that the user has not trusted
- **WHEN** the user runs `mise env` without a terminal
- **THEN** mise refuses to load the file and explains how to trust it

### Requirement: Works with dev container features

Images SHALL let dev container features that support their distro install. Features that support only apt are expected to fail on Fedora. The container runs as `vscode`, so a start script of a feature that needs root or `sudo` is expected to fail without extra configuration.

#### Scenario: Add a feature on Ubuntu or Debian

- **GIVEN** a `devcontainer.json` that uses the Ubuntu or Debian image and the official GitHub CLI feature
- **WHEN** the dev container is built
- **THEN** the build succeeds and `gh --version` works as `vscode`

#### Scenario: Add a feature on Fedora

- **GIVEN** a `devcontainer.json` that uses the Fedora image and a feature that supports dnf
- **WHEN** the dev container is built
- **THEN** the build succeeds and the tool it adds works as `vscode`

### Requirement: Size limits

The compressed amd64 download of each image MUST NOT exceed 200 MB.

#### Scenario: An image grows too large

- **WHEN** a change pushes an image over its limit
- **THEN** the automated checks fail and report the measured size
