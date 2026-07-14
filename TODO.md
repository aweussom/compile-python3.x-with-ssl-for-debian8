# Next steps

- [ ] Add `tag-release.sh` that reads git metadata (from `git_info.py` or `git describe`) and creates/pushes an annotated tag automatically.
- [ ] Experiment with PyInstaller `--version-file` to embed richer metadata (version, build source, timestamp) into the binary resources.
- [ ] Decide whether `tag-release.sh` should write a lightweight `git_info.txt` for human consumption alongside the binary or reuse `git_info.py`.
- [ ] Add a minimal GitHub Actions workflow to run `./smoke-test.sh` on push and optionally publish artifacts for tagged builds.

## Branch notes (2026-07)

- `modern-stack` branch: same Debian 8/glibc 2.19 target, but OpenSSL 3.3 LTS + Python 3.12 + PyInstaller 6.11.1 (urllib3 2.x works). See its README/UPGRADE.md.
- [ ] The modern branch's OpenSSL upgrade docs were written in early 2026 and treat 3.5 LTS as "expected ~April 2026" — verify actual OpenSSL 3.5/3.6 release status and EOL dates against openssl.org before executing the upgrade, and refresh UPGRADE.md/RUNBOOK.md dates.
- [ ] Spec-mode fixes made here (2026-07: `--specpath` is invalid with a .spec file; `__file__` undefined in specs — use `SPECPATH`; PyInstaller 6.x removed `cipher`/`a.zipfiles`/`win_*` spec args) are worth backporting to the internal templates this repo mirrors — spec mode there fails the same way.
- [ ] Decide whether `main` (EOL stack, urllib3 pinned) should eventually be retired in favor of `modern-stack` as the default branch.
