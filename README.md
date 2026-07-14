# Compile Python to standalone Linux binaries (PyInstaller + Docker)

Build self-contained Linux binaries from Python scripts inside Docker, targeting Debian 8 (Jessie). No local Python toolchain required. Because the binaries are built against glibc 2.19, they run unchanged on anything newer — Debian 8+, Ubuntu 14.04+, Ubuntu 18.04+, CentOS/RHEL 7+.

Created to solve OpenSSL compatibility issues when running modern Python tools on legacy Debian 8 infrastructure: the builder image rebuilds OpenSSL 1.0.2u and compiles Python 3.8.x against it to restore working SSL on the EOL base.

## What's inside
- `docker/Dockerfile.debian8` – reproducible builder image (OpenSSL 1.0.2u + Python 3.8.18 + PyInstaller 5.13.2).
- `scripts/build-binaries.sh` – build entrypoint: builds the image, runs PyInstaller in an isolated container with wheel caching, reproducibility envs, and an ldd audit; writes binaries to `dist/`.
- `pyinstaller/example.spec` – example spec showing hidden imports, data bundling (templates/static, Pillow/ImageIO), and OpenCV lib collection.
- `pyinstaller/cv2_runtime_hook.py` – runtime hook for OpenCV bundles.
- `app.py` – tiny sample entrypoint; replace with your own application.
- `hello.py` – even smaller smoke-test script to prove the toolchain works.
- `requirements.txt` – where you pin dependencies for the build.
- `requirements-template.txt` – dependency template with the critical urllib3/OpenSSL pinning pre-filled.
- `package-debs.sh` – optional step to wrap the built binary into a .deb with a date-based version.
- `save_git_info.sh` – optional helper to generate `git_info.py` from your current Git state.
- `RUNBOOK.md` – operational notes: glibc floor, TLS caveats, runtime libs, troubleshooting.
- `PYTHON-FLASK-COMPILATION-HOWTO.md` – how to compile a more complicated (Flask) app for distribution.

## Quick start
```bash
./scripts/build-binaries.sh --entry hello.py --name hello
# dist/hello now contains a self-contained binary
./dist/hello

# or the slightly bigger demo app:
./scripts/build-binaries.sh --entry app.py --name app
./dist/app --help
```

## Options
- `--entry FILE` – Python entrypoint to compile (onefile mode).
- `--name NAME` – output binary name (default: `app`).
- `--spec FILE` – use a PyInstaller spec file instead (recommended for real apps).
- `--image NAME` – Docker image name (default: `pyinstaller-jessie`).
- `--stamp YYYYMMDD-HHMM` – UTC stamp for image tags (default: now).

Environment overrides: `IMAGE_NAME`, `STAMP`, `HTTP_PROXY`, `HTTPS_PROXY`, `NO_PROXY`.

## Recommended: use a PyInstaller .spec file
Entry mode works for simple scripts; use a `.spec` file for real apps to control:
- Hidden imports (numpy, PIL internals, flask, jinja2, etc.)
- Bundled data (`templates/`, `static/`, plugin folders)
- Runtime hooks (e.g., OpenCV) and binary inclusion
- Output name

Place specs under `pyinstaller/` and build with:
```bash
./scripts/build-binaries.sh --spec pyinstaller/mytool.spec
```
See `pyinstaller/example.spec` for a full-featured starting point.

### What is a runtime hook?
A PyInstaller runtime hook is a small Python file executed before your app's entry point inside the frozen binary. Use it to adjust `sys.path`, set environment variables, or pre-import modules so PyInstaller includes the right plugins/backends. Example: `pyinstaller/cv2_runtime_hook.py` ensures `cv2` is imported from the bundled files, not host site-packages. Include it in a spec via `runtime_hooks=['pyinstaller/cv2_runtime_hook.py']`.

## urllib3 / OpenSSL compatibility
**CRITICAL** if your application uses `requests` or any HTTP client library:
- urllib3 2.0+ requires OpenSSL 1.1.1 or newer.
- This stack has OpenSSL 1.0.2u (the newest that fits the Jessie/glibc 2.19 target).
- **Without proper pinning, your build will succeed but fail at runtime with SSL errors.**

Use the provided `requirements-template.txt`, which pins:
```
requests==2.31.0
urllib3<2.0,>=1.26.5
```
See `RUNBOOK.md` for the detailed explanation.

## Full flow (opinionated)
1) Write code: put your entry script in the repo (e.g., `app.py`).
2) Pin dependencies: copy `requirements-template.txt` to `requirements.txt` and uncomment what you need — keep the urllib3 pinning.
3) (Optional) Embed git metadata: the build runs `./save_git_info.sh` automatically to generate `git_info.py` so your binary knows its Git describe/branch/commit.
4) Build the binary: `./scripts/build-binaries.sh --entry app.py --name app` (or `--spec pyinstaller/app.spec`). The default version stamp is UTC `YYYYMMDD-HHMM`.
5) Package as .deb (optional): `./package-debs.sh --binary dist/app --name my-app` to get `release/<STAMP>/my-app_<STAMP>_<ARCH>.deb`.

## How it works
1) `docker/Dockerfile.debian8` uses Debian Jessie for broad glibc compatibility, rebuilds OpenSSL 1.0.2u, then compiles Python 3.8.x against it to restore working SSL, and finally installs PyInstaller.
2) `scripts/build-binaries.sh` builds the image (moving `latest` tag + stamped tag), mounts your source tree read-only, and copies it to a temporary workspace inside the container.
3) If `requirements.txt` is present, wheels are pre-built into the host-mounted `.wheels/` cache and installs prefer that cache — repeat builds are much faster and work air-gapped once warmed.
4) PyInstaller runs with `--distpath /tmp/dist` and `--workpath /tmp/build` to keep host directories clean; containers run as your host UID:GID so `dist/` artifacts are owned by you.
5) Shared-library wheels (e.g., `opencv_python`) often bundle `.libs/` folders; the script auto-detects these and adds them to `LD_LIBRARY_PATH` so PyInstaller can find the native artifacts.
6) Finished binaries are copied back to `dist/` on the host and audited with `ldd` — the build fails if any dependency is unresolved.

## Validation & reproducibility
The build script enforces a few guardrails:
- ldd audit: fails the build if any dependency is unresolved.
- Reproducibility: builds export `TZ=UTC` and set `SOURCE_DATE_EPOCH` (derived from `STAMP`). Pass a fixed `STAMP` to stabilize timestamps.
- Determinism: sets `PYTHONHASHSEED=0` inside the container.
- Wheel caching: host cache `.wheels/` is mounted to `/wheels` to speed repeated builds.

Manual checks:
```bash
file dist/*
ldd dist/* | grep "not found" || echo OK
./dist/app --help
```

## Smoke test (optional)
```bash
./smoke-test.sh
```
This rebuilds the image if needed, builds the `hello.py` binary, runs it to confirm output, and checks that SSL works inside the builder (`import ssl` shows the OpenSSL version).

## Proxies & CI
Docker builds accept `HTTP_PROXY`, `HTTPS_PROXY`, `NO_PROXY` as build args, and the run phase inherits the same envs for pip:
```bash
HTTP_PROXY=http://proxy:3128 HTTPS_PROXY=http://proxy:3128 \
  ./scripts/build-binaries.sh --entry app.py --name app
```

## Versioning philosophy
- Default versioning uses a build-date stamp: `STAMP` defaults to UTC `YYYYMMDD-HHMM` and is used for image tags and .deb versions. For operations, a build timestamp is clearer than semantic versions (e.g., `1.0.1b`).
- If you want Git-derived versions, `save_git_info.sh` writes `git_info.py` with `__version__`, `__branch__`, `__commit__`, plus metadata for provenance: `__build_source__` (local | github) and `__version_source__` (timestamp | tag | branch | api). Environment overrides are `BUILD_SOURCE` and `VERSION_SOURCE`.

## Limitations and compatibility
- Base image is Debian Jessie to hit an old glibc target (2.19). If you only care about newer distros, swap the base image and bump Python/OpenSSL accordingly — or see the `modern-stack` branch, which builds OpenSSL 3.x + Python 3.12 on the same Jessie base.
- Network is required the first time to download OpenSSL/Python sources (openssl.org now redirects to GitHub releases; wget follows the redirect).
- PyInstaller is pinned to 5.13.2; adjust if you need features from newer releases, but test compatibility with your target glibc.
- Native wheels with bundled `.libs` are supported via `LD_LIBRARY_PATH` auto-detection, but custom native dependencies may require extending the Dockerfile.

## Why rebuild OpenSSL and Python here?
- Jessie's packaged OpenSSL is EOL and its SSL stack is effectively broken for modern HTTPS endpoints. Rebuilding OpenSSL 1.0.2u (still compatible with old glibc) fixes TLS so dependency downloads and runtime HTTPS calls work.
- Python is compiled from source against that OpenSSL to ensure the interpreter's ssl module is functional inside the container and in the produced binaries.
- Python 3.8.x is used as a middle ground: Python 3.7 is the oldest still reasonably usable, but 3.8 buys a few more stdlib and packaging fixes while staying compatible with older glibc targets. If you need a different version, change `PY_VER` in the Dockerfile.

## License
See `LICENSE`.
