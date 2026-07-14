#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${script_dir}"

# Allow overriding the builder image to match scripts/build-binaries.sh defaults.
image_name="${IMAGE_NAME:-pyinstaller-modern}"
stamp="${STAMP:-$(date -u +%Y%m%d-%H%M)}"
date_stamp="${stamp%-*}"

echo "[+] Building hello binary..."
IMAGE_NAME="${image_name}" STAMP="${stamp}" ./scripts/build-binaries.sh --entry hello.py --name hello

binary="dist/hello-${date_stamp}"
echo "[+] Verifying binary output (${binary})..."
output="$("./${binary}")"
echo "${output}"
if ! grep -q "SUCCESS: Binary is working correctly!" <<<"${output}"; then
  echo "[!] Unexpected output from hello binary" >&2
  exit 1
fi
if ! grep -q "OpenSSL Version: OpenSSL 3\." <<<"${output}"; then
  echo "[!] Binary is not linked against OpenSSL 3.x" >&2
  exit 1
fi
if ! grep -q "urllib3 2.x: YES" <<<"${output}"; then
  echo "[!] urllib3 2.x not working in binary" >&2
  exit 1
fi

echo "[+] Checking SSL inside builder image..."
docker run --rm "${image_name}:latest" python3 - <<'PY'
import ssl
import sys
print(sys.version.replace("\n", " "))
print(ssl.OPENSSL_VERSION)
assert ssl.OPENSSL_VERSION.startswith("OpenSSL 3."), "expected OpenSSL 3.x"
PY

echo "[✓] Smoke test passed"
