# Modern Build Template — RUNBOOK

Operational details for building and running Python binaries with the modern stack (OpenSSL 3.3 LTS + Python 3.12) on a Debian 8 base (glibc 2.19).

## Stack Details

### Versions (as of 2026-01)
- **Base OS**: Debian 8 Jessie (archived, EOL — used only as a glibc 2.19 compatibility layer)
- **glibc**: 2.19
- **OpenSSL**: 3.3.2 LTS (supported until April 2027)
- **Python**: 3.12.7 (supported until Oct 2028)
- **PyInstaller**: 6.11.1

### Build Architecture
```
[Debian 8 base (glibc 2.19)]
    ↓
[Build OpenSSL 3.3 from source]
    ├─ Install to: /usr/local/ssl3
    ├─ Libraries: /usr/local/ssl3/lib64
    └─ Binary: /usr/local/ssl3/bin/openssl
    ↓
[Build Python 3.12 from source]
    ├─ Link against: OpenSSL 3.3 (via LDFLAGS + rpath)
    ├─ Install to: /usr/local/python-3.12.7
    └─ Binary: /usr/local/bin/python3 → /usr/local/python-3.12.7/bin/python3
    ↓
[Install PyInstaller 6.x]
    └─ Bundles: Python + OpenSSL + app code → single binary
    ↓
[Output: dist/myapp-YYYYMMDD]
    ├─ glibc 2.19+ compatible
    ├─ Self-contained (includes OpenSSL 3.3 libs)
    └─ Runs on: Debian 8+, Ubuntu 14.04+, CentOS 7+
```

## glibc Compatibility Floor

**Target minimum**: glibc 2.19 (Debian 8, 2015)

Binary runs on:
- Debian 8+ (glibc 2.19+)
- Ubuntu 14.04+ / 18.04+ (glibc 2.19+ / 2.27)
- CentOS/RHEL 7+ (check other compat libs)
- Any modern Linux (2015+)

Binary will NOT run on: Debian 7 (glibc 2.13), Ubuntu 12.04 (2.15), CentOS 6 (2.12).

Check the target: `ldd --version` — 2.19 or higher is compatible.

## OpenSSL 3.3 LTS Details

### Why OpenSSL 3.3 LTS?
- Actively supported (security patches until April 2027)
- urllib3 2.x compatible — no version pinning needed
- Modern TLS: TLS 1.3, modern ciphers
- Stable API across the 3.x series

### Verification inside the container
```bash
docker run --rm pyinstaller-modern:latest bash -c "
  /usr/local/ssl3/bin/openssl version &&
  python3 -c 'import ssl; print(ssl.OPENSSL_VERSION)'
"
```
Both lines should print the same OpenSSL 3.3.x version.

### Bundled libraries
PyInstaller bundles the OpenSSL 3.3 shared libraries (`libssl.so.3` ~800 KB, `libcrypto.so.3` ~4 MB). The binary is **self-contained** — no OpenSSL installation needed on the target.

## Python 3.12 Details

### Compatibility notes
Most Python 3.7/3.8 code runs on 3.12 without changes. Key differences:

**Removed modules**: `asynchat`, `asyncore` (use `asyncio`), `distutils` (use `setuptools`), `imp` (use `importlib`).

**Behavior changes**: `datetime.utcnow()` is deprecated (use `datetime.now(timezone.utc)`).

See: https://docs.python.org/3/whatsnew/3.12.html

## Build Times

- **First build**: ~30-40 min total (OpenSSL compile ~8-12 min, Python compile ~15-20 min, PyInstaller ~2-3 min, binary ~2-5 min)
- **Cached build**: ~2-5 min (Docker layers cached; only PyInstaller re-runs)

Optimization tips:
1. Don't rebuild the image unless stack versions change (Docker layer cache).
2. `.wheels/` persists pip-built wheels across builds.
3. If building multiple apps, reuse the same builder image.

## Wheel Caching

```
.wheels/            # host directory, git-ignored, persists across builds
```
The build mounts `.wheels/` → `/wheels`, pre-builds wheels with `pip wheel -r requirements.txt -w /wheels`, then installs with `--no-index --find-links=/wheels` (falling back to the network).

Clear with `rm -rf .wheels/*` if you hit version conflicts after changing pins.

## Reproducible Builds

```bash
STAMP=20260110-1200 ./scripts/build-binaries.sh --spec pyinstaller/myapp.spec
```
Variables set inside the container: `TZ=UTC`, `SOURCE_DATE_EPOCH` (derived from `STAMP`), `PYTHONHASHSEED=0`.

## Runtime Dependencies

### Required (always)
- glibc ≥ 2.19

### Optional (app-dependent)
GUI/OpenCV apps need system libs on the target:
`libgtk2.0-0 libxext6 libxrender1 libsm6 libgl1-mesa-glx libglib2.0-0`

Check with `ldd dist/myapp-YYYYMMDD` — no "not found" entries should appear (the build's ldd audit enforces this at build time too).

## Proxy & CA Trust

Build-time proxy:
```bash
HTTP_PROXY=http://proxy:3128 HTTPS_PROXY=http://proxy:3128 \
  ./scripts/build-binaries.sh --spec pyinstaller/myapp.spec
```
The proxy is used for downloading the OpenSSL/Python sources and for pip.

Custom CA: bake into the image (`COPY my-ca.crt /usr/local/share/ca-certificates/` + `update-ca-certificates`) or mount certs and set `REQUESTS_CA_BUNDLE`/`SSL_CERT_FILE`.

## Version Metadata

The build invokes `./save_git_info.sh` (if present) to write `git_info.py` with `__version__`, `__branch__`, `__commit__`, `__build_source__`, `__version_source__` (git-ignored). Use in your app:
```python
try:
    from git_info import __version__, __commit__
except Exception:
    __version__, __commit__ = "0.0.0-dev", "unknown"
```

## Troubleshooting

### Build fails: cannot download OpenSSL/Python
- Check network connectivity; set `HTTP_PROXY`/`HTTPS_PROXY` if behind a proxy.
- openssl.org redirects downloads to GitHub releases; wget follows the redirect.

### Python linked against wrong OpenSSL
- Symptom: `python3 -c 'import ssl; print(ssl.OPENSSL_VERSION)'` shows something other than 3.x (the Dockerfile asserts this at build time).
- Fix: rebuild with `--no-cache`; ensure `LDFLAGS` includes `-Wl,-rpath,/usr/local/ssl3/lib64`.

### Binary fails: "GLIBC_2.XX not found"
- The target has older glibc than 2.19. Cannot be fixed from the build side; upgrade the target.

### Binary fails: "libssl.so.3 not found"
- PyInstaller didn't bundle the OpenSSL libs. Add to the spec:
  ```python
  a.binaries += [
      ('libssl.so.3', '/usr/local/ssl3/lib64/libssl.so.3', 'BINARY'),
      ('libcrypto.so.3', '/usr/local/ssl3/lib64/libcrypto.so.3', 'BINARY'),
  ]
  ```

### ImportError: "No module named 'X'"
- Add to `hiddenimports` in the spec; check PyInstaller warnings during build.

### Spec file crashes with TypeError on Analysis/PYZ arguments
- PyInstaller 6.x removed the 5.x-era spec arguments (`cipher`/`block_cipher`, `a.zipfiles`, `win_no_prefer_redirects`, `win_private_assemblies`). Use `pyinstaller/example.spec` as the reference shape.

### Binary too large (>100 MB)
- Use `excludes=['matplotlib', 'scipy', 'pandas', 'tkinter']` in the spec for unused heavyweight modules.

## Security Notes

- Monitor OpenSSL advisories: https://www.openssl.org/news/secadv.html — rebuilding with a patched version is a two-line ARG change (see UPGRADE.md).
- Do not embed secrets in binaries; load config at runtime.
- Containers run as your host UID:GID with a read-only source mount.

## Maintenance Checklist

Quarterly:
- [ ] Check OpenSSL and Python security advisories
- [ ] Update PyInstaller if a new stable version is available

Annually:
- [ ] Review OpenSSL/Python EOL timelines against your support window
- [ ] Update requirements-template.txt with tested versions
- [ ] Test binaries on the newest target systems you support

Before OpenSSL 3.3 EOL (April 2027):
- [ ] Execute the 3.5 LTS upgrade (UPGRADE.md)

## Support Timeline Summary

| Component | Version | Release | EOL |
|-----------|---------|---------|-----|
| OpenSSL | 3.3 LTS | 2024-04 | 2027-04 |
| Python | 3.12 | 2024-10 | 2028-10 |
| Debian 8 base | Jessie | 2015-04 | EOL (compat layer only) |
| glibc floor | 2.19 | 2014-02 | N/A |

Planned upgrades: OpenSSL 3.3 → 3.5 LTS (before April 2027), optionally Python 3.12 → 3.13 (~2028).
