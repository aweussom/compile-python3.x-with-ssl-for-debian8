# OpenSSL Upgrade Guide

How to upgrade the OpenSSL (and Python) versions baked into the modern build template.

## Strategy Overview

**Current**: OpenSSL 3.3.2 (EOL April 2027)
**Target**: OpenSSL 3.5.x LTS (supported into 2029+)

### Why 3.5 rather than 3.4?
1. **Better timeline**: 3.5 is supported years past 3.4
2. **Fewer upgrades**: one jump (3.3→3.5) instead of two (3.3→3.4→3.5)
3. **Reduced testing burden**: fewer deployment cycles on real hardware
4. **No urgency**: 3.3 is supported until April 2027 — upgrade on your schedule, using a stabilized 3.5.x point release rather than a fresh .0

## Pre-Upgrade Checklist

- [ ] Target 3.5.x point release is out and has no open critical bugs (check openssl.org/news)
- [ ] You have a test environment matching production targets
- [ ] All current applications build and run on 3.3
- [ ] Rollback plan documented (keep the old image tag and old binaries)

## Upgrade Steps

### Step 1: Get version info
```bash
# Find the latest 3.5.x version and its SHA256 at https://www.openssl.org/source/
curl -sL https://www.openssl.org/source/openssl-3.5.1.tar.gz.sha256
```

### Step 2: Update the Dockerfile
Edit `docker/Dockerfile.debian8-modern` — two lines:
```dockerfile
# Before:
ARG OPENSSL_VERSION=3.3.2
ARG OPENSSL_SHA256=2e8a40b01979afe8be0bbfb3de5dc1c6709fedb46d6c89c10da114ab5fc3d281

# After:
ARG OPENSSL_VERSION=3.5.1
ARG OPENSSL_SHA256=<actual SHA256 from openssl.org>
```
**That's it** — the Dockerfile uses `${OPENSSL_VERSION}` throughout.

### Step 3: Rebuild the image (no cache)
```bash
docker build --no-cache \
  -f docker/Dockerfile.debian8-modern \
  -t pyinstaller-modern:openssl-3.5 \
  -t pyinstaller-modern:latest \
  .
```
Build time: ~25-35 minutes.

### Step 4: Verify OpenSSL version
```bash
docker run --rm pyinstaller-modern:latest bash -c "
  /usr/local/ssl3/bin/openssl version &&
  python3 -c 'import ssl; print(ssl.OPENSSL_VERSION)'
"
```
Both lines must show the new version. If Python still shows the old one, it's Docker layer cache — rebuild with `--no-cache`.

### Step 5: Build and run a test binary
```bash
./scripts/build-binaries.sh --entry hello.py --name hello-test
./dist/hello-test-*
```
Output should show Python 3.12.x, the new OpenSSL version, and urllib3 2.x support.

### Step 6: Test on a staging target
```bash
scp dist/hello-test-* staging-host:/tmp/
ssh staging-host '/tmp/hello-test-<stamp>'
```
Verify the new OpenSSL version is shown and urllib3/HTTPS work.

### Step 7: Rebuild and roll out production applications
Rebuild each app with the new builder, deploy gradually (e.g. 10% → 30% → 100% of systems over a few weeks), and monitor logs for SSL/TLS errors at each stage.

### Step 8: Update documentation
Note the new version and EOL dates in README.md and RUNBOOK.md.

## Rollback Procedure

Keep the old image tagged before upgrading:
```bash
docker tag pyinstaller-modern:latest pyinstaller-modern:3.3-backup
```
To rollback, rebuild with the old ARGs:
```bash
docker build --no-cache \
  --build-arg OPENSSL_VERSION=3.3.2 \
  --build-arg OPENSSL_SHA256=2e8a40b01979afe8be0bbfb3de5dc1c6709fedb46d6c89c10da114ab5fc3d281 \
  -f docker/Dockerfile.debian8-modern \
  -t pyinstaller-modern:latest \
  .
```
And redeploy previously built binaries if you kept them (you should — they're date-stamped).

## Build Arguments Reference

Override versions at build time without editing the Dockerfile (useful for testing):
```bash
docker build \
  --build-arg OPENSSL_VERSION=3.4.0 \
  --build-arg OPENSSL_SHA256=<checksum> \
  -f docker/Dockerfile.debian8-modern \
  -t pyinstaller-modern:test \
  .

docker build \
  --build-arg PYTHON_VERSION=3.12.8 \
  --build-arg PYTHON_SHA256=<checksum> \
  -f docker/Dockerfile.debian8-modern \
  -t pyinstaller-modern:test \
  .
```

## Python Version Upgrade (optional, before Oct 2028)

Same pattern: update `PYTHON_VERSION` and `PYTHON_SHA256` ARGs, rebuild with `--no-cache`, test thoroughly (major Python upgrades have more breaking changes than OpenSSL ones). Python SHA256 checksums are listed in the "Files" section of each release on python.org.

## Monitoring OpenSSL Releases

- **Security advisories**: https://www.openssl.org/news/secadv.html — if a critical CVE affects your current version, upgrade to the patched point release immediately (same two-line change)
- **Releases**: https://github.com/openssl/openssl/releases
- **Release strategy / LTS schedule**: https://www.openssl.org/policies/releasestrat.html

## Testing Checklist

Before deploying an upgraded stack to production:

### Build tests
- [ ] Docker image builds without errors
- [ ] OpenSSL version verification passes (openssl binary + Python ssl module agree)
- [ ] hello.py test app builds and runs

### Binary tests
- [ ] Test app runs on the build host
- [ ] Test app runs on a real Debian 8 target
- [ ] ldd shows no missing dependencies
- [ ] New OpenSSL version displayed

### Application tests
- [ ] All production apps rebuild successfully
- [ ] HTTPS requests work (requests/urllib3)
- [ ] Database/API connections work (if using TLS)
- [ ] No SSL/TLS errors in logs after 24+ hours on staging
