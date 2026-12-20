#!/usr/bin/env bash
set -Eeuo pipefail

# Manual, read-only qualification helper. Run: sudo bash ops/qualify-r6.sh
# Does not start the app/API, access PostgreSQL, alter R5, or change Caddy.
readonly EXPECTED_COMMIT='8b7edd13b95eec86724cdc25064b8d5eec95138b'
readonly CANDIDATE='/opt/astrocapture/qualification-r6'
readonly SERVICE_USER='astrocapture'
readonly SERVICE_PY='/opt/astrocapture/venv/bin/python'
readonly ENV_FILES=(/etc/astrocapture/astrocapture.env /etc/astrocapture-nasa.env)

[[ $EUID -eq 0 ]] || { echo 'FAIL: run with sudo.' >&2; exit 1; }
[[ -d "$CANDIDATE/.git" ]] || { echo "FAIL: candidate checkout missing: $CANDIDATE" >&2; exit 1; }
[[ "$(git -C "$CANDIDATE" rev-parse HEAD)" == "$EXPECTED_COMMIT" ]] || { echo 'FAIL: candidate commit mismatch.' >&2; exit 1; }
[[ -x "$SERVICE_PY" ]] || { echo 'FAIL: service Python is not executable.' >&2; exit 1; }

# Read systemd env files without printing values. Service user executes checks.
for f in "${ENV_FILES[@]}"; do [[ -r "$f" ]] || { echo "FAIL: cannot read required environment file: $f" >&2; exit 1; }; done
# shellcheck disable=SC1091
set -a; source "${ENV_FILES[0]}"; source "${ENV_FILES[1]}"; set +a
[[ -n "${NASA_API_KEY:-}" ]] || { echo 'FAIL: NASA_API_KEY is unset.' >&2; exit 1; }
[[ -n "${IPGEOLOCATION_API_KEY:-}" ]] || { echo 'FAIL: IPGEOLOCATION_API_KEY is unset.' >&2; exit 1; }

EPH="${SKYFIELD_EPHEMERIS_PATH:-/opt/astrocapture/shared/de421.bsp}"
[[ -r "$EPH" ]] || { echo 'FAIL: DE421 is not readable at configured/default path.' >&2; exit 1; }
export NASA_API_KEY IPGEOLOCATION_API_KEY SKYFIELD_EPHEMERIS_PATH="$EPH"
export QUALIFY_CANDIDATE="$CANDIDATE"

# Python check runs as service identity, imports the candidate's real calculator
# without importing API bootstrap or touching PostgreSQL.
runuser -u "$SERVICE_USER" -- "$SERVICE_PY" - <<'PY'
import importlib.util, json, os, sys
p=os.path.join(os.environ['QUALIFY_CANDIDATE'],'api/scripts/moon_ephemeris.py')
spec=importlib.util.spec_from_file_location('r6_moon_ephemeris',p)
mod=importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
r=mod.calculate_ephemeris(5.5,-5.4,2026,12,20,22,43.7889,4.7533)
assert isinstance(r.get('moon_illumination'),(int,float))
assert isinstance(r.get('angular_separation_deg'),(int,float))
print('PASS: Skyfield',__import__('skyfield').__version__,'+ DE421 loaded; real calculation returned numeric fields.')
PY

# Run real upstream checks as service user. Keys are environment only and never printed.
runuser -u "$SERVICE_USER" -- /usr/bin/env NASA_API_KEY="$NASA_API_KEY" IPGEOLOCATION_API_KEY="$IPGEOLOCATION_API_KEY" /usr/bin/python3 - <<'PY'
import datetime,json,os,urllib.parse,urllib.request

def get(url):
    with urllib.request.urlopen(url,timeout=20) as r: return json.load(r)
date=datetime.datetime.now(datetime.timezone.utc).date().isoformat()
q=urllib.parse.urlencode({'api_key':os.environ['NASA_API_KEY'],'date':date})
x=get('https://api.nasa.gov/planetary/apod?'+q)
assert x.get('date') and x.get('title') and x.get('media_type') in ('image','video') and x.get('url')
print('PASS: NASA APOD real response:',x['date'],x['media_type'],json.dumps(x['title']))
q=urllib.parse.urlencode({'apiKey':os.environ['IPGEOLOCATION_API_KEY'],'lat':'43.7889','long':'4.7533','date':date})
y=get('https://api.ipgeolocation.io/v2/astronomy?'+q)
assert isinstance(y.get('astronomy'),dict)
print('PASS: IPGeolocation real response contains astronomy data for',date)
PY
