#!/usr/bin/env bash
set -euo pipefail

# Build self-contained Python binaries for Debian 8 (Jessie) using a Docker builder.
# Default builder: docker/Dockerfile.pbs (python-build-standalone 3.13 + PyInstaller 6).
# Legacy builder:  docker/Dockerfile.debian8 (OpenSSL 1.0.2u + Python 3.8 from source),
#                  only for sites that refuse third-party-built interpreters.
# Binaries built on Jessie (glibc 2.19) run on anything newer, incl. Ubuntu 18.04+.
# - Builds and tags the builder image (moving + stamped tags)
# - Supports wheel caching (.wheels/) for speed
# - Sets TZ=UTC and SOURCE_DATE_EPOCH for reproducibility
# - Performs an ldd audit on produced binaries

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")"/.. && pwd)"
out_root="${repo_root}/dist"
wheel_root="${repo_root}/.wheels"
image_name="${IMAGE_NAME:-pyinstaller-jessie-pbs}"
dockerfile="${DOCKERFILE:-docker/Dockerfile.pbs}"
stamp="${STAMP:-$(date -u +%Y%m%d-%H%M)}" # UTC

# Convert STAMP to epoch for SOURCE_DATE_EPOCH; fallback to now if parsing fails
sde_now=$(date -u +%s)
if sde_calc=$(date -u -d "${stamp}" +%s 2>/dev/null); then
  sde="${sde_calc}"
else
  sde="${sde_now}"
fi

spec_file=""
app_entry=""
app_name="app"

usage() {
  cat <<EOF
Usage: $0 [options]

Builds binaries for Debian 8 (glibc 2.19). Output lands in dist/.

Options:
  --spec PATH                PyInstaller spec file to use
  --entry PATH               Entry script when no spec provided
  --name NAME                Application name (default: ${app_name})
  --image NAME               Docker image name (default: ${image_name})
  --dockerfile PATH          Builder Dockerfile, relative to repo root (default: ${dockerfile})
                             Legacy: --dockerfile docker/Dockerfile.debian8 --image pyinstaller-jessie
  --stamp YYYYMMDD-HHMM      UTC stamp for image tags (default: ${stamp})
  -h | --help                Show this help

Env:
  IMAGE_NAME, DOCKERFILE, STAMP, HTTP_PROXY, HTTPS_PROXY, NO_PROXY

Examples:
  ./scripts/build-binaries.sh --entry hello.py --name hello
  ./scripts/build-binaries.sh --spec pyinstaller/example.spec
  STAMP=20260110-1200 ./scripts/build-binaries.sh --entry app.py --name app
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --spec) spec_file="${2:-}"; shift ;;
    --entry) app_entry="${2:-}"; shift ;;
    --name) app_name="${2:-$app_name}"; shift ;;
    --image) image_name="${2:-$image_name}"; shift ;;
    --dockerfile) dockerfile="${2:-$dockerfile}"; shift ;;
    --stamp) stamp="${2:-$stamp}"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "[!] Unknown option: $1" >&2; usage; exit 1 ;;
  esac; shift
done

if [[ ! -f "${repo_root}/${dockerfile}" ]]; then
  echo "[!] Dockerfile not found: ${repo_root}/${dockerfile} (expected a path relative to the repo root)" >&2
  exit 1
fi

# Without this check a mistyped --spec silently fell through to entry mode.
if [[ -n "${spec_file}" && ! -f "${repo_root}/${spec_file}" ]]; then
  echo "[!] Spec file not found: ${repo_root}/${spec_file} (expected a path relative to the repo root)" >&2
  exit 1
fi

mkdir -p "${out_root}" "${wheel_root}"

# Proxy build args (only pass if set)
proxy_args=( )
[[ -n "${HTTP_PROXY:-}" ]] && proxy_args+=( --build-arg "HTTP_PROXY=${HTTP_PROXY}" )
[[ -n "${HTTPS_PROXY:-}" ]] && proxy_args+=( --build-arg "HTTPS_PROXY=${HTTPS_PROXY}" )
[[ -n "${NO_PROXY:-}" ]] && proxy_args+=( --build-arg "NO_PROXY=${NO_PROXY}" )

echo "[+] Building Docker builder image ${image_name} from ${dockerfile}..."
docker build "${proxy_args[@]}" \
  -f "${repo_root}/${dockerfile}" \
  -t "${image_name}:latest" \
  -t "${image_name}:${stamp}" \
  "${repo_root}"
echo "[i] Tagged: ${image_name}:latest and ${image_name}:${stamp}"

# Runtime envs (only pass proxies if present)
run_envs=( -e HOME=/tmp -e TZ=UTC -e SOURCE_DATE_EPOCH="${sde}" -e PYTHONHASHSEED=0 )
[[ -n "${HTTP_PROXY:-}" ]] && run_envs+=( -e "HTTP_PROXY=${HTTP_PROXY}" )
[[ -n "${HTTPS_PROXY:-}" ]] && run_envs+=( -e "HTTPS_PROXY=${HTTPS_PROXY}" )
[[ -n "${NO_PROXY:-}" ]] && run_envs+=( -e "NO_PROXY=${NO_PROXY}" )
[[ -n "${spec_file}" ]] && run_envs+=( -e "SPEC_PATH=${spec_file}" )
[[ -n "${app_entry}" ]] && run_envs+=( -e "APP_ENTRY=${app_entry}" )
[[ -n "${app_name}" ]] && run_envs+=( -e "APP_NAME=${app_name}" )

echo "[+] Building binary..."
docker run --rm \
  -u "$(id -u):$(id -g)" \
  "${run_envs[@]}" \
  -v "${repo_root}:/work:ro" \
  -v "${out_root}:/out" \
  -v "${wheel_root}:/wheels" \
  "${image_name}:latest" \
  bash -lc '
    set -euo pipefail; umask 022;
    cp -r /work /tmp/src;
    cd /tmp/src;
    ./save_git_info.sh >/dev/null 2>&1 || true;
    if [ -f requirements.txt ]; then
      echo "[i] Prewarming wheels (if needed)...";
      python3 -m pip wheel -r requirements.txt -w /wheels || true;
      echo "[i] Installing requirements (preferring wheel cache)...";
      python3 -m pip install --no-index --find-links=/wheels -r requirements.txt \
        || python3 -m pip install -r requirements.txt;
    fi;
    EXTRA_LD=$(python3 - <<"PY"
import site, os
paths=[]
for base in site.getsitepackages():
  for d in ("opencv_python.libs","Pillow.libs","numpy.libs"):
    p=os.path.join(base,d)
    if os.path.isdir(p):
      paths.append(p)
print(":".join(paths))
PY
);
    if [ -n "$EXTRA_LD" ]; then export LD_LIBRARY_PATH="$EXTRA_LD:${LD_LIBRARY_PATH:-}"; fi;
    mkdir -p /tmp/dist /tmp/build;
    if [ -n "${SPEC_PATH:-}" ] && [ -f "${SPEC_PATH}" ]; then
      echo "[i] Using spec: ${SPEC_PATH}";
      python3 -m PyInstaller --clean "${SPEC_PATH}" --distpath /tmp/dist --workpath /tmp/build;
    elif [ -n "${APP_ENTRY:-}" ] && [ -f "${APP_ENTRY}" ]; then
      outname="${APP_NAME:-app}";
      echo "[i] Building onefile from entry: ${APP_ENTRY} (name=${outname})";
      python3 -m PyInstaller --clean --onefile --name "$outname" "$APP_ENTRY" --distpath /tmp/dist --workpath /tmp/build;
    else
      echo "[!] No spec provided and no entry script found. Aborting." >&2; exit 2;
    fi;
    echo "[i] Copying artifacts and auditing...";
    shopt -s nullglob;
    copied=0;
    for f in /tmp/dist/*; do
      if [ -f "$f" ]; then
        bn=$(basename "$f");
        cp -f "$f" "/out/$bn";
        chmod +x "/out/$bn" || true;
        file "/out/$bn" || true;
        if file -b "/out/$bn" | grep -q "ELF"; then
          echo "[i] ldd audit for /out/$bn:";
          if ldd "/out/$bn" | tee /tmp/ldd.txt | grep -q "not found"; then
            echo "[!] ldd audit failed: unresolved libraries in $bn" >&2; exit 17;
          fi;
        fi;
        copied=$((copied+1));
      fi;
    done;
    if [ "$copied" -eq 0 ]; then echo "[!] No artifacts found in /tmp/dist" >&2; exit 3; fi;
  '

echo "[+] Done. Artifacts:"
ls -lh "${out_root}"

echo ""
echo "[i] Builder image tags:"
echo "    ${image_name}:latest"
echo "    ${image_name}:${stamp}"
