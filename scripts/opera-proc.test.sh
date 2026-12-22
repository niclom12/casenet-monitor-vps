#!/usr/bin/env bash
# Runs the helpers and the real supervisor.sh against fake browsers. No network, no Opera.
set -uo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
T=$(mktemp -d); fail=0
trap 'pkill -KILL -f -- "--user-data-dir=$T/" 2>/dev/null; rm -rf "$T"' EXIT
ok(){ if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got '$2', want '$3'"; fail=1; fi; }

mkdir -p "$T/scripts" "$T/profile" "$T/profile-other"
# A browser that runs but never answers CDP, as on 22 Dec 2026.
cat > "$T/fake-opera" <<'E'
#!/usr/bin/env bash
while :; do sleep 0.2; done
E
chmod +x "$T/fake-opera"
cp "$SRC/supervisor.sh" "$T/scripts/"
[ -f "$SRC/opera-proc.sh" ] && cp "$SRC/opera-proc.sh" "$T/scripts/"
cat > "$T/scripts/casenet-tools.env" <<E
export REPO="$T" DISPLAY=:99 CDP_PORT=1 OPERA_BIN="$T/fake-opera" OPERA_PROFILE="$T/profile"
E
# The supervisor waits for the X socket and starts monitors; stub what is not under test.
sed -i -e 's@/tmp/.X11-unix/X99@/@g; s@\[ -S / \]@true@g; s@--import tsx src/monitor.ts@-e 0@; s@seq 1 20@seq 1 1@' "$T/scripts/supervisor.sh"
mains(){ pgrep -fc -- "fake-opera --user-data-dir=$T/profile " ; }

"$T/fake-opera" "--user-data-dir=$T/profile-other" --x & other=$!
OPERA_START_GRACE=0 bash "$T/scripts/supervisor.sh" 2>/dev/null
OPERA_START_GRACE=0 bash "$T/scripts/supervisor.sh" 2>/dev/null
ok "two ticks with CDP down leave one browser" "$(mains)" 1
first=$(pgrep -f -- "fake-opera --user-data-dir=$T/profile " | head -1)
bash "$T/scripts/supervisor.sh" 2>/dev/null
ok "a young browser is left to start" "$(pgrep -f -- "fake-opera --user-data-dir=$T/profile " | head -1)" "$first"
ok "a browser on another profile is untouched" "$(kill -0 $other 2>/dev/null && echo up)" up

if [ -f "$T/scripts/opera-proc.sh" ]; then
  OPERA_PROFILE="$T/profile"; source "$T/scripts/opera-proc.sh"
  opera_cpu_seconds(){ echo "$FAKE_CPU"; }
  s="$T/stamp"; now=$(date +%s)
  echo "$((now-180)) 100 4" > "$s"; FAKE_CPU=300 ; ok "a hot tick adds one" "$(opera_hot_ticks "$s" 60)" 5
  echo "$((now-180)) 100 4" > "$s"; FAKE_CPU=110 ; ok "a cool tick resets" "$(opera_hot_ticks "$s" 60)" 0
  echo "$((now-180)) 100 4" > "$s"; FAKE_CPU=5   ; ok "a restarted browser resets" "$(opera_hot_ticks "$s" 60)" 0
  rm -f "$s"; FAKE_CPU=900 ; ok "the first tick is never hot" "$(opera_hot_ticks "$s" 60)" 0
fi
exit $fail
