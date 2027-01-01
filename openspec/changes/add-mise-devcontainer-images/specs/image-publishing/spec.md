## Purpose

Defines how the images are tested, tagged, published and kept up to date, so that users can trust that a tag works and that the tags of the current distro versions receive security updates.

## ADDED Requirements

### Requirement: Builds start only on request or weekly

Image builds SHALL start only when a maintainer asks for them or on the weekly schedule. Opening or updating a pull request, pushing a commit and merging MUST NOT start an image build.

#### Scenario: Push or merge

- **WHEN** a commit is pushed to any branch, or a pull request is opened, updated or merged
- **THEN** no image is built

#### Scenario: Maintainer asks for a test build

- **WHEN** a maintainer adds the label `build` to a pull request
- **THEN** the full test set runs once for the current state of that pull request

#### Scenario: Another label

- **WHEN** a different label is added to a pull request
- **THEN** no image is built

### Requirement: Tests run on native hardware

Every distro SHALL be tested on real amd64 and real ARM64 runners, not through emulation.

#### Scenario: Pull request build

- **WHEN** a build runs for a pull request
- **THEN** all 6 combinations of distro and architecture are built and tested
- **AND** nothing is published

### Requirement: Publish all or nothing

Published tags MUST change only after every combination passes its tests in the same run.

#### Scenario: One combination fails

- **GIVEN** a run on the main branch
- **WHEN** the Fedora ARM64 test fails
- **THEN** no published tag changes for any distro

### Requirement: Publish exactly what was tested

Each published tag MUST point to the same image content that passed the tests, not to a later rebuild.

#### Scenario: Compare tested and published images

- **WHEN** a run publishes an image
- **THEN** the digest for each architecture under the tag matches the digest that the tests used

### Requirement: Tags never move backwards

Publishing runs SHALL NOT overlap. A run SHALL change tags only if its commit is the latest commit on the main branch at that moment and no newer publishing run on the main branch has completed, whatever its result.

#### Scenario: Two publishing runs close together

- **GIVEN** a publishing run is in progress
- **WHEN** a second publishing run starts
- **THEN** the second run waits for the first to finish, or is replaced by an even newer run

#### Scenario: Old run or other branch

- **WHEN** a run for an older commit is repeated, or a manual run starts from another branch
- **THEN** no published tag changes

#### Scenario: Older run for the same commit

- **GIVEN** a newer publishing run on the main branch has completed, also when it failed
- **WHEN** an older run for the same commit is repeated
- **THEN** no published tag changes

### Requirement: Predictable tags

Each image SHALL have a rolling distro tag, a distro version tag, and a dated tag that is never reused, even when a run is repeated.

#### Scenario: Tags for Ubuntu

- **WHEN** a run publishes the Ubuntu 26.04 image on 5 January 2027
- **THEN** the tags `ubuntu`, `ubuntu-26.04` and `ubuntu-26.04-20270105.<run number>.<attempt>` point to the same image

#### Scenario: No default distro

- **WHEN** a user looks for a `latest` tag
- **THEN** none exists, so the user must choose a distro

### Requirement: Weekly security rebuild

Images for the current version of each distro, which is the one the repository builds, SHALL be rebuilt, tested and published at least weekly from the current base images. Each build SHALL also install the updates that are waiting for the base image. On Ubuntu and Debian these are all updates that can be installed without removing a package. On Fedora these are the updates that Fedora marks as security updates. A build MUST fail when it cannot read the package lists or cannot install one of these updates.

#### Scenario: Scheduled run

- **WHEN** the weekly schedule runs and all tests pass
- **THEN** the rolling tags and the version tags of the current distro versions point to newly built images

#### Scenario: Move to a new distro version

- **GIVEN** maintainers have replaced Fedora 45 with Fedora 46
- **WHEN** a run publishes the Fedora 46 image
- **THEN** the tags `fedora` and `fedora-46` point to that image
- **AND** `fedora-45` still points to its last image and is not rebuilt

#### Scenario: Base image lacks an update

- **GIVEN** a distro has published an update that this requirement covers, and its base image does not have it yet
- **WHEN** the image is built
- **THEN** the build installs that update

#### Scenario: Package list out of reach

- **WHEN** a build cannot download one of the package lists of its distro
- **THEN** the build fails and no published tag changes

### Requirement: Updates arrive as pull requests

New versions of mise and the GitHub Actions SHALL be proposed as pull requests. A maintainer can run the full test set with the label `build`. They MUST NOT be merged automatically.

#### Scenario: New mise release

- **WHEN** a newer mise image than the one in use exists at the weekly check
- **THEN** a pull request proposes the new version

#### Scenario: New distro version

- **WHEN** a new or development version of a distro appears
- **THEN** no pull request proposes it, because maintainers choose distro versions by hand

### Requirement: Public access and traceable source

Published images SHALL be available without signing in, and MUST name their source repository, commit, mise version, title, description, build time and maintainer in image labels.

#### Scenario: Anonymous pull

- **WHEN** a user who is not signed in pulls a tag
- **THEN** the pull succeeds

#### Scenario: Inspect an image

- **WHEN** a user inspects the labels of a published image
- **THEN** the labels show the repository address, the commit and the mise version
- **AND** the title, description, build time and maintainer are those of this project, not of the base image

### Requirement: Least privilege publishing

Publishing SHALL use only the short-lived token that GitHub Actions provides. Jobs triggered by pull requests MUST NOT have permission to write packages.

#### Scenario: Pull request from a fork

- **WHEN** a maintainer starts a build for a pull request from a fork
- **THEN** its jobs run with read-only permissions and without repository secrets
