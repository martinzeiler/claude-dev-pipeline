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

# prevezmi_relaci <projekt> <session_id>: totéž pro složku řízení na dálku (vize a povýšení; složka běhu jde za markerem).
#   PID procesu session, která složku vlastní, nese docs/.dalkove/proces.json. Splněno: relace.json dostane nové ID, staré
#   nechá v predchozi_session (agenti rozběhnutí před změnou, hooks/guard-tajemstvi.sh). Bez toho by po /login vize přišla
#   o dálkové řízení, o uložení před compactem i o guard tajemství. Předanou vizi (stav hotovo) nepřebírá.
# vlastni_relaci <projekt> <session_id> <agent_id> [source SessionStartu]: převzetí, a když složka téhle session patří, zápis
#   jejího procesu. Po /clear a /resume nová konverzace složku naopak nepřevezme a vazba procesu se zruší: v terminálu vize smí
#   začít jiná práce, a tu by hooky vracely jako vizi. Na vizi se naváže příkazem /dev-pipeline:vize, který session přihlásí.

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

# stejny_proces <soubor s claude_pid>: hook spustil proces ze souboru a ten běží déle, než je soubor starý
stejny_proces() {
  local marker=$1 mpid s mt
  mpid=$(marker_claude_pid "$marker")
  [ -n "$mpid" ] || return 1
  claude_proces
  [ "$CLAUDE_PID_HOOKU" = "$mpid" ] || return 1
  s=$(bezi_sekund "$mpid"); [ -n "$s" ] || return 1
  mt=$(stat -c %Y "$marker" 2>/dev/null || stat -f %m "$marker" 2>/dev/null) || return 1
  case "$mt" in ''|*[!0-9]*) return 1 ;; esac
  [ $(( $(date +%s) - s )) -le $(( mt + 5 )) ]
}

# novy_proces <marker>: hook spustil jiný proces, než který nese marker, a ten původní už neběží (bloky a agenti na pozadí skončili
# s ním). Kód 0 = nový proces, 1 = tentýž nebo nezjištěný (i marker bez PID), 2 = původní proces dál běží vedle. Volá se před přepsáním markeru, po
# claude_proces. PID se po restartu stroje může opakovat: za původní platí jen proces starší než poslední zápis markeru.
novy_proces() {
  local mpid s mt
  [ -n "$CLAUDE_PID_HOOKU" ] || return 1
  mpid=$(marker_claude_pid "$1"); [ -n "$mpid" ] || return 1
  [ "$mpid" != "$CLAUDE_PID_HOOKU" ] || return 1
  s=$(bezi_sekund "$mpid"); [ -n "$s" ] || return 0
  mt=$(stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null)
  case "$mt" in ''|*[!0-9]*) return 1 ;; esac
  [ $(( $(date +%s) - s )) -le $(( mt + 5 )) ] && return 2
  return 0
}

PREVZETI_RADEK=""
prevezmi_v_procesu() {
  local marker=$1 proj=$2 sid=$3 plugin_root=$4
  PREVZETI_RADEK=""
  [ -n "$sid" ] && stejny_proces "$marker" || return 1
  PREVZETI_RADEK=$(bash "$plugin_root/scripts/prevzeti-session.sh" "$proj" "$sid" 2>/dev/null)
  case $? in 0|3) return 0 ;; esac   # 3 = převzato, běhy staré session se nenašly (řádek to říká)
  return 1
}

prevezmi_relaci() {
  local r="$1/docs/.dalkove/relace.json" p="$1/docs/.dalkove/proces.json" druh stara stav docasny
  [ -n "$2" ] && [ -f "$r" ] && [ -f "$p" ] || return 1
  IFS=$'\037' read -r stara druh <<EOF
$(jq -r '[.session, .druh] | map(. // "" | tostring) | join("\u001f")' "$r" 2>/dev/null)
EOF
  [ -n "${stara:-}" ] && [ "$stara" != "$2" ] || return 1
  case "${druh:-}" in vize|povyseni) ;; *) return 1 ;; esac
  stav=$(jq -r '.stav // empty' "$1/docs/.dalkove/stav.json" 2>/dev/null)
  [ "$stav" != hotovo ] && [ "$(jq -r '.session // empty' "$p" 2>/dev/null)" = "$stara" ] && stejny_proces "$p" || return 1
  docasny="$r.$$"
  if jq --arg n "$2" --arg s "$stara" '.session = $n | .predchozi_session = $s' "$r" > "$docasny" 2>/dev/null && [ -s "$docasny" ] && mv -f "$docasny" "$r" 2>/dev/null; then
    zapis_proces "$1" "$2"
    return 0
  fi
  rm -f "$docasny" 2>/dev/null; return 1
}
zapis_proces() { # <projekt> <session_id>, PID z claude_proces
  [ -n "$CLAUDE_PID_HOOKU" ] && printf '{"session":"%s","claude_pid":%s}\n' "$2" "$CLAUDE_PID_HOOKU" > "$1/docs/.dalkove/proces.json" 2>/dev/null
  return 0
}
vlastni_relaci() {
  local r="$1/docs/.dalkove/relace.json"
  [ -n "$2" ] && [ -z "$3" ] && [ -f "$r" ] || return 0
  case "${4:-}" in
    clear|resume)
      [ "$(jq -r '.session // empty' "$r" 2>/dev/null)" = "$2" ] || { [ -f "$1/docs/.dalkove/proces.json" ] && stejny_proces "$1/docs/.dalkove/proces.json" && rm -f "$1/docs/.dalkove/proces.json"; return 0; } ;;
    *) prevezmi_relaci "$1" "$2" && return 0 ;;
  esac
  [ "$(jq -r '.session // empty' "$r" 2>/dev/null)" = "$2" ] || return 0
  claude_proces; zapis_proces "$1" "$2"
}
