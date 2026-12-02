# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

A template for compiling Python apps into self-contained PyInstaller onefile binaries
that run on Debian 8 (Jessie, glibc 2.19) and anything newer. All building happens in
a Jessie Docker image. Two builders:

- `docker/Dockerfile.pbs` (default on branch `pbs-builder`): python-build-standalone
  CPython 3.13 (own OpenSSL 3.5, glibc floor 2.17) + PyInstaller 6.22.3. The tarball is
  fetched and sha256-checked in a bookworm stage, because Jessie cannot do TLS to GitHub.
- `docker/Dockerfile.debian8` (legacy, default on `main`): compiles OpenSSL 1.0.2u and
  Python 3.8.18 from source, PyInstaller 5.13.2. Kept for sites that refuse
  third-party-built interpreters.

There is no application code of substance:
`hello.py` and `app.py` are samples to be replaced.

Branches: `main` is the EOL stack (OpenSSL 1.0.2u, urllib3 pinned < 2.0).
`pbs-builder` adds the PBS builder; status and open items in `TODO.md`.
`origin/modern-stack` keeps the Jessie base but uses OpenSSL 3.3 + Python 3.12 +
PyInstaller 6.11.1. Fixes to shared files (build script, spec handling) often apply
to both; see `TODO.md` "Branch notes".

## Commands

The scripts are bash and need Docker and `id -u`/`id -g`; run them on Linux or WSL,
not from PowerShell or Git Bash (Git Bash rewrites `/mnt/c/...` and volume paths).
From Windows: `wsl -d Ubuntu-22.04 -- bash -lc 'cd /mnt/c/... && ./smoke-test.sh'`.
`package-debs.sh` also needs `dpkg-deb` on the host.

```bash
./smoke-test.sh                                            # the only test: build hello.py, run it, print builder's ssl.OPENSSL_VERSION
./scripts/build-binaries.sh --entry hello.py --name hello  # entry mode -> dist/hello
./scripts/build-binaries.sh --spec pyinstaller/example.spec # spec mode (name comes from the spec's EXE(name=...))
./package-debs.sh --binary dist/app --name my-app          # -> release/<STAMP>/my-app_<STAMP>_<ARCH>.deb
```

Legacy builder: add `--dockerfile docker/Dockerfile.debian8 --image pyinstaller-jessie`.

Env overrides: `IMAGE_NAME` (default `pyinstaller-jessie-pbs`), `DOCKERFILE`, `STAMP`, `HTTP_PROXY`,
`HTTPS_PROXY`, `NO_PROXY`. No lint, no unit tests.

## How a build flows (scripts/build-binaries.sh)

1. `docker build` tags the image `:latest` and `:<STAMP>` every run.
2. `docker run` as host UID:GID, repo mounted read-only at `/work`, `dist/` at `/out`,
   `.wheels/` at `/wheels`. Everything inside is one `bash -lc '...'` string; edits there
   must keep `;` terminators and single-quote safety.
3. Inside: `cp -r /work /tmp/src`, run `save_git_info.sh` (writes `git_info.py`,
   git-ignored), `pip wheel` into `/wheels` then install from it with network fallback.
4. Adds `opencv_python.libs`, `Pillow.libs`, `numpy.libs` from site-packages to
   `LD_LIBRARY_PATH` so PyInstaller finds vendored native libs. Other `*.libs` dirs are
   not detected.
5. PyInstaller writes to `/tmp/dist` and `/tmp/build`; files are copied to `/out` and
   every ELF is `ldd`-audited. Unresolved lib = exit 17; no artifacts = exit 3;
   no spec/entry = exit 2.

## Things that bite

- Line endings: `.gitattributes` forces LF. Before it, `core.autocrlf=true` checkouts
  gave the .sh files CRLF and `save_git_info.sh` failed silently in the builder.
- The in-container script runs under `bash -lc`; Jessie's `/etc/profile` resets PATH.
  Builders must put `python3`/`pip3` in `/usr/local/bin`, not only via `ENV PATH`.
- urllib3 >= 2.0 needs OpenSSL >= 1.1.1. On the legacy builder the build succeeds and the binary
  fails at runtime with SSL errors. Keep `urllib3<2.0` (see `requirements-template.txt`).
- `--spec` and `--entry` paths are relative to the repo root (resolved inside `/tmp/src`).
  A missing `--spec` file exits 1 (on `pbs-builder`; on `main` it silently falls
  through to entry mode).
- Specs: `--specpath` is invalid together with a `.spec` file, and `__file__` is undefined
  inside a spec; use the injected `SPECPATH` global. PyInstaller 6 removed `cipher`, `a.zipfiles`,
  `a.zipped_data` and `win_*`; `example.spec` on `pbs-builder` avoids them.
- `example.spec` only populates `hiddenimports` when both `imageio` and `PIL` import;
  otherwise it is an empty list.
- `SOURCE_DATE_EPOCH` is meant to derive from `STAMP`, but `date -d "YYYYMMDD-HHMM"`
  does not parse, so it always falls back to "now". `--stamp` is parsed after the epoch
  is computed and never affects it anyway. The docs' reproducibility claim is wrong
  [OBSERVED 2026-12-02, GNU date in Git Bash].
- Failures are swallowed in a few places: `save_git_info.sh ... || true`,
  `pip wheel ... || true`. A broken wheel cache shows up as a network install, not
  an error. Clear with `rm -rf .wheels/*` after changing pins.
- The `.libs` auto-detect in step 4 scans `site.getsitepackages()`, but non-root pip
  installs land in the user site under `HOME=/tmp`, so it probably finds nothing
  [INFERRED].
- `pyinstaller/cv2_runtime_hook.py` only probes `cv2/python-3.7` and `cv2/python-3.8`.
- The Dockerfile uses archived Jessie repos with `[trusted=yes]` and Valid-Until checks
  disabled; that is deliberate, not an oversight.
- `PLAN.md` is git-ignored (AI session plans).

## Docs in the repo

`README.md` (overview, options), `RUNBOOK.md` (glibc floor, TLS, runtime libs,
troubleshooting), `PYTHON-FLASK-COMPILATION-HOWTO.md` (Flask bundling, config lookup
order, `resource_path` via `sys._MEIPASS`), `TODO.md` (open items, branch notes).
Keep README/RUNBOOK in sync when changing build behaviour; they duplicate each other.
