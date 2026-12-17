#!/usr/bin/env bash
# dev-pipeline: sdílené funkce hooků (načítá se přes source, není to hook sám).
#
# claude_proces: proces Claude Code, který hook spustil. Rodič hooku je claude, nebo shell, který hook spustil; jde se
#   nahoru nejvýš 4 úrovně k prvnímu předkovi, který není shell. Nastaví CLAUDE_PID_HOOKU (PID) a CLAUDE_ARGS_HOOKU
#   (příkazová řádka); obojí prázdné, když se nic nezjistí. Hook běží mimo sandbox, takže `ps` argumenty vrátí.
#   DEV_PIPELINE_CLAUDE_PID=0 (testy) PID nehlásí: hooky pouštěné z jednoho testovacího procesu by jinak vypadaly jako
#   jeden proces claude a braly si běh navzájem.
# prevezmi_v_procesu <marker> <projekt> <session_id> <plugin_root>: převzetí běhu, když se session_id změnilo v běžícím
#   procesu (po /login nebo /clear dostane konverzace nové ID, proces Claude Code, jeho cron i rozběhnuté bloky běží dál).
#   Podmínka: marker nese claude_pid procesu, který hook spustil. PID se po restartu stroje může opakovat, proto musí být
#   proces starší než poslední zápis markeru. Splněno: zavolá scripts/prevzeti-session.sh (marker, řádek session:
#   v handoffu, propojení běhů Workflow staré session), jeho řádek „převzetí: …“ nechá v PREVZETI_RADEK a vrátí 0.
#   Jinak vrátí 1 a na nic nesáhne.

CLAUDE_PID_HOOKU=""; CLAUDE_ARGS_HOOKU=""
claude_proces() {
  local pid=$PPID a w _
  CLAUDE_PID_HOOKU=""; CLAUDE_ARGS_HOOKU=""
  for _ in 1 2 3 4; do
    case "$pid" in ''|*[!0-9]*|0|1) break ;; esac
    a=$(ps -o args= -p "$pid" 2>/dev/null | head -1)
    [ -n "$a" ] || break
    w=${a%% *}; w=${w##*/}; w=${w#-}
    case "$w" in
      sh|bash|zsh|dash|ksh|env) pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ') ;;
      *) CLAUDE_ARGS_HOOKU=$a; CLAUDE_PID_HOOKU=$pid; break ;;
    esac
  done
  [ "${DEV_PIPELINE_CLAUDE_PID:-}" = 0 ] && CLAUDE_PID_HOOKU=""
  return 0
}

# claude_pid z markeru bez jq (marker píše jq, jedno pole na řádek); prázdné, když pole chybí nebo je null
marker_claude_pid() { sed -n 's/.*"claude_pid"[[:space:]]*:[[:space:]]*"\{0,1\}\([0-9][0-9]*\).*/\1/p' "$1" 2>/dev/null | head -1; }

# Sekundy od startu procesu z `ps -o etime` ([[dd-]hh:]mm:ss); prázdné, když proces není
bezi_sekund() {
  local e d=0 a b c
  e=$(ps -o etime= -p "$1" 2>/dev/null | tr -d ' ')
  [ -n "$e" ] || return 0
  case "$e" in *-*) d=${e%%-*}; e=${e#*-} ;; esac
  IFS=: read -r a b c <<EOF
$e
EOF
  case "$a$b$c$d" in *[!0-9]*) return 0 ;; esac
  if [ -n "$c" ]; then printf '%s' "$(( 10#$d * 86400 + 10#$a * 3600 + 10#$b * 60 + 10#$c ))"
  else printf '%s' "$(( 10#$d * 86400 + 10#$a * 60 + 10#${b:-0} ))"; fi
}

PREVZETI_RADEK=""
prevezmi_v_procesu() {
  local marker=$1 proj=$2 sid=$3 plugin_root=$4 mpid s mt
  PREVZETI_RADEK=""
  mpid=$(marker_claude_pid "$marker")
  [ -n "$mpid" ] && [ -n "$sid" ] || return 1
  claude_proces
  [ "$CLAUDE_PID_HOOKU" = "$mpid" ] || return 1
  s=$(bezi_sekund "$mpid"); [ -n "$s" ] || return 1
  mt=$(stat -c %Y "$marker" 2>/dev/null || stat -f %m "$marker" 2>/dev/null) || return 1
  case "$mt" in ''|*[!0-9]*) return 1 ;; esac
  [ $(( $(date +%s) - s )) -le $(( mt + 5 )) ] || return 1
  PREVZETI_RADEK=$(bash "$plugin_root/scripts/prevzeti-session.sh" "$proj" "$sid" 2>/dev/null)
  case $? in 0|3) return 0 ;; esac   # 3 = převzato, běhy staré session se nenašly (řádek to říká)
  return 1
}
