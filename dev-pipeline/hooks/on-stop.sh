#!/usr/bin/env bash
# dev-pipeline Stop hook. Aktivní jen pro orchestrátorskou session (marker docs/.orchestrator-run
# se shodným session_id). Rozhoduje podle řádku „stav běhu:“ v docs/handoff.md:
#   běží …      → workflow nebo agent pracuje na pozadí, zastavení tahu je v pořádku, pokud žije cron kontroly stavu:
#                 razítko docs/.cron-od (epocha v sekundách, orchestrátor ho píše po CronCreate) chybí, nenese čas, nebo je
#                 starší než 6 dní → blokace s postupem obnovy cronu. Claude Code opakovaný cron po 7 dnech sám ruší
#                 a restart session ho ruší taky (razítko tehdy maže session-start-handoff.sh a setup); bez tiků stál běh
#                 hodiny bez dohledu a po každé mezeře nad hodinu padala cache orchestrátora.
#   zastaveno … → důvod ze zavřeného seznamu, čeká se na uživatele
#   hotovo      → finální fáze skončila
#   cokoli jiného nebo chybí → blokace s důvodem: běh nesmí stát bez rozjeté práce
# Při stop_hook_active (už jednou blokováno v témže tahu) pouští vždy, aby nevznikla smyčka.
# Během setupu běhu (scripts/orchestrate-setup.sh na pozadí) pouští vždy, bez ohledu na stav a razítko cronu: setup zapíše
# marker a handoff dřív, než commit s bránou doběhne, a orchestrátor na jeho výsledek čeká. Signál je příznak
# <adresář gitu>/dev-pipeline-setup-bezi, který setup drží po dobu běhu; příznak starší 30 minut (setup někdo zabil) neplatí.
#
# Řízení na dálku (scripts/dalkove.py konec-tahu, složka docs/.dalkove/): při konci tahu se zapisuje stav.json pro čtenáře
# mimo session. Jen když složka má relace.json (jinak se Python nepouští) a nikdy pro subagenta.
#   orchestrátor  rozhodování výše se nemění; kde hook konec tahu pouští, předá skriptu text stavu běhu (při běžícím
#                 setupu „běží setup“), kde blokuje, nevolá nic
#   jiná session  (marker chybí nebo nese jinou session; typicky vize a povýšení) předá počet běžících úloh na pozadí
#                 z pole background_tasks vstupu (-1, když pole chybí) a při stop_hook_active --podruhe; řádek „blok: …“
#                 ze skriptu vrátí jako blokaci (tah končí bez otázky v souboru a bez úloh na pozadí, jednou za tah)
#                 Session vize, na jejíž uložení čeká automatický compact nebo která je nad prahem kontextu, dostane při
#                 konci tahu navíc výzvu uložit stav do souborů (vize-compact.sh): bez uložení ho PreCompact nepustí
# Chyba Pythonu konec tahu pustí jako dřív.
set -uo pipefail

input=$(cat)
j() { printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null; }
sid=$(j '.session_id'); cwd=$(j '.cwd'); active=$(j '.stop_hook_active'); agent_id=$(j '.agent_id')
[ -n "$agent_id" ] && exit 0
proj="${CLAUDE_PROJECT_DIR:-$cwd}"
marker="$proj/docs/.orchestrator-run"
case "${BASH_SOURCE[0]}" in */*) here=${BASH_SOURCE[0]%/*} ;; *) here=. ;; esac
relace="$proj/docs/.dalkove/relace.json"
dalkove() { python3 -I "$here/../scripts/dalkove.py" konec-tahu "$proj" --session="$sid" "$@" 2>/dev/null; }
NL=$'\n'
# Session, která orchestrátor není: bez relace.json konec jako dřív; jinak stav tahu podle úloh na pozadí. Úloha běží,
# když její status není koncový (položka bez statusu se počítá).
jina_session() {
  local n out uloz=""
  okno_pro_compact
  [ -f "$relace" ] && [ -n "$sid" ] || exit 0
  n=$(printf '%s' "$input" | jq -r 'if (.background_tasks | type) == "array"
    then [.background_tasks[] | (if type == "object" then (.status // "" | tostring | ascii_downcase) else "" end)
          | select(. as $s | ["completed", "failed", "killed", "stopped", "cancelled", "canceled", "done"] | index($s) | not)] | length
    else -1 end' 2>/dev/null)
  case "$n" in ''|*[!0-9-]*) n=-1 ;; esac
  if [ "$active" = "true" ]; then out=$(dalkove --pozadi="$n" --podruhe) || out=""; else out=$(dalkove --pozadi="$n") || out=""; fi
  case "$out" in "blok: "?*) out=${out#blok: } ;; *) out="" ;; esac
  # Uložení před compactem vize; dva důvody jdou jednou blokací (tah se vrací nejvýš jednou).
  [ "$active" = "true" ] || uloz=$(vyzva_ulozit)
  [ -n "$uloz" ] && out="$uloz${out:+$NL$NL$out}"
  [ -n "$out" ] && jq -n --arg r "dev-pipeline: $out" '{decision:"block",reason:$r}'
  exit 0
}
# Okno modelu ze vstupu se uloží pro prahy compactu: PreCompact ho ve vstupu nemá. Jen u session, jejíž compact PreCompact
# řídí (vize a DEV_PIPELINE_COMPACT_RUCNI=blokuj).
vize=0
okno_pro_compact() {
  [ -n "$sid" ] && { [ -f "$relace" ] || [ "${DEV_PIPELINE_COMPACT_RUCNI:-}" = blokuj ]; } || return 0
  . "$here/vize-compact.sh" 2>/dev/null || return 0
  vc_vize "$proj" "$sid" && vize=1
  [ "$vize" = 1 ] || [ "${DEV_PIPELINE_COMPACT_RUCNI:-}" = blokuj ] || return 0
  vc_zapis_okno "$sid" "$(j '.context_window.context_window_size')"
  # Tah doběhl, okno tedy plné není: propustka po odmítnutém požadavku (on-stop-failure.sh) už neplatí.
  rm -f "$(vc_soubor pust "$sid")" 2>/dev/null
}
# Vize bez platné značky uložení, na kterou čeká zablokovaný compact, nebo která je nad prahem: text výzvy, jinak nic (postup
# v hooks/vize-compact.sh). Compact slibuje jen v prvním případě.
vyzva_ulozit() {
  local ctx proc
  [ "$vize" = 1 ] || return 0
  ctx=$(vc_kontext "$(j '.transcript_path')")
  case "$ctx" in ''|*[!0-9]*) return 0 ;; esac
  if vc_ceka "$sid"; then proc="a automatický compact čeká jen na uložení stavu: proběhne hned, nebo během další práce"
  elif [ "$ctx" -ge "$(vc_prah "$sid" "$ctx")" ]; then proc="a automatický compact může přijít kdykoli později; co není v souborech, se při něm ztratí"
  else return 0; fi
  vc_ulozeno "$proj" "$sid" "$ctx" && return 0
  : > "$(vc_soubor vyzva "$sid")" 2>/dev/null
  printf '%s' "Kontext vize má $ctx tokenů $proc. Než tah skončíš, udělej dva kroky:
1. Ulož do souborů, co je zatím jen v konverzaci: rozhodnutí i s tím, kdo je dal, fakta od uživatele doslova, zamítnuté varianty s důvodem a rozpracovaný další krok. Patří do rozepsané vize a do jejího záznamu session (docs/vize/<slug>/zaznam-session.md, bez složky vize přímo do draftu). Když už je všechno uložené, připiš do záznamu aspoň řádek, kde práce stojí.
2. Teprve potom spusť \`printf '%s\\n' '$sid $ctx' > '$proj/docs/.dalkove/vize-ulozeno'\`. Bez změny souboru vize značka neplatí.
Uživateli o tom nepiš."
}
[ -f "$marker" ] || jina_session
msid=$(jq -r '.session_id // empty' "$marker" 2>/dev/null)
[ -n "$msid" ] && [ "$msid" = "$sid" ] || jina_session

handoff="$proj/docs/handoff.md"
state=""; low=""
stav_behu() {
  if [ -f "$handoff" ]; then
    state=$(grep -m1 -iE '^[*_[:space:]]*stav běhu[*_[:space:]]*:' "$handoff" \
      | sed -E 's/^[^:]*:[[:space:]]*//; s/[*_]+//g; s/[[:space:]]+$//')
  fi
  low=$(printf '%s' "$state" | tr '[:upper:]' '[:lower:]')
}
# Konec tahu orchestrátora pustit: stav běhu jde do stav.json (jen se složkou dálkového řízení).
pust() { [ -f "$relace" ] && dalkove --stav-behu="$1" > /dev/null; exit 0; }
if [ "$active" = "true" ]; then [ -f "$relace" ] && stav_behu; pust "$state"; fi

gd=$(git -C "$proj" rev-parse --absolute-git-dir 2>/dev/null) || gd=""
if [ -n "$gd" ] && [ -f "$gd/dev-pipeline-setup-bezi" ] && [ -n "$(find "$gd/dev-pipeline-setup-bezi" -mmin -30 2>/dev/null)" ]; then
  pust "běží setup"
fi

block() { jq -n --arg r "dev-pipeline: $1" '{decision:"block",reason:$r}'; exit 0; }

stav_behu

# Stáří razítka cronu v sekundách; prázdné, když razítko chybí nebo nenese čas (jen číslice, nejvýš 12, ne z budoucnosti).
CRON_MAX=518400   # 6 dní: den rezervy před sedmidenním vypršením cronu
stari_cronu() {
  local od=""
  [ -f "$proj/docs/.cron-od" ] || return 0
  IFS= read -r od < "$proj/docs/.cron-od" || true
  od=$(printf '%s' "$od" | tr -d '[:space:]')
  case "$od" in ''|*[!0-9]*|?????????????*) return 0 ;; esac
  od=$(( $(date +%s) - 10#$od ))
  [ "$od" -ge 0 ] && printf '%s' "$od"
  return 0
}
cron_zije() {
  local s; s=$(stari_cronu)
  [ -n "$s" ] && [ "$s" -le "$CRON_MAX" ]
}
CRON_BLOK="Cron kontroly stavu chybí nebo do dne vyprší (razítko docs/.cron-od chybí, nenese čas, nebo je starší než 6 dní). Claude Code opakovaný cron po 7 dnech sám ruší a restart session ho ruší taky; bez tiků běh stojí bez dohledu a po mezeře nad hodinu padá cache. Udělej teď: CronList; starý cron kontroly stavu zruš (CronDelete); založ nový CronCreate se stejným promptem (každých 30 minut, prompt ze sekce Setup skillu orchestrate); pak zapiš razítko příkazem date +%s > docs/.cron-od"

case "$low" in
  "") block "Běh vize je aktivní, ale v docs/handoff.md chybí řádek „stav běhu:“. Doplň ho jednou z hodnot „běží workflow <název>“, „zastaveno: <důvod ze seznamu>“, „hotovo“, nebo popisem dalšího kroku, a ten krok hned udělej." ;;
  běží*|bezi*) cron_zije || block "$CRON_BLOK"; pust "$state" ;;
  zastaveno*|hotovo*) pust "$state" ;;
  *)
    # údržbový běh (řádek „cesta: údržba“ v hlavičce handoffu) nemá smyčku řezů: další krok je kolečko, sklizeň nebo zpráva
    if awk '/^## /{ exit } /^cesta:[[:space:]]*údržba/{ n = 1 } END { exit !n }' "$handoff" 2>/dev/null; then
      block "Údržbový běh je aktivní (stav běhu: „${state}“) a nic neběží. Nezastavuj se: udělej další krok údržbového běhu podle UDRZBA.md skillu orchestrate (spusť blok kolečka, vyhodnoť došlý výsledek, sklizeň a zpráva, nebo zapiš do handoffu „zastaveno: <důvod ze zavřeného seznamu>“ a napiš uživateli zprávu)."
    fi
    block "Běh vize je aktivní (stav běhu: „${state}“) a nic neběží. Nezastavuj se: udělej další krok smyčky (spusť blok PRD nebo blok stavby, vyhodnoť došlý výsledek, nebo zapiš do handoffu „zastaveno: <důvod ze zavřeného seznamu>“ a napiš uživateli zprávu)." ;;
esac
