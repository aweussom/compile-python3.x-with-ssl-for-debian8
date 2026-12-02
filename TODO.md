# Next steps

- [ ] Add `tag-release.sh` that reads git metadata (from `git_info.py` or `git describe`) and creates/pushes an annotated tag automatically.
- [ ] Experiment with PyInstaller `--version-file` to embed richer metadata (version, build source, timestamp) into the binary resources.
- [ ] Decide whether `tag-release.sh` should write a lightweight `git_info.txt` for human consumption alongside the binary or reuse `git_info.py`.
- [ ] Add a minimal GitHub Actions workflow to run `./smoke-test.sh` on push and optionally publish artifacts for tagged builds.

## Replace the source-built Python with python-build-standalone (2026-12)

python-build-standalone (astral-sh, what `uv python install` fetches) builds x86_64
Linux on a Debian Jessie base, glibc floor 2.17, OpenSSL compiled in [DOCUMENTED,
technotes 20260901]. That makes the OpenSSL 1.0.2u + Python 3.8 compile steps redundant.
It ships an interpreter, not a frozen app, so PyInstaller, the ldd audit and the .deb
step stay.

- [x] Branch `pbs-builder`: `docker/Dockerfile.pbs`, PBS 20261201 / CPython 3.13.18
      (`install_only_stripped`), PyInstaller 6.22.3. [OBSERVED 2026-12-02]:
      OpenSSL 3.5.10, `libpython3.13.so.1.0` is shared, pip over TLS works inside
      Jessie, onefile `hello` and a `requests` HTTPS script (urllib3 2.8.0) build,
      pass ldd, and run on clean `debian:jessie` and `ubuntu:24.04` containers with
      no Python installed. Sizes: hello 12.4 MB, requests app 15.4 MB. With the
      unstripped tarball they were 38.8 / 41.8 MB.
- [x] Wired in: `build-binaries.sh` defaults to `Dockerfile.pbs` / image
      `pyinstaller-jessie-pbs`; `--dockerfile docker/Dockerfile.debian8 --image
      pyinstaller-jessie` selects the legacy builder. `--spec` with a missing file now
      exits 1 instead of falling through to entry mode. `example.spec` no longer uses
      5.x-only args. [OBSERVED 2026-12-02, run from WSL]: `smoke-test.sh` passes,
      `--spec pyinstaller/example.spec` builds and runs.
- [ ] Not tested through `build-binaries.sh`: a non-empty `requirements.txt`. The
      container runs as host UID, so pip falls back to a user install under
      `HOME=/tmp`. Worked by hand as root; the non-root path is unverified.
- [ ] The `EXTRA_LD` snippet in `build-binaries.sh` scans `site.getsitepackages()`,
      which excludes the user site where non-root pip installs land. It has likely
      never found anything, on either builder [INFERRED]. PyInstaller 6 hooks may make
      it unnecessary; check with opencv-python-headless before deleting it.
- [ ] Legacy builder not re-run with the new `example.spec`.
- [ ] README.md, RUNBOOK.md, requirements-template.txt still describe the OpenSSL
      1.0.2u stack and the urllib3 pin as the default.
- [ ] Size against the old builder not measured yet.
- [ ] Second output: no freezing. A .deb that installs the PBS interpreter plus a venv
      under `/opt/<app>` with a wrapper in `/usr/local/bin`. Removes hidden-import
      and data-file bundling, no per-start unpack to `/tmp` (noexec `/tmp` breaks
      onefile), and the interpreter can be inspected on the host. Larger package, not a
      single scp-able file. Same builder image; extend `package-debs.sh`.
- [ ] Run the result on a real Debian 8 host before trusting it. Containers share
      the Docker host kernel, so the old-kernel path is untested.
- [ ] If it holds: retire `modern-stack` and the urllib3 < 2.0 pin. Keep the old
      Dockerfile only as fallback for hosts below glibc 2.17 or sites that refuse
      third-party-built interpreters.

## Branch notes (2026-07)

- `modern-stack` branch: same Debian 8/glibc 2.19 target, but OpenSSL 3.3 LTS + Python 3.12 + PyInstaller 6.11.1 (urllib3 2.x works). See its README/UPGRADE.md.
- [ ] The modern branch's OpenSSL upgrade docs were written in early 2026 and treat 3.5 LTS as "expected ~April 2026" — verify actual OpenSSL 3.5/3.6 release status and EOL dates against openssl.org before executing the upgrade, and refresh UPGRADE.md/RUNBOOK.md dates.
- [ ] Spec-mode fixes made here (2026-07: `--specpath` is invalid with a .spec file; `__file__` undefined in specs — use `SPECPATH`; PyInstaller 6.x removed `cipher`/`a.zipfiles`/`win_*` spec args) are worth backporting to the internal templates this repo mirrors — spec mode there fails the same way.
- [ ] Decide whether `main` (EOL stack, urllib3 pinned) should eventually be retired in favor of `modern-stack` as the default branch.
