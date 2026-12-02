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

- [ ] Branch `pbs-builder`: Jessie builder that unpacks a PBS tarball (sha256-checked)
      instead of compiling OpenSSL/Python. Test `hello.py` + a `requests` HTTPS call.
- [ ] Confirm PyInstaller works with PBS's libpython (needs a shared lib).
- [ ] Run the result on a real Debian 8 host before trusting it.
- [ ] If it holds: retire `modern-stack` and the urllib3 < 2.0 pin. Keep the old
      Dockerfile only as fallback for hosts below glibc 2.17 or sites that refuse
      third-party-built interpreters.

## Branch notes (2026-07)

- `modern-stack` branch: same Debian 8/glibc 2.19 target, but OpenSSL 3.3 LTS + Python 3.12 + PyInstaller 6.11.1 (urllib3 2.x works). See its README/UPGRADE.md.
- [ ] The modern branch's OpenSSL upgrade docs were written in early 2026 and treat 3.5 LTS as "expected ~April 2026" — verify actual OpenSSL 3.5/3.6 release status and EOL dates against openssl.org before executing the upgrade, and refresh UPGRADE.md/RUNBOOK.md dates.
- [ ] Spec-mode fixes made here (2026-07: `--specpath` is invalid with a .spec file; `__file__` undefined in specs — use `SPECPATH`; PyInstaller 6.x removed `cipher`/`a.zipfiles`/`win_*` spec args) are worth backporting to the internal templates this repo mirrors — spec mode there fails the same way.
- [ ] Decide whether `main` (EOL stack, urllib3 pinned) should eventually be retired in favor of `modern-stack` as the default branch.
