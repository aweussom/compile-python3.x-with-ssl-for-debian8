#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${script_dir}"

# Allow overriding the builder image to match scripts/build-binaries.sh defaults.
image_name="${IMAGE_NAME:-pyinstaller-jessie-pbs}"

echo "[+] Building hello binary..."
./scripts/build-binaries.sh --entry hello.py --name hello

echo "[+] Verifying binary output..."
output="$(./dist/hello)"
echo "${output}"
if ! grep -q "hello, world" <<<"${output}"; then
  echo "[!] Unexpected output from hello binary" >&2
  exit 1
fi

echo "[+] Checking SSL inside builder image..."
docker run --rm "${image_name}:latest" python3 - <<'PY'
import ssl
import sys
print(sys.version.replace("\n", " "))
print(ssl.OPENSSL_VERSION)
PY

echo "[✓] Smoke test passed"
