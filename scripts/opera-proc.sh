# Process helpers for the one Opera that owns $OPERA_PROFILE. Sourced by supervisor.sh.
# Needs: OPERA_PROFILE. No side effects on load.

# Every process of the browser that owns the profile: the main process and its children.
# A second Opera on another profile (it has its own --user-data-dir) never matches.
opera_pids(){ pgrep -f -- "--user-data-dir=$OPERA_PROFILE( |\$)"; }

# Age in seconds of the oldest process on the profile; empty when none runs.
opera_age(){
  local p
  for p in $(opera_pids); do ps -o etimes= -p "$p" 2>/dev/null; done | sort -rn | head -1 | tr -d ' '
}

# Stop every process on the profile and wait until they are gone. Returns 1 if any survive.
stop_opera(){
  local _
  for _ in $(seq 1 15); do
    [ -z "$(opera_pids)" ] && return 0
    pkill -KILL -f -- "--user-data-dir=$OPERA_PROFILE( |\$)" 2>/dev/null
    sleep 1
  done
  [ -z "$(opera_pids)" ]
}

# CPU seconds used so far by the browser's live processes.
opera_cpu_seconds(){
  local p
  for p in $(opera_pids); do ps -o cputimes= -p "$p" 2>/dev/null; done | awk '{s+=$1} END{print s+0}'
}

# opera_hot_ticks <stampfile> <percent-of-one-core>
# Compares CPU use with the last tick and prints how many ticks in a row were above the
# limit. A lower reading than last time (browser restarted, tab closed) resets the count.
opera_hot_ticks(){
  local file="$1" limit="$2" now cpu then0 cpu0 hot0 dt pct hot=0
  now=$(date +%s); cpu=$(opera_cpu_seconds)
  [ -f "$file" ] && read -r then0 cpu0 hot0 < "$file"
  if [ -n "${hot0:-}" ] && [ "$cpu" -ge "$cpu0" ]; then
    dt=$((now - then0)); [ "$dt" -gt 0 ] || dt=1
    pct=$(( (cpu - cpu0) * 100 / dt ))
    [ "$pct" -ge "$limit" ] && hot=$((hot0 + 1))
  fi
  echo "$now $cpu $hot" > "$file.tmp" && mv "$file.tmp" "$file"
  echo "$hot"
}
