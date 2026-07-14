# Compile Python to standalone Linux binaries — modern stack

Build self-contained Linux binaries from Python scripts targeting **Debian 8 (Jessie)** with a **modern, long-term supported stack**:

- **Base**: Debian 8 (glibc 2.19) - maximum backward compatibility
- **OpenSSL**: 3.3 LTS (April 2024 - April 2027), with a planned upgrade path to 3.5 LTS
- **Python**: 3.12.7 (Oct 2024 - Oct 2028)
- **PyInstaller**: 6.11.1
- **urllib3**: 2.x fully supported

This is the `modern-stack` branch. The `main` branch carries the legacy stack (OpenSSL 1.0.2u + Python 3.8), which is simpler and battle-tested but locks you to urllib3 < 2.0 and EOL components.

## Why this branch?

It solves a specific problem: **running modern Python applications on old systems while maintaining security support**.

- **Target systems**: legacy Debian 8 machines (glibc 2.19) that cannot be OS-upgraded
- **Modern libraries need**: urllib3 2.x (requires OpenSSL 1.1.1+)
- **Security requirement**: an actively maintained OpenSSL with TLS updates

The trick: build on a Debian 8 base (so binaries stay glibc 2.19 compatible) but compile OpenSSL 3.3 LTS and Python 3.12 from source. Modern libraries then work on ancient systems, and both components keep receiving upstream security patches for years.

## Quick start

```bash
./scripts/build-binaries.sh --entry hello.py --name hello
# Output: dist/hello-YYYYMMDD (date-stamped binary)
./dist/hello-*
```

The test app prints Python 3.12.x, OpenSSL 3.3.x, urllib3 2.x support, and glibc compatibility info.

Deploy to any Linux with glibc ≥ 2.19: Debian 8+, Ubuntu 14.04+ (so also 18.04+), CentOS/RHEL 7+.

## Using in your project

1. Copy this template into your project (or just `docker/`, `scripts/`, and `save_git_info.sh`).
2. Copy `requirements-template.txt` to `requirements.txt` and uncomment the packages you need. Key change from the legacy stack: **urllib3 2.x now works, no pinning needed**.
3. Copy `pyinstaller/example.spec` to `pyinstaller/myapp.spec` and point it at your entry script; add hidden imports and data files as needed.
4. Build:
```bash
# Spec mode (recommended)
./scripts/build-binaries.sh --spec pyinstaller/myapp.spec

# Simple entry mode
./scripts/build-binaries.sh --entry myapp.py --name myapp

# Fixed stamp (reproducible builds)
STAMP=20260315-1200 ./scripts/build-binaries.sh --spec pyinstaller/myapp.spec

# Behind a proxy
HTTP_PROXY=http://proxy:3128 HTTPS_PROXY=http://proxy:3128 \
  ./scripts/build-binaries.sh --spec pyinstaller/myapp.spec
```

## Key features

- **Date-stamped output**: binaries land in `dist/` as `<name>-YYYYMMDD` — easy versioning without conflicts, flat directory for simple deployment scripts.
- **urllib3 2.x support**: `import requests` just works, no OpenSSL-driven pinning.
- **Wheel caching**: first image build ~25-35 min (compiles OpenSSL + Python); afterwards Docker layers and the `.wheels/` cache bring builds down to ~2-5 min.
- **Reproducible builds**: `TZ=UTC`, `SOURCE_DATE_EPOCH` (derived from `STAMP`), `PYTHONHASHSEED=0`.
- **ldd audit**: build fails if the produced binary has unresolved library dependencies.
- **Checksummed sources**: OpenSSL and Python tarballs are SHA256-verified in the Dockerfile.
- **Easy upgrades**: stack versions are `ARG`s at the top of `docker/Dockerfile.debian8-modern`; see `UPGRADE.md` for the step-by-step OpenSSL upgrade procedure.

## Differences from the legacy stack (main branch)

| Feature | Legacy (main) | Modern (this branch) |
|---------|---------------|----------------------|
| **OpenSSL** | 1.0.2u (EOL 2019) | 3.3 LTS (EOL 2027) → 3.5 LTS |
| **Python** | 3.8.18 (EOL 2024) | 3.12.7 (EOL 2028) |
| **PyInstaller** | 5.13.2 | 6.11.1 |
| **urllib3** | < 2.0 (pinned) | 2.x+ (unrestricted) |
| **Flask** | 2.0.x max | 3.x supported |
| **glibc floor** | 2.19 (Debian 8) | 2.19 (same) |
| **Output** | `dist/<name>` | `dist/<name>-YYYYMMDD` |
| **First build time** | ~15-20 min | ~25-35 min |

## Migration from the legacy stack

1. Update requirements.txt:
```diff
- requests==2.31.0
- urllib3<2.0,>=1.26.5  # Pinned for OpenSSL 1.0.2u
+ requests>=2.32.0
+ urllib3>=2.2.0        # Works with OpenSSL 3.3
```
2. Update spec files for PyInstaller 6.x: the 5.x-era arguments (`block_cipher`/`cipher`, `a.zipfiles`, `win_no_prefer_redirects`, `win_private_assemblies`) were **removed** in 6.0 — see `pyinstaller/example.spec` for the 6.x shape. Use `APP_ROOT` for path resolution (the build script exports it).
3. Validate Python 3.12 compatibility: most 3.7/3.8 code runs unchanged; check for removed modules (`distutils`, `asynchat`, `imp`) — see [What's new in 3.12](https://docs.python.org/3/whatsnew/3.12.html).
4. Build, then test on a real target system before rolling out.

## Validation

```bash
file dist/myapp-*
ldd dist/myapp-* | grep "not found" || echo "OK"

# On the target system (needs glibc >= 2.19; check with: ldd --version)
scp dist/myapp-20260315 target-host:/tmp/ && ssh target-host '/tmp/myapp-20260315'
```

The bundled OpenSSL 3.3 ships inside the binary (`libssl.so.3`, `libcrypto.so.3`) — no OpenSSL installation needed on the target.

## OpenSSL upgrade strategy

- **Phase 1 (now)**: OpenSSL 3.3.2 — stable, supported until April 2027.
- **Phase 2**: upgrade to OpenSSL 3.5.x LTS once validated on your targets — single upgrade instead of two (skip 3.4), supported into 2029+.
- **Phase 3 (2029+)**: re-evaluate whether the Debian 8 floor is still needed; if not, move to a newer base.

Upgrading is two lines in `docker/Dockerfile.debian8-modern`:
```dockerfile
ARG OPENSSL_VERSION=3.5.x
ARG OPENSSL_SHA256=<checksum from openssl.org>
```
then rebuild with `--no-cache`. Full procedure, verification steps, and rollback: **UPGRADE.md**.

## Documentation

- **README.md** (this file): quick start and usage
- **RUNBOOK.md**: operational details, troubleshooting, runtime requirements
- **UPGRADE.md**: OpenSSL/Python upgrade procedures
- **requirements-template.txt**: dependency template with modern versions
- **PYTHON-FLASK-COMPILATION-HOWTO.md**: packaging a Flask app as a binary

## License
See `LICENSE`.
