# AstroCapture R6 — v5.0.0 (candidate, not deployed)

Base: PR #7 HEAD `8b7349f7c6f20fae54ec67693d49048824eb6eba`.
R5 rollback source: `6ae944c04a022b16d2b3da351a738748716240ac`.

## Candidate validation
- `npm test`: 8 tests pass.
- `npm run build`: pass (Vite reports existing large AstroSuite chunk warning).
- `npm --prefix api run build`: pass.
- `git diff --check`: pass.
- APOD malformed date returns 400; astronomy proxy invalid parameters 400 and missing server key 503 (local smoke checks).
- Full astronomy functionality is NOT qualified: current environment has no Skyfield Python package, no DE421 BSP file, and no configured service secrets. Provision the verified service venv and readable ephemeris file before deployment. `SKYFIELD_EPHEMERIS_PATH` is set in the unit file to `/opt/astrocapture/shared/de421.bsp`.

## Rollback
Do not mutate production as part of this candidate. On an approved deployment, keep R5 release directory and database untouched. Roll back by switching the deployment's `current` symlink to the retained R5 release directory and restarting only the AstroCapture API/Caddy according to the existing release procedure. Never restore/replace the database for this code-only rollback.
