# Notch Central Local Workflow

This fork keeps the upstream project intact while giving us a separate app identity for local development and installation.

## Remotes and Branches

- `central`: `https://github.com/chanj45/notch-central.git`
- `upstream`: original source project at `https://github.com/TheBoredTeam/boring.notch.git`
- `origin`: legacy fork remote, if present
- `dev`: local integration branch that tracks the active Notch Central remote
- `feature/*`: custom work branches for Notch Central changes

## App Identity

- App name: `Notch Central`
- Bundle ID: `com.chanj45.notchcentral`
- Helper bundle ID: `com.chanj45.notchcentral.helper`
- Default install path: `/Applications/Notch Central.app`

## Local Commands

Build and run from derived data:

```bash
./script/build_and_run.sh
```

Build and install into `/Applications`:

```bash
./script/build_and_run.sh --install
```

Build, install, and launch the installed app:

```bash
./script/build_and_run.sh --install-run
```

Build, install, launch, and verify that the process started:

```bash
./script/build_and_run.sh --verify-installed
```

If you want to install somewhere else, override the target directory:

```bash
INSTALL_DIR="$HOME/Applications" ./script/build_and_run.sh --install-run
```

## Updating From Upstream

Sync the shared `dev` branch from upstream before starting new feature work:

```bash
git checkout dev
git fetch upstream origin
git merge upstream/dev
git push origin dev
```

Create custom work on top of `dev`:

```bash
git checkout -b feature/your-feature-name
```

If upstream changes conflict with custom identity changes, reapply them on the feature branch instead of changing `upstream` history.
