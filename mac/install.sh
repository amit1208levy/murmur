#!/bin/bash
# Installs Murmur Bridge on this Mac, so the Murmur iPhone app can talk to Claude Code here.
#
#   curl -fsSL https://raw.githubusercontent.com/amit1208levy/murmur/main/mac/install.sh | bash
#
# Run it again at any time to update; the connection to the phone stays the same.
# To remove:  bash install.sh --uninstall
set -euo pipefail
umask 077

REPO_RAW="https://raw.githubusercontent.com/amit1208levy/murmur/main/mac"
HOME_DIR="$HOME/Library/Application Support/MurmurBridge"
LABEL="io.github.amit1208levy.murmur-bridge"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/MurmurBridge.log"
PORT=8790
PY=/usr/bin/python3

say()  { printf '\n\033[1;33m%s\033[0m\n' "$*"; }
fail() { printf '\n\033[1;31m%s\033[0m\n' "$*" >&2; exit 1; }

find_tailscale() {
  if command -v tailscale >/dev/null 2>&1; then command -v tailscale
  elif [ -x /Applications/Tailscale.app/Contents/MacOS/Tailscale ]; then echo /Applications/Tailscale.app/Contents/MacOS/Tailscale
  fi
}

if [ "${1:-}" = "--uninstall" ]; then
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  rm -f "$PLIST"
  TS=$(find_tailscale || true)
  if [ -n "$TS" ]; then "$TS" serve --https=443 off 2>/dev/null || true; fi
  rm -rf "$HOME_DIR"
  say "Murmur Bridge הוסר."
  exit 0
fi

[ "$(uname)" = "Darwin" ] || fail "זה מיועד ל-Mac."

# 1. Claude Code, signed in with your Claude plan.
CLAUDE=$(command -v claude || true)
for c in "$HOME/.local/bin/claude" /opt/homebrew/bin/claude /usr/local/bin/claude; do
  if [ -z "$CLAUDE" ] && [ -x "$c" ]; then CLAUDE="$c"; fi
done
[ -n "$CLAUDE" ] || fail "Claude Code לא מותקן. התקן אותו כך, התחבר (הקלד claude ואז /login), והרץ את הפקודה הזאת שוב:
  curl -fsSL https://claude.ai/install.sh | bash"

# 2. Python (comes with Apple's command line tools).
"$PY" -c 'import sys; assert sys.version_info >= (3, 9)' 2>/dev/null \
  || fail "חסרים כלי הפיתוח של Apple. הרץ:  xcode-select --install  ואז את הפקודה הזאת שוב."

# 3. Tailscale: the private network between your phone and this Mac.
TS=$(find_tailscale || true)
[ -n "$TS" ] || fail "Tailscale לא מותקן. התקן מ-https://tailscale.com/download/mac , התחבר, והרץ את הפקודה הזאת שוב."
DNS=$("$TS" status --json 2>/dev/null | "$PY" -c 'import json,sys; print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))' 2>/dev/null || true)
[ -n "$DNS" ] || fail "Tailscale לא מחובר. פתח את Tailscale, התחבר, והרץ את הפקודה הזאת שוב."

say "מתקין את Murmur Bridge…"
mkdir -p "$HOME_DIR" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
chmod 700 "$HOME_DIR"

if [ -f "$(dirname "$0")/bridge.py" ] && [ "$(basename "$0")" = "install.sh" ]; then
  cp "$(dirname "$0")/bridge.py" "$HOME_DIR/bridge.py"
else
  curl -fsSL "$REPO_RAW/bridge.py" -o "$HOME_DIR/bridge.py"
fi
"$PY" -m py_compile "$HOME_DIR/bridge.py" || fail "ההורדה נכשלה. נסה שוב."

# The secret the phone must send. Created once; kept on reinstall.
if [ ! -s "$HOME_DIR/token" ]; then
  "$PY" -c 'import secrets; print(secrets.token_urlsafe(32))' > "$HOME_DIR/token"
fi
chmod 600 "$HOME_DIR/token"

"$PY" - "$HOME_DIR/config.json" "$CLAUDE" "$PORT" "$HOME" <<'EOF'
import json, os, sys
path, claude, port, home = sys.argv[1:]
config = {}
if os.path.exists(path):
    try:
        config = json.load(open(path))
    except ValueError:
        pass
config.update({"claude": claude, "port": int(port), "cwd": config.get("cwd", home)})
fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
with os.fdopen(fd, "w") as f:
    json.dump(config, f, indent=2)
EOF

# Starts with the Mac and restarts if it ever stops.
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>$PY</string><string>-I</string><string>$HOME_DIR/bridge.py</string></array>
  <key>EnvironmentVariables</key>
  <dict><key>PATH</key><string>$(dirname "$CLAUDE"):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string></dict>
  <key>WorkingDirectory</key><string>$HOME</string>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict>
</plist>
EOF
chmod 600 "$PLIST"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"

TOKEN=$(cat "$HOME_DIR/token")
for _ in 1 2 3 4 5 6 7 8 9 10; do
  curl -fs -H "Authorization: Bearer $TOKEN" "http://127.0.0.1:$PORT/health" >/dev/null 2>&1 && break
  sleep 1
done
curl -fs -H "Authorization: Bearer $TOKEN" "http://127.0.0.1:$PORT/health" >/dev/null \
  || fail "Murmur Bridge לא עלה. פרטים: $LOG"

# HTTPS for your Tailscale devices only (not the internet).
say "מחבר ל-Tailscale…"
if ! "$TS" serve --bg "$PORT" </dev/null; then
  fail "Tailscale ביקש לאשר HTTPS. פתח את הקישור שהופיע למעלה, אשר, והרץ את הפקודה הזאת שוב."
fi

say "בודק ש-Claude Code עונה (עד דקה)…"
REPLY=$(curl -fs -m 90 -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"text":"Reply with the single word: ready","new":true,"wait":80}' "http://127.0.0.1:$PORT/ask" || true)
if ! printf '%s' "$REPLY" | grep -q '"status": "done"'; then
  fail "Claude Code לא ענה. ודא שהוא מחובר לחשבון: הקלד claude , ואז /login , ואז הרץ את הפקודה הזאת שוב."
fi
curl -fs -X POST -H "Authorization: Bearer $TOKEN" "http://127.0.0.1:$PORT/new" >/dev/null || true

LINK="murmur://connect?url=https%3A%2F%2F$DNS&token=$TOKEN"
printf '%s' "$LINK" | pbcopy

say "✅ מוכן!"
cat <<EOF

החיבור הועתק. עכשיו באייפון:
  Murmur ← ⚙︎ הגדרות ← "הדבק חיבור מה-Mac"

(ההעתקה עוברת לאייפון לבד, כשהם על אותו Apple ID. אם זה לא עובד, הרץ את
הפקודה הזאת שוב, והדבק תוך דקה.)

הכתובת: https://$DNS
מה Claude עשה במחשב: $HOME_DIR/actions.log
EOF
