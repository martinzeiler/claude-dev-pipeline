# shellcheck shell=bash
# dev-pipeline: sdílené funkce hooků pro compact session vize (načítá pre-compact.sh, on-stop.sh, session-start-handoff.sh).
#
# Proč: ve vizi drží rozhodnutí konverzace, takže automatický compact uprostřed práce může ztratit, co ještě není
# v souborech. U klávesnice to řešil člověk (napsal „ulož si to“ a pak /compact); vizi vedenou z vlákna nikdo u klávesnice
# nemá a na plném okně by stála. Automat má proto dva kroky:
#   1. Stop hook tah jednou vrátí s pokynem uložit stav do souborů vize a zapsat značku docs/.dalkove/vize-ulozeno, když na
#      uložení čeká zablokovaný compact (příznak ceka z kroku 2), nebo když je kontext nad prahem. Compact slibuje jen v prvním
#      případě: bez prahu compactu (autoCompactWindow v .claude/settings.local.json projektu, u běhu claude --autocompact) ho
#      Claude Code na okně 1M spustí až kolem 950 tisíc tokenů (změřeno 21. 12. 2026 na 2.1.353).
#   2. PreCompact automatický compact ve vizi pustí jen s platnou značkou; bez ní ho zablokuje. Claude Code po zablokování
#      tah normálně dokončí a compact zkouší znovu před každým dalším voláním modelu (změřeno 21. 12. 2026 na 2.1.353,
#      osm zablokování po sobě v jednom procesu), takže proběhne hned po zápisu značky.
# SessionStart po compactu značku i příznak smaže a session řekne, odkud stav načíst.
#
# Vizi pozná docs/.dalkove/relace.json (druh vize, session = tahle): registruje ji každý prompt /dev-pipeline:vize, i u klávesnice.
# Značka: řádek „<session_id> <kontext v tokenech při výzvě>“. Platí, dokud kontext nenaroste o víc než desetinu okna (starší
# značka už nekryje, co se rozhodlo potom), a jen když se od výzvy změnil některý soubor pod docs/vize/: v živém pokusu
# model zapsal značku a neuložil nic.
#
# Prostředí: DEV_PIPELINE_VIZE_COMPACT práh výzvy v tokenech (400000), DEV_PIPELINE_COMPACT_ZACHRANA hranice, nad kterou se
# compact pustí i bez značky (850000: na plném okně by session skončila chybou a stála). Práh výzvy je nejvýš 60 % a záchrana
# nejvýš 85 % okna modelu (menší okno by se jinak naplnilo dřív, než výzva přijde). Okno zná jen vstup Stop hooku, ten ho
# ukládá pro PreCompact u vize i u session s DEV_PIPELINE_COMPACT_RUCNI=blokuj; neznámé okno se bere jako 200 tisíc.
# Požadavek, který API odmítlo (plné okno po přepnutí na menší model), pustí jeden automatický compact bez značky: příznak pust
# zapíše hook StopFailure a první doběhnutý tah ho smaže.

vc_cislo() { case "$1" in ''|*[!0-9]*|?????????????*) printf '%s' "$2" ;; *) printf '%s' "$1" ;; esac; }
vc_soubor() { local d="${TMPDIR:-/tmp}"; printf '%s/dev-pipeline-kontext/%s-%s' "${d%/}" "$1" "$2"; }

# vc_vize <proj> <session>: session vede rozdělanou vizi (předaná vize má stav hotovo a compact jí neuškodí).
vc_vize() {
  local r="$1/docs/.dalkove/relace.json" s
  [ -n "$2" ] && [ -f "$r" ] || return 1
  [ "$(jq -r --arg s "$2" 'if .session == $s and .druh == "vize" then "ano" else "" end' "$r" 2>/dev/null)" = ano ] || return 1
  s=$(jq -r '.stav // empty' "$1/docs/.dalkove/stav.json" 2>/dev/null)
  [ "$s" != hotovo ]
}
# vc_kontext <přepis>: tokeny kontextu podle usage poslední odpovědi hlavního vlákna; prázdné, když nejde zjistit.
vc_kontext() {
  [ -n "$1" ] && [ -f "$1" ] || return 0
  tail -n 400 "$1" 2>/dev/null | jq -R -s -r '[split("\n")[] | fromjson? | select(type == "object" and .type == "assistant" and .isSidechain != true)
    | .message.usage | select(type == "object") | ((.input_tokens // 0) + (.cache_read_input_tokens // 0) + (.cache_creation_input_tokens // 0))
    | select(. > 0)] | last // empty' 2>/dev/null
}
# vc_okno <session> <kontext>: okno modelu v tokenech. Neznámé je 200 tisíc (záchrana pak přijde včas), leda že kontext už je větší.
vc_okno() {
  local o="" f; f=$(vc_soubor okno "$1")
  [ -f "$f" ] && IFS= read -r o < "$f"
  o=$(vc_cislo "$o" 0)
  if [ "$o" -eq 0 ]; then if [ "$2" -gt 200000 ]; then o=1000000; else o=200000; fi; fi
  printf '%s' "$o"
}
# vc_zapis_okno <session> <okno ze vstupu Stop hooku>
vc_zapis_okno() {
  local f; [ "$(vc_cislo "$2" 0)" -gt 0 ] || return 0
  f=$(vc_soubor okno "$1"); mkdir -p "${f%/*}" 2>/dev/null
  printf '%s\n' "$2" > "$f" 2>/dev/null
}
# vc_mez <hranice> <procento okna> <session> <kontext>: menší z hranice a podílu okna modelu
vc_mez() {
  local m=$1 o; o=$(vc_okno "$3" "$4")
  [ $((o * $2 / 100)) -lt "$m" ] && m=$((o * $2 / 100))
  printf '%s' "$m"
}
vc_prah() { vc_mez "$(vc_cislo "${DEV_PIPELINE_VIZE_COMPACT:-}" 400000)" 60 "$1" "$2"; }
vc_zachrana() { vc_mez "$(vc_cislo "${DEV_PIPELINE_COMPACT_ZACHRANA:-}" 850000)" 85 "$1" "$2"; }
# Příznak zablokovaného compactu: PreCompact ho zapíše, zmizí s povoleným compactem.
vc_ceka() { [ -f "$(vc_soubor ceka "$1")" ]; }
vc_zapis_ceka() { local f; f=$(vc_soubor ceka "$1"); mkdir -p "${f%/*}" 2>/dev/null; : > "$f" 2>/dev/null; }
vc_smaz_ceka() { rm -f "$(vc_soubor ceka "$1")" 2>/dev/null; }
# vc_ulozeno <proj> <session> <kontext>: značka patří téhle session a kontext od ní nenarostl o víc než desetinu okna.
vc_ulozeno() {
  local f="$1/docs/.dalkove/vize-ulozeno" s="" k=""
  [ -f "$f" ] || return 1
  read -r s k < "$f" 2>/dev/null || true
  [ "$s" = "$2" ] || return 1
  k=$(vc_cislo "$k" 0)
  [ $(( $3 - k )) -le $(( $(vc_okno "$2" "$3") / 10 )) ] || return 1
  f=$(vc_soubor vyzva "$2")
  [ ! -f "$f" ] || [ -n "$(find "$1/docs/vize" -type f -newer "$f" 2>/dev/null | head -1)" ]
}
