# Python Binary Build Template — RUNBOOK

This runbook documents operational details for building and running self-contained Python binaries produced by this template. It covers the minimum glibc baseline, TLS considerations, runtime libraries, and practical build/run recipes.

## Target & Glibc Floor
- Debian 8 (Jessie)
  - Base image: `debian:jessie` (EOL; archived repos)
  - Toolchain: custom Python 3.8.18 built against OpenSSL 1.0.2u
  - Expected glibc baseline: glibc ~2.19
  - Binary compatibility: runs on any distro with glibc >= 2.19 (Debian 8+, Ubuntu 14.04+, Ubuntu 18.04+, CentOS/RHEL 7+)

Note: Building on an older glibc yields binaries that run on newer systems with the same or higher glibc version, but not vice-versa. That is why this template targets Jessie only — a Jessie-built binary also runs on Ubuntu 18.04 and later.

## TLS Considerations
- Jessie's default OpenSSL is outdated and effectively broken for modern HTTPS. To ensure working TLS and a functional pip:
  - The builder compiles OpenSSL 1.0.2u into `/usr/local/ssl`.
  - Python 3.8.18 is built with rpath to `/usr/local/ssl/lib`.
- Verification inside the builder:
  - `python3 -c "import ssl, sys; print(sys.version); print(ssl.OPENSSL_VERSION)"`
- If you depend on HTTPS downloads at build time, ensure proxy/CA requirements are satisfied (see Proxy section below).

## urllib3 / OpenSSL Compatibility
**CRITICAL**: urllib3 2.0+ requires OpenSSL 1.1.1 or newer. This stack has OpenSSL 1.0.2u.

**Solution**: Pin urllib3 to version < 2.0 in your requirements.txt:
```
requests==2.31.0
urllib3<2.0,>=1.26.5
certifi>=2021.5.30
charset-normalizer>=2.0.0,<4.0
idna>=2.5,<4.0
```

**Why**:
- urllib3 1.26.x is the last version series supporting OpenSSL 1.0.2u
- requests 2.31.0 is compatible with urllib3 < 2.0
- Without this pinning, pip will install urllib3 2.x and your binary will fail at runtime with SSL errors — the build itself succeeds, so this is easy to miss

**Template**: See `requirements-template.txt` for a complete example with common dependencies pre-pinned.

## Runtime Libraries (Typical)
Some applications (e.g., ones using GUI OpenCV) require system runtime libs on the target host.
Install as needed (examples for Debian/Ubuntu):
- `libgtk2.0-0`
- `libxext6`
- `libxrender1`
- `libsm6`
- `libgl1-mesa-glx`
- `libglib2.0-0`
- Optional multimedia: `libavcodec*`, `libavformat*`, `libswscale*` (names vary by distro)

Tip: After building, run `ldd <binary>` and confirm there are no "not found" entries. The build script includes an automated ldd audit that fails the build on unresolved libraries.

## Reproducibility
- Builds set `TZ=UTC` and honor `SOURCE_DATE_EPOCH` where possible to reduce timestamp variance.
- Recommendations:
  - Export a fixed UTC stamp: `STAMP=$(date -u +%Y%m%d-%H%M)`
  - `SOURCE_DATE_EPOCH` is derived from the stamp automatically.
  - `PYTHONHASHSEED=0` is set inside the container for deterministic hashing.

## Wheel Caching
- To speed up repeated builds in air-gapped or slow environments, the build mounts a host cache:
  - Host path: `.wheels/` (git-ignored)
  - Container path: `/wheels`
- On first run, wheels are built with `pip wheel -r requirements.txt -w /wheels` (if a requirements file exists). Subsequent installs reuse cached wheels via `--no-index --find-links`.
- Clear the cache with `rm -rf .wheels/*` if you hit version conflicts after changing pins.

## Version Metadata
- If present, the build invokes `./save_git_info.sh` to write `git_info.py` containing `__version__`, `__branch__`, `__commit__`, plus `__build_source__` and `__version_source__` (the file is git-ignored).
- Use in your app:
  ```python
  try:
      from git_info import __version__, __commit__
  except Exception:
      __version__, __commit__ = "0.0.0-dev", "unknown"
  ```

## Build Recipes
- Entry mode (simple scripts):
  - `./scripts/build-binaries.sh --entry hello.py --name hello`
- Spec mode (recommended for real apps):
  - `./scripts/build-binaries.sh --spec pyinstaller/example.spec`
- Custom image name and/or fixed stamp:
  - `IMAGE_NAME=pybin STAMP=20260110-1200 ./scripts/build-binaries.sh --entry app.py --name app`

Artifacts land in `dist/`.

## Proxy & CA Trust
- The Dockerfile accepts `HTTP_PROXY`, `HTTPS_PROXY`, `NO_PROXY` build args and exports them in the image.
- The run phase inherits the same envs for pip if set on the host.
- For custom CAs, bake them into the builder image or mount them and configure `REQUESTS_CA_BUNDLE`/`SSL_CERT_FILE` as needed.

## ldd Audit
- After producing a binary, the build performs an `ldd` audit and fails the build (exit 17) if any dependencies are unresolved.
- Manual re-check:
  - `ldd dist/<binary>`

## Troubleshooting
- ImportError at runtime:
  - Rebuild ensuring the PyInstaller spec includes hidden imports and data files.
  - Confirm `LD_LIBRARY_PATH` was extended with any `*.libs` directories during packaging (the build script auto-detects `opencv_python.libs`, `Pillow.libs`, `numpy.libs`).
- GUI/OpenCV issues:
  - Install the runtime libs listed above on the target host.
  - For headless servers, package with `opencv-python-headless` instead and skip GUI libs.
- Jessie APT failures:
  - Archived repositories and `Acquire::Check-Valid-Until "false";` are handled in `docker/Dockerfile.debian8`.

## Security Notes
- Do not embed secrets or live configs into the binary.
- Use `.env` or `*.ini.local` for sensitive settings; commit only sanitized templates.

## Appendix: Glibc References
- Debian 8 (Jessie): glibc 2.19
- Ubuntu 14.04: glibc 2.19
- Ubuntu 18.04: glibc 2.27
- Debian 10: glibc 2.28

A Jessie-built binary runs on all of the above; nothing older than glibc 2.19.
