# Shared helpers (sourced by the other scripts).

# Prints "<site id>|<profile id>|<app name>" for the web app that points at calendar.google.com (nothing if there is none).
calendar_site() {
  /usr/bin/python3 - "$HOME/Library/Application Support/firefoxpwa/config.json" <<'PY'
import json, sys
try:
    config = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(0)
for site_id, site in config.get("sites", {}).items():
    cfg, manifest = site.get("config", {}), site.get("manifest", {})
    if "calendar.google.com" in (cfg.get("document_url") or "") + " " + (manifest.get("start_url") or ""):
        print(f'{site_id}|{site["profile"]}|{cfg.get("name") or manifest.get("name") or "Calendar"}')
        break
PY
}
