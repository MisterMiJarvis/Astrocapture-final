#!/usr/bin/env bash
set -Eeuo pipefail

# AstroCapture R6 qualification only. Run manually on the VPS with sudo.
# Does not change Caddy, the active R5 symlink/service, or any database.
R6_SHA='f70f8d0c0b21b6344db5775e7f562a9f47b54b67'
REPO_URL='https://github.com/MisterMiJarvis/Astrocapture-final.git'
ROOT='/opt/astrocapture/qualification-r6'
PORT='31992'
SERVICE_USER='astrocapture'
ACTIVE='/opt/astrocapture/current'
NASA_ENV='/etc/astrocapture-nasa.env'
API_ENV='/etc/astrocapture/astrocapture.env'

[[ $EUID -eq 0 ]] || { echo 'FAIL: run with sudo.' >&2; exit 1; }
[[ -r "$API_ENV" && -r "$NASA_ENV" ]] || { echo 'FAIL: required service env files are unreadable.' >&2; exit 1; }
[[ -x /opt/astrocapture/venv/bin/python ]] || { echo 'FAIL: service Python missing.' >&2; exit 1; }

# Read values silently; never echo or pass them in process arguments.
set -a
source "$API_ENV"
source "$NASA_ENV"
set +a
[[ -n "${NASA_API_KEY:-}" ]] || { echo 'FAIL: NASA_API_KEY missing.' >&2; exit 1; }
[[ -n "${IPGEOLOCATION_API_KEY:-}" ]] || { echo 'FAIL: IPGEOLOCATION_API_KEY missing.' >&2; exit 1; }
[[ -n "${GEMINI_API_KEY:-${API_KEY:-}}" ]] || echo 'INFO: Gemini key not found in loaded service env; Gear Specs will report unavailable.'

PY='/opt/astrocapture/venv/bin/python'
"$PY" -c 'import skyfield; print("PASS: Skyfield", skyfield.__version__)'
EPH="${SKYFIELD_EPHEMERIS_PATH:-/opt/astrocapture/shared/de421.bsp}"
[[ -r "$EPH" ]] || { echo 'FAIL: DE421 file is not readable at configured/default path.' >&2; exit 1; }
export SKYFIELD_EPHEMERIS_PATH="$EPH"
# Verify file is loadable by each bundled calculator before preparing candidate.
printf '{"target_ra_hours":5.5,"target_dec_degs":-5.4,"year":2026,"month":12,"day":20,"hour":22}' | "$PY" "$ACTIVE/api/scripts/moon_ephemeris.py" >/dev/null
printf '{"target_ra_hours":5.5,"target_dec_degs":-5.4,"year":2026,"month":12,"day":20}' | "$PY" "$ACTIVE/api/scripts/visibility_timeline.py" >/dev/null
echo 'PASS: Skyfield + DE421 calculators execute.'

# Separate immutable worktree candidate; fail instead of overwriting an existing path.
[[ ! -e "$ROOT" ]] || { echo "FAIL: $ROOT already exists; inspect/remove manually first." >&2; exit 1; }
mkdir -p "$(dirname "$ROOT")"
git clone --no-checkout "$REPO_URL" "$ROOT"
git -C "$ROOT" fetch origin "$R6_SHA"
git -C "$ROOT" checkout --detach "$R6_SHA"
[[ "$(git -C "$ROOT" rev-parse HEAD)" == "$R6_SHA" ]] || { echo 'FAIL: candidate SHA mismatch.' >&2; exit 1; }

# Keep temp runtime isolated from prod uploads and explicitly disable database access.
TEMP_UPLOAD="$(mktemp -d /tmp/astrocapture-r6-uploads.XXXXXX)"
LOG="$(mktemp /tmp/astrocapture-r6-api.XXXXXX.log)"
PID=''
cleanup() {
  if [[ -n "$PID" ]] && kill -0 "$PID" 2>/dev/null; then kill "$PID" 2>/dev/null || true; wait "$PID" 2>/dev/null || true; fi
  rm -rf "$TEMP_UPLOAD"
}
trap cleanup EXIT INT TERM

# Build runtime artifacts using the candidate lockfiles, no production service changes.
runuser -u "$SERVICE_USER" -- npm ci --prefix "$ROOT/api" >/dev/null
runuser -u "$SERVICE_USER" -- npm run build --prefix "$ROOT/api" >/dev/null
# API connects to loopback DB by default; omit DB credentials so connection cannot authenticate.
# Existing app may attempt seed/read calls but this test never runs DB migrations/writes intentionally.
runuser -u "$SERVICE_USER" -- env -i PATH="/usr/bin:/bin" HOME="/nonexistent" \
  JWT_SECRET="${JWT_SECRET:?JWT_SECRET missing in service env}" PORT="$PORT" \
  APP_ROOT="$ROOT" PYTHON_BIN="$PY" SKYFIELD_EPHEMERIS_PATH="$EPH" \
  UPLOAD_DIR="$TEMP_UPLOAD" NASA_API_KEY="$NASA_API_KEY" \
  IPGEOLOCATION_API_KEY="$IPGEOLOCATION_API_KEY" GEMINI_API_KEY="${GEMINI_API_KEY:-${API_KEY:-}}" \
  /usr/bin/node "$ROOT/api/dist/index.js" >"$LOG" 2>&1 &
PID=$!
for _ in $(seq 1 50); do
  if curl --silent --fail "http://127.0.0.1:$PORT/api/health" >/dev/null; then break; fi
  kill -0 "$PID" 2>/dev/null || { echo 'FAIL: temporary API exited; inspect local temp log.' >&2; exit 1; }
  sleep 0.2
done
curl --silent --fail "http://127.0.0.1:$PORT/api/health" >/dev/null || { echo 'FAIL: temporary API did not become ready.' >&2; exit 1; }

# Real NASA APOD request: validate shape, print only safe fields.
curl --silent --show-error --fail "http://127.0.0.1:$PORT/api/nasa/apod?date=$(date -u +%F)" |
  node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{const x=JSON.parse(s);if(!x.title||!x.date||!x.media_type||!x.url)process.exit(1);console.log("PASS: NASA APOD",x.date,x.media_type,JSON.stringify(x.title))})'

# Real IPGeolocation response through backend; keys stay in server process/env.
curl --silent --show-error --fail "http://127.0.0.1:$PORT/api/astronomy?lat=43.7889&lon=4.7533&date=$(date -u +%F)" |
  node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{const x=JSON.parse(s);if(!x.astronomy)process.exit(1);console.log("PASS: IPGeolocation astronomy response contains astronomy data")})'

# Real Skyfield calculation against candidate API (no database dependency).
curl --silent --show-error --fail -X POST "http://127.0.0.1:$PORT/api/apls/moon-ephemeris" \
  -H 'Content-Type: application/json' --data '{"target_ra_hours":5.5,"target_dec_degs":-5.4,"year":2026,"month":12,"day":20,"hour":22,"lat":43.7889,"lon":4.7533}' |
  node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{const x=JSON.parse(s);if(typeof x.moon_illumination!=="number"||typeof x.angular_separation_deg!=="number")process.exit(1);console.log("PASS: candidate Skyfield endpoint returned numeric ephemeris data")})'

echo 'PASS: qualification complete; temporary process will now stop.'
