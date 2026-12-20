#!/usr/bin/env bash
set -Eeuo pipefail

# Safe, targeted VPS qualification. Run from the existing SSH session with sudo.
# No API bootstrap, PostgreSQL, Caddy, R5 service, or database access.
readonly SOURCE='/tmp/astrocapture-r6'
readonly APP_SHA='8b7edd13b95eec86724cdc25064b8d5eec95138b'
readonly OPERATOR_SHA='02f538ce881a51b0355c79da1c7f369e33c1cc68'
readonly DEST='/opt/astrocapture/qualification-r6'
readonly SERVICE='astrocapture'
readonly PY='/opt/astrocapture/venv/bin/python'
readonly E1='/etc/astrocapture/astrocapture.env'
readonly E2='/etc/astrocapture-nasa.env'

[[ $EUID -eq 0 ]] || { echo 'FAIL: use sudo.' >&2; exit 1; }
[[ "$(git -C "$SOURCE" rev-parse HEAD)" == "$OPERATOR_SHA" ]] || { echo 'FAIL: local operator source is not the expected revision.' >&2; exit 1; }
git -C "$SOURCE" cat-file -e "$APP_SHA^{commit}" 2>/dev/null || { echo 'FAIL: application revision missing from local repository.' >&2; exit 1; }
[[ -x "$PY" ]] || { echo 'FAIL: service Python is unavailable.' >&2; exit 1; }
[[ -r "$E1" && -r "$E2" ]] || { echo 'FAIL: required environment file is unreadable.' >&2; exit 1; }

# Create a protected root-owned local candidate from the existing local checkout.
# Idempotent only when an existing candidate has exactly the same application SHA.
if [[ -e "$DEST" ]]; then
  [[ -f "$DEST/.r6-application-revision" && "$(cat "$DEST/.r6-application-revision")" == "$APP_SHA" ]] || { echo 'FAIL: destination exists and is not the expected application revision; inspect manually.' >&2; exit 1; }
else
  install -d -o root -g root -m 0750 "$DEST"
  git -C "$SOURCE" archive "$APP_SHA" | tar -x -C "$DEST"
  printf '%s\n' "$APP_SHA" > "$DEST/.r6-application-revision"
  chown -R root:root "$DEST"
  chmod -R go-w "$DEST"
fi
[[ "$(git -C "$SOURCE" rev-parse "$OPERATOR_SHA^{commit}")" == "$OPERATOR_SHA" ]] || { echo 'FAIL: operator revision mismatch.' >&2; exit 1; }
echo "PASS: application revision $APP_SHA; operator revision $OPERATOR_SHA; local protected candidate prepared."

# Parse only KEY=value records; never evaluate shell syntax. Values are held in
# root-only temporary files then streamed over stdin, never argv or stdout.
SEC="$(mktemp -d /run/astrocapture-qualify.XXXXXX)"
chmod 0700 "$SEC"
cleanup(){ rm -rf "$SEC"; }
trap cleanup EXIT INT TERM
awk -F= '/^(NASA_API_KEY|IPGEOLOCATION_API_KEY|SKYFIELD_EPHEMERIS_PATH)=/ {k=$1; sub(/^[^=]*=/,""); v=$0; gsub(/^\047|\047$/, "", v); gsub(/^"|"$/, "", v); print k "=" v}' "$E1" "$E2" > "$SEC/vars"
chmod 0600 "$SEC/vars"
for k in NASA_API_KEY IPGEOLOCATION_API_KEY; do grep -q "^${k}=." "$SEC/vars" || { echo "FAIL: $k missing/empty in service env files." >&2; exit 1; }; done
EPH="$(awk -F= '$1=="SKYFIELD_EPHEMERIS_PATH" {sub(/^[^=]*=/,"");gsub(/^\047|\047$/,"");gsub(/^"|"$/,"");v=$0} END{print v}' "$SEC/vars")"
[[ -n "$EPH" ]] || EPH='/opt/astrocapture/shared/de421.bsp'
[[ -r "$EPH" ]] || { echo 'FAIL: DE421 file is not readable at configured/default path.' >&2; exit 1; }

# Skyfield and the candidate R6 calculation. No API module/bootstrap imported.
runuser -u "$SERVICE" -- env SKYFIELD_EPHEMERIS_PATH="$EPH" R6_CANDIDATE="$DEST" "$PY" - <<'PY'
import importlib.util, os
p=os.path.join(os.environ['R6_CANDIDATE'],'api/scripts/moon_ephemeris.py')
s=importlib.util.spec_from_file_location('r6_ephemeris',p); m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
r=m.calculate_ephemeris(5.5,-5.4,2026,12,20,22,43.7889,4.7533)
assert isinstance(r.get('moon_illumination'),(int,float)) and isinstance(r.get('angular_separation_deg'),(int,float))
import skyfield
print('PASS: Skyfield',skyfield.__version__,'and DE421 loaded; real ephemeris calculation succeeded.')
PY

# Read keys from root-only file in Python, then drop privileges and call APIs.
# Exceptions are reduced to safe status/type text; URL/query/key never printed.
runuser -u "$SERVICE" -- /usr/bin/python3 - "$SEC/vars" <<'PY'
import datetime,json,sys,urllib.parse,urllib.request
vals={}
for line in open(sys.argv[1]):
 k,_,v=line.rstrip('\n').partition('='); vals[k]=v
D=datetime.datetime.now(datetime.timezone.utc).date().isoformat()
def call(url,label,valid):
 try:
  with urllib.request.urlopen(url,timeout=20) as r:
   data=json.load(r)
  if not valid(data): raise ValueError('unexpected response shape')
  print('PASS:',label)
 except Exception as e:
  # Do not print exception text: urllib errors can contain credential-bearing URLs.
  print('FAIL:',label,'upstream error type:',type(e).__name__)
  raise SystemExit(1)
q=urllib.parse.urlencode({'api_key':vals['NASA_API_KEY'],'date':D})
call('https://api.nasa.gov/planetary/apod?'+q,'real NASA APOD',lambda x: bool(x.get('date') and x.get('title') and x.get('media_type') in ('image','video') and x.get('url')))
q=urllib.parse.urlencode({'apiKey':vals['IPGEOLOCATION_API_KEY'],'lat':'43.7889','long':'4.7533','date':D})
call('https://api.ipgeolocation.io/v2/astronomy?'+q,'real IPGeolocation astronomy',lambda x:isinstance(x.get('astronomy'),dict))
PY
