#!/usr/bin/env bash
# dev-pipeline PreToolUse guard běhu (matcher: AskUserQuestion|Read|Grep|Glob|Bash|Write|Edit|MultiEdit|NotebookEdit).
#
# Aktivní JEN když v projektu leží docs/.orchestrator-run se session_id shodným s touto session; pro subagenta platí
# i ID předchozí session běhu (historie_session markeru: agent rozběhnutý před převzetím běhu po /login).
# Hlavní session (hook input bez agent_id) je orchestrátor: neptá se uživatele, nečte projekt
# (jen vizi nebo dokument údržby docs/udrzba.md, produkt.md, handoff, vize-spory, follow-ups, pojmy, rozhodnuti, závěrečnou zprávu, args a výsledky bloků
# v docs/.run-args.json, docs/.stavba-*.json, docs/.prd-*.json, docs/.kolecko.json, docs/.vysledek-*.json, log
# docs/.kontext.jsonl, deník vad ~/dev-pipeline-feedback.md a soubory pluginu), nespouští projekt, needituje kód.
# Subagenti (s agent_id): nečtou celý velký textový soubor (nad DEV_PIPELINE_READ_MAX_LINES řádků, výchozí 350) ani
# jeho úsek od DEV_PIPELINE_READ_CHUNK_LINES řádků (výchozí 300): Read bez limit nebo s limit ≥ 300, cat, less, more, bat,
# sed -n p nebo s rozsahem ≥ 300 řádků, head/tail -n ≥ 300, tail -n +K se zbytkem ≥ 300, awk '{print}'. Jen soubory pod cwd;
# výjimky: soubor předávky, tečkové stavové soubory docs/, roura v segmentu, přesměrování do souboru, heredoc; binární
# soubory a obrázky se neměří řádky. Do 1.8.1 platilo jen pro zdrojové přípony a Read s offset nebo limit prošel vždy:
# agenti četli PRD (.md) a soubory s limit 2000 celé. Radu Sereny dostanou jen u jazyků, které má projekt
# v .serena/project.yml. Obrázek nad DEV_PIPELINE_IMAGE_MAX_BYTES (výchozí 400 kB) nečtou celý: snímky se srovnávají
# skriptem a čte se zmenšený náhled. Opakované čtení téhož úseku a měření čtení hlídá hlidac-kontextu.sh.
# Orchestrátor i subagenti: příkaz se zsh příznakem expanze (${(f)…}) se zamítne dřív, než z něj vznikne dialog ke schválení.
# Subagenti nepouštějí čekací smyčku bez stropu (until nebo while se sleep bez počitadla, času ani break).
# Zápis subagentů posuzuje guard_zapis.py: relativní zápis po `cd` do neexistující složky dopadne do projektu (všichni), agent
# PRD a jeho kontrola píšou v projektu jen dokumenty.
# Všichni v běhu: do docs/reviews/ nepíšou skripty (pomocný skript patří do scratchpadu agenta) a do auto-paměti
# Claude Code (<config>/projects/*/memory/) nezapisují: rozhodnutí patří do vize-spory, stav do journalu.
# Fail-open: cokoli nejednoznačného projde. Deny = JSON permissionDecision, exit 0.
set -uo pipefail

input=$(cat)
j() { printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null; }
# Jedno volání jq pro hlavičku (příkaz s novými řádky jako \x1e): hook běží u každého nástroje v běhu a každé jq stojí
# ~10 ms; session z markeru čte sed, marker je jednořádkový JSON hooku prompt-submit.
IFS=$'\037' read -r tool sid agent_id cwd cmd0 fp0 off0 lim0 typ0 <<EOF
$(printf '%s' "$input" | jq -r '[.tool_name, .session_id, .agent_id, .cwd, ((.tool_input.command? // "") | tostring | gsub("\n"; "\u001e")), (.tool_input.file_path? // ""), (.tool_input.offset? // ""), (.tool_input.limit? // ""), .agent_type] | map(. // "" | tostring) | join("\u001f")' 2>/dev/null)
EOF
proj="${CLAUDE_PROJECT_DIR:-$cwd}"
marker="$proj/docs/.orchestrator-run"
[ -n "${tool:-}" ] && [ -f "$marker" ] || exit 0
msid=$(sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$marker" 2>/dev/null | head -1)
[ -n "$msid" ] || exit 0
if [ "$msid" != "${sid:-}" ]; then
  # Agent rozběhnutý před převzetím běhu v témže procesu (/login) může dál nést ID předchozí session: pořád je to agent
  # tohoto běhu a pravidla subagentů pro něj platí (historie_session markeru). Hlavní session s jiným ID orchestrátor není.
  [ -n "${agent_id:-}" ] && [ -n "${sid:-}" ] && jq -e --arg s "$sid" '((.historie_session // []) | map(.id)) + [.predchozi_session // ""] | index($s) != null' "$marker" >/dev/null 2>&1 || exit 0
fi
cmd=${cmd0//$'\x1e'/$'\n'}

plugin_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
MAX="${DEV_PIPELINE_READ_MAX_LINES:-350}"
USEK="${DEV_PIPELINE_READ_CHUNK_LINES:-300}"
LINES=0
BASE="$cwd"   # adresář pro relativní cesty; cd v příkazu ho posouvá

# Zamítnutí u subagenta běhu se připíše do stavu hlídače kontextu (zam, týž soubor a zámek jako hlidac-kontextu.sh):
# po deny PostToolUse neběží, hlídač by zamítnutí celého souboru do cteni/zamitnuto nezapočítal.
zam_plus() {
  local stdir st lock cekani=0 radky
  stdir="${TMPDIR:-/tmp}"; stdir="${stdir%/}/dev-pipeline-kontext"; st="$stdir/$agent_id"; lock="$st.lock"
  [ -d "$stdir" ] || mkdir -p "$stdir" 2>/dev/null
  until mkdir "$lock" 2>/dev/null; do
    cekani=$((cekani + 1)); if [ "$cekani" -gt 100 ]; then rmdir "$lock" 2>/dev/null; mkdir "$lock" 2>/dev/null; break; fi; sleep 0.02
  done
  radky=$(grep -v '^zam=' "$st" 2>/dev/null); z=$(sed -n 's/^zam=\([0-9]*\)$/\1/p' "$st" 2>/dev/null | head -1); z=${z:-0}
  { [ -n "$radky" ] && printf '%s\n' "$radky"; printf 'zam=%s\n' "$((z + 1))"; } > "$st.$$" 2>/dev/null && mv -f "$st.$$" "$st" 2>/dev/null
  rmdir "$lock" 2>/dev/null
}
deny() {
  [ -n "$agent_id" ] && zam_plus
  jq -n --arg r "dev-pipeline guard běhu: $1" \
    '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
  exit 0
}

abspath() {
  case "$1" in
    /*) printf '%s' "$1" ;;
    "~"*) printf '%s%s' "$HOME" "${1#\~}" ;;
    *) printf '%s/%s' "$BASE" "$1" ;;
  esac
}

# Deník vad pipeline (KONTRAKT): zapisuje ho orchestrátor po návratu bloku. Leží mimo ~/.claude, protože tu cestu
# sandbox Claude Code chrání.
FEEDBACK="$HOME/dev-pipeline-feedback.md"
# Cesty, které orchestrátor smí číst.
orch_read_ok() {
  local p; p=$(abspath "$1")
  case "$p" in
    "$plugin_root"/*|"$HOME"/.claude/*|"$FEEDBACK"|/private/tmp/*|/tmp/*|/var/folders/*) return 0 ;;
    "$proj"/docs/handoff.md|"$proj"/docs/vize*|"$proj"/docs/follow-ups.md|"$proj"/docs/produkt.md|"$proj"/docs/.orchestrator-run|"$proj"/docs/.orchestrator-session) return 0 ;;
    # stálý dokument údržbového běhu (místo vize)
    "$proj"/docs/udrzba.md) return 0 ;;
    # slovník a rozhodnutí projektu (jen ke čtení) a závěrečná zpráva, jejíž kostru skládá scripts/zprava.py
    "$proj"/docs/pojmy.md|"$proj"/docs/rozhodnuti.md|"$proj"/docs/zaverecna-zprava.md) return 0 ;;
    # args a výsledky bloků na disku: po compactu je orchestrátor čte odtud (PO-COMPACTU), jinak by je znovu zjišťoval;
    # plné seznamy stavby (docs/.vysledek-stavba-NN.json) čte jen při potřebě, compacty počítá z docs/.kontext.jsonl
    "$proj"/docs/.run-args.json|"$proj"/docs/.stavba-*.json|"$proj"/docs/.prd-*.json|"$proj"/docs/.kolecko.json) return 0 ;;
    "$proj"/docs/.vysledek-*.json|"$proj"/docs/.kontext.jsonl) return 0 ;;
    # nové spory řezu, který se ještě nestaví (bloky PRD v projektu se slotem nebo s polem kontrola)
    "$proj"/docs/.vyhled/vize-spory.md) return 0 ;;
    # složka řízení na dálku (stav, otázky, odpovědi, hlášení, slot): orchestrátor ji vede přes scripts/dalkove.py a čte ji
    "$proj"/docs/.dalkove|"$proj"/docs/.dalkove/*) return 0 ;;
  esac
  return 1
}
# Cesty, do kterých orchestrátor smí psát.
orch_write_ok() {
  local p; p=$(abspath "$1")
  case "$p" in
    "$proj"/docs/*|"$HOME"/.claude/*|"$FEEDBACK"|/private/tmp/*|/tmp/*|/var/folders/*) return 0 ;;
  esac
  return 1
}

ORCH_READ="Orchestrátor nečte projekt. Sám čteš jen vizi (v údržbovém běhu docs/udrzba.md), produkt.md, handoff, vize-spory, follow-ups, pojmy, rozhodnuti, závěrečnou zprávu, args a výsledky bloků (docs/.run-args.json, docs/.stavba-*.json, docs/.prd-*.json, docs/.kolecko.json, docs/.vysledek-*.json), docs/.kontext.jsonl, složku řízení na dálku docs/.dalkove/, ~/dev-pipeline-feedback.md a soubory pluginu; na cokoli z kódu, PRD, reportů, diffů nebo logů pošli agenta dev-pipeline:pruzkum s přesnou otázkou, formátem důkazů a stropem délky návratu."
ORCH_RUN="Orchestrátor nespouští projekt (balíčkovač, testy, typecheck, curl, deploy). Tu práci dělají fázoví agenti v bloku stavby; stav si nech ověřit agentem a převzít jen výsledek."
ORCH_EDIT="Orchestrátor needituje kód ani konfiguraci projektu; píše jen do docs/ (handoff, vize-spory, follow-ups). Opravy dělá fix agent v bloku stavby."

# bez podprocesů (sed+awk stály ~6 ms na segment): první slovo bez obalu sudo/env/time/nice/nohup; set -f, aby hvězdička
# v příkazu neexpandovala na soubory
first_word() {
  local w
  set -f; set -- $1; set +f
  w=${1#\(}; w=${w#\{}
  case "$w" in ''|sudo|env|time|nice|nohup) w=${2:-} ;; esac
  printf '%s' "$w"
}
# Argumenty od 2. slova, které nejsou flagy; xargs rozumí uvozovkám a zpětnému lomítku (cesty s mezerou), na nepárové
# uvozovce vrátí prázdno (fail-open). Závorka příkazu v podshellu se odřízne.
file_args() {
  local a
  printf '%s' "${1#\{}" | sed 's/^[[:space:]]*(//; s/)[[:space:]]*$//' | xargs printf '%s\n' 2>/dev/null | while IFS= read -r a; do
    case "$a" in ''|-*) ;; *) printf '%s\n' "$a" ;; esac
  done | sed '1d'
}

# Segmenty složeného příkazu, jeden na řádek: dělí na | ; & a konci řádku jen MIMO uvozovky (konec řádku v uvozovkách
# je mezera, zpětné lomítko escapuje). Text v uvozovkách zůstává v segmentu (cesty čtení se kontrolují i v uvozovkách).
# Proč: dělení i uvnitř uvozovek bralo `grep -E 'agent-browser|curl|wrangler'` orchestrátora jako příkaz curl.
segmenty() {
  printf '%s' "$1" | awk 'BEGIN { RS = "\001"; sq = "\047" } {
    s = $0; q = ""; out = ""; n = length(s)
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1)
      if (q == sq) { if (c == sq) q = ""; out = out (c == "\n" ? " " : c); continue }
      if (c == "\\" && i < n) { d = substr(s, i + 1, 1); out = out c (d == "\n" ? " " : d); i++; continue }
      if (q == "\"") { if (c == "\"") q = ""; out = out (c == "\n" ? " " : c); continue }
      if (c == sq || c == "\"") { q = c; out = out c; continue }
      if (c == "|" || c == ";" || c == "&" || c == "\n") { print out; out = ""; continue }
      out = out c
    }
    print out
  }'
}

# ---------- orchestrátor ----------
# Tělo datového heredocu (cat/tee nebo přesměrování do souboru) není příkaz, je to text; stejná funkce jako v guard-blast-radius.
# Bez ní orchestrátor neprošel se zápisem do ~/dev-pipeline-feedback.md, jehož záhlaví nebo řádek začínal wrangler, pnpm nebo curl.
# Orchestrátorovi se navíc vynechává tělo heredocu do interpretu jiného než shell (python3 - <<'EOF'): je to kód skriptu,
# ne příkazy shellu (text „…; vitest projekt admin; …“ v pythonu, který upravoval handoff, není příkaz vitest).
# Heredoc do shellu (bash <<EOF, ssh host <<EOF) se dál kontroluje.
INTERPRET_HEREDOC='(^|[|;&[:space:](])(python[0-9.]*|node|ruby|perl|php|deno)([[:space:]]|$)'
strip_data_heredocs() {
  local line delim="" out="" probe trimmed d
  while IFS= read -r line || [ -n "$line" ]; do
    if [ -n "$delim" ]; then
      trimmed=$(printf '%s' "$line" | sed 's/^[[:space:]]*//')
      [ "$trimmed" = "$delim" ] && delim=""
      continue
    fi
    probe=$(printf '%s' "$line" | sed 's/<<</@@HS@@/g')   # herestring není heredoc
    case "$probe" in
      *"<<"*)
        # datový heredoc (cat/tee nebo přesměrování do souboru na témže řádku) nebo heredoc do interpretu jiného než shell
        if printf '%s' "$probe" | grep -Eq '(^|[|;&[:space:]])(cat|tee)([[:space:]]|$)|>>?[[:space:]]*[^[:space:]|&]' \
           || printf '%s' "$probe" | grep -Eq "$INTERPRET_HEREDOC"; then
          d=$(printf '%s' "$probe" | sed -n "s/.*<<-\{0,1\}[[:space:]]*[\"']\{0,1\}\([A-Za-z_][A-Za-z0-9_]*\)[\"']\{0,1\}.*/\1/p")
          [ -n "$d" ] && delim="$d"
        fi
        ;;
    esac
    out="$out$line
"
  done <<HEREDOC_STRIPPER_EOF
$1
HEREDOC_STRIPPER_EOF
  printf '%s' "$out"
}
# Segmenty pro kontrolu orchestrátora: segmenty mimo uvozovky; řetězec pro shell (bash -c, sh -c, eval) je příkaz,
# proto se jeho segment rozdělí ještě naivně i uvnitř uvozovek, aby `bash -c "cd x; pnpm test"` neprošel.
orch_segmenty() {
  local seg
  while IFS= read -r seg; do
    printf '%s\n' "$seg"
    if printf '%s' "$seg" | grep -Eq '(^|[[:space:](])((ba|z)?sh[[:space:]]+-[A-Za-z]*c|eval)[[:space:]]'; then
      printf '%s\n' "$seg" | sed -E "s/.*((ba|z)?sh[[:space:]]+-[A-Za-z]*c|eval)[[:space:]]+//" | tr '|;&' '\n' | sed -E "s/^[[:space:]]*[\"']+//; s/[\"']+[[:space:]]*$//"
    fi
  done < <(segmenty "$1")
}
# Cíl přesměrování >> není čtený argument: `cat >> docs/journal.md <<EOF` je připsání do souboru, který orchestrátor
# číst nesmí, ale psát ano. Cíl se posuzuje jako zápis (smí do něj psát?), ne jako čtení; `cat docs/journal.md` dál neprojde.
orch_bash() {
  local cmd="$1" seg w a p cil
  while IFS= read -r seg; do
    [ -z "${seg// /}" ] && continue
    w=$(first_word "$seg")
    case "$w" in
      pnpm|npm|npx|yarn|bun|pytest|vitest|jest|tsc|turbo|curl|wget|railway|wrangler|docker|make|cargo)
        deny "$ORCH_RUN" ;;
      cat|head|tail|sed|awk|grep|rg|find|less|more|bat|wc|diff)
        cil=0
        while IFS= read -r a; do
          if [ "$cil" = 1 ]; then cil=0; orch_write_ok "$a" || deny "$ORCH_EDIT (cesta: $a)"; continue; fi
          case "$a" in
            '>>'|[0-9]'>>'|'&>>') cil=1; continue ;;
            '>>'?*|[0-9]'>>'?*|'&>>'?*) orch_write_ok "${a#*>>}" || deny "$ORCH_EDIT (cesta: ${a#*>>})"; continue ;;
          esac
          p=$(abspath "$a"); { [ -f "$p" ] || [ -d "$p" ]; } || continue
          orch_read_ok "$a" || deny "$ORCH_READ (cesta: $a)"
        done < <(file_args "$seg") ;;
      git)
        if printf '%s' "$seg" | grep -Eq '(^|[[:space:]])git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+(diff|show|log[[:space:]]+.*-p)' \
           && ! printf '%s' "$seg" | grep -Eq -- '--(stat|shortstat|name-only|name-status|oneline)'; then
          deny "Orchestrátor nečte diffy ani obsah commitů; použij --stat nebo --name-only, obsah ti shrne agent."
        fi ;;
    esac
  done < <(orch_segmenty "$cmd")
}

# ---------- subagenti ----------
src_ext_ok() {
  case "${1##*.}" in
    ts|tsx|js|jsx|mjs|cjs|mts|cts|py|go|rs|java|kt|kts|cs|php|rb|swift|c|cc|cpp|h|hpp|scala|dart) return 0 ;;
  esac
  return 1
}
# Velký textový soubor pod projektem: ne předávka ani tečkový stavový soubor docs/, ne obrázek ani binární soubor.
big_source() {
  local p; p=$(abspath "$1")
  [ -f "$p" ] || return 1
  case "$p" in "$proj"/*) ;; *) return 1 ;; esac
  case "$p" in */docs/reviews/predavka-*.md|*/docs/.[!/]*) return 1 ;; esac
  is_image_path "$p" && return 1
  LC_ALL=C grep -qI '' "$p" 2>/dev/null || return 1
  LINES=$(wc -l < "$p" | tr -d ' ')
  [ "$LINES" -gt "$MAX" ]
}
# Přípony, pro které má projekt language server Sereny (.serena/project.yml: language_servers, languages nebo language);
# rada Sereny u jazyka bez language serveru vede k marným voláním.
SERENA_EXT=""
serena_ext() {
  [ -n "$SERENA_EXT" ] && return 0
  local y="$proj/.serena/project.yml" l
  SERENA_EXT=" "
  [ -f "$y" ] || return 0
  for l in $(awk '
    /^[[:space:]]*#/ { next }
    /^(language_servers|languages):/ { blok = 1; sub(/^[a-z_]+:[[:space:]]*/, ""); if ($0 != "") { gsub(/[][,"\047]/, " "); print }; next }
    /^language:/ { sub(/^language:[[:space:]]*/, ""); gsub(/["\047]/, ""); print; next }
    blok && /^[[:space:]]*-/ { sub(/^[[:space:]]*-[[:space:]]*/, ""); gsub(/["\047]/, ""); print; next }
    /^[^[:space:]]/ { blok = 0 }' "$y"); do
    case "$l" in
      typescript|javascript|vue) SERENA_EXT="$SERENA_EXT ts tsx js jsx mjs cjs mts cts" ;;
      python*) SERENA_EXT="$SERENA_EXT py pyi" ;;
      go) SERENA_EXT="$SERENA_EXT go" ;; rust) SERENA_EXT="$SERENA_EXT rs" ;; java) SERENA_EXT="$SERENA_EXT java" ;;
      kotlin) SERENA_EXT="$SERENA_EXT kt kts" ;; csharp*) SERENA_EXT="$SERENA_EXT cs" ;; php*) SERENA_EXT="$SERENA_EXT php" ;;
      ruby*) SERENA_EXT="$SERENA_EXT rb" ;; swift) SERENA_EXT="$SERENA_EXT swift" ;; scala) SERENA_EXT="$SERENA_EXT scala" ;;
      dart) SERENA_EXT="$SERENA_EXT dart" ;; cpp|c|clangd) SERENA_EXT="$SERENA_EXT c cc cpp h hpp" ;;
    esac
  done
  SERENA_EXT="$SERENA_EXT "
}
read_reason() {
  serena_ext
  case "$SERENA_EXT" in
    *" ${1##*.} "*)
      printf 'Soubor %s má %s řádků. Celé velké soubory se nečtou: použij mcp__serena__get_symbols_overview a mcp__serena__find_symbol (include_body=true) na to, co potřebuješ, nebo čti úsek pod %s řádků (Read s offset/limit, sed -n s užším rozsahem).' "$1" "$2" "$USEK" ;;
    *)
      if src_ext_ok "$1"; then
        printf 'Soubor %s má %s řádků. Celé velké soubory se nečtou: najdi místo přes rg -n a čti úsek pod %s řádků (Read s offset/limit, sed -n s užším rozsahem). Serena tenhle jazyk v projektu nemá (.serena/project.yml), nepoužívej ji na něj.' "$1" "$2" "$USEK"
      else
        printf 'Soubor %s má %s řádků. Celé velké soubory se nečtou: najdi místo přes rg -n (nadpis, klíč, identifikátor) a čti úsek pod %s řádků (Read s offset/limit, sed -n s užším rozsahem).' "$1" "$2" "$USEK"
      fi ;;
  esac
}
check_one() { big_source "$1" && deny "$(read_reason "$1" "$LINES")"; return 0; }
check_files() { local a; while IFS= read -r a; do check_one "$a"; done < <(file_args "$1"); }
# Úsek od K do konce velkého souboru: zbytek ≥ USEK je čtení celku.
check_rest_one() { big_source "$1" && [ $((LINES - $2 + 1)) -ge "$USEK" ] && deny "$(read_reason "$1" "$LINES")"; return 0; }
check_rest() { local a; while IFS= read -r a; do check_rest_one "$a" "$2"; done < <(file_args "$1"); }

sub_read() {
  local fp="$fp0" off="$off0" lim="$lim0"
  [ -n "$fp" ] || return 0
  big_image "$fp" && deny "$(image_reason "$fp")"
  case "$off" in ''|*[!0-9]*) off=1 ;; esac
  case "$lim" in
    ''|*[!0-9]*) check_rest_one "$fp" "$off" ;;
    *) [ "$lim" -ge "$USEK" ] && check_rest_one "$fp" "$off" ;;
  esac
  return 0
}
# Čekací smyčka bez stropu: until nebo while se sleep, u které není vidět strop. Podmínka, která nenastane, nechá proces
# viset i po timeoutu Bash nástroje a agent pak pouští další smyčku. Strop je jen:
#   - čtení vstupu v podmínce smyčky (while … read …; do),
#   - počitadlo, které příkaz mění aritmetikou (i=$((i+1)), ((i++)), let i) a porovnává s mezí,
#   - mez času (SECONDS nebo date +%s s porovnáním),
#   - smyčka celá pod timeout nebo gtimeout: leží v uvozovkách (timeout 300 bash -c '…') a nesoudí se.
# break, slovo timeout ani (( )) jinde v příkazu strop nejsou: break za podmínkou, která nenastane, smyčku neukončí.
# Fail-open a bez podprocesů (běží před každým příkazem subagenta): text v uvozovkách smyčku jen cituje (zpráva commitu,
# echo), proto se obsah jednoduchých uvozovek před hledáním vypouští celý a z dvojitých zůstanou jen znaky jmen, $, + % -
# a mezera (odkaz na počitadlo "$i" a "$(date +%s)" v podmínce zůstávají čitelné, oddělovače příkazů ne). Smyčka se pozná
# jen na místě příkazu (začátek, za ; & | ( { nebo na novém řádku) a příkaz s heredocem se nesoudí vůbec; `pgrep -f`
# se nezakazuje.
SMYCKA_BEZ_STROPU='Čekací smyčka bez stropu (until nebo while se sleep) se nepouští: podmínka, která nenastane, nechá proces viset i po timeoutu nástroje, a break za takovou podmínkou strop není. Čekej smyčkou s pevným počtem iterací, jedno čekací volání nejvýš 4,5 minuty: for i in $(seq 1 26); do …; sleep 10; done; potom podmínku vyhodnoť a případně čekej dalším voláním.'
NL=$'\n'
RE_KLIC='(^|[;&|({]|'"$NL"')[[:space:]]*(until|while)[[:space:]]'
RE_DO='(;|'"$NL"')[[:space:]]*do([[:space:]]|$)'
RE_READ='(^|[[:space:];|&(!])read([[:space:]]|$)'
RE_CAS='SECONDS|date[[:space:]]+(-u[[:space:]]+)?[+]%s'
RE_POROVNANI='[[:space:]]-(lt|le|gt|ge)[[:space:]]|\(\([^)]*[<>]'
# změna proměnné aritmetikou: jméno je ve skupině 2 (i=$((…)), i=$[…], i=$(expr …)), 5 (((++i))), 6 (((i++)), ((i+=1)),
# ((i=i+1))), 9 (let i) nebo 11 (i="$((i+1))", ze kterého po vypuštění obsahu uvozovek zbude i="$i+1")
RE_ZMENA='(^|[^A-Za-z0-9_])([A-Za-z_][A-Za-z0-9_]*)=\$(\(\(|\[|\([[:space:]]*expr[[:space:]])|\(\([[:space:]]*(\+\+|--)[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)|\(\([[:space:]]*([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*(\+\+|--|\+=|-=|=[^=])|(^|[^A-Za-z0-9_])let[[:space:]]+"?([A-Za-z_][A-Za-z0-9_]*)|(^|[^A-Za-z0-9_])([A-Za-z_][A-Za-z0-9_]*)="\$[A-Za-z0-9_ ]*[+-]'
# Text příkazu bez obsahu jednoduchých uvozovek a s proředěným obsahem dvojitých do BEZ; zpětné lomítko před uvozovkou
# ji ruší. Krok je jedna uvozovka, ne znak: délka příkazu čas neurčuje.
BEZ=""
bez_uvozovek() {
  local r=$1 pre q lom obsah
  BEZ=""
  while :; do
    case "$r" in *[\'\"]*) ;; *) BEZ+=$r; return 0 ;; esac
    pre=${r%%[\'\"]*}; q=${r:${#pre}:1}; r=${r:$((${#pre} + 1))}
    BEZ+=$pre$q
    lom=${pre##*[!\\]}
    [ $(( ${#lom} % 2 )) = 1 ] && continue   # \' nebo \" mimo uvozovky je znak, ne začátek
    if [ "$q" = "'" ]; then
      case "$r" in *\'*) r=${r#*\'}; BEZ+=$q ;; *) return 0 ;; esac
    else
      obsah=""
      while :; do
        case "$r" in *\"*) ;; *) return 0 ;; esac
        pre=${r%%\"*}; r=${r#*\"}; obsah+=$pre; lom=${pre##*[!\\]}
        [ $(( ${#lom} % 2 )) = 1 ] || break
      done
      BEZ+=${obsah//[!A-Za-z0-9_\$ +%-]/}$q
    fi
  done
}
smycka_bez_stropu() {
  local t zb m c r telo cele v re nasel
  case "$1" in *until*sleep*|*while*sleep*) ;; *) return 1 ;; esac
  [[ $1 =~ $RE_KLIC ]] || return 1
  bez_uvozovek "$1"; t=$BEZ; zb=$t
  while [[ $zb =~ $RE_KLIC ]]; do
    m=${BASH_REMATCH[0]}; zb=${zb#*"$m"}
    [[ $zb =~ $RE_DO ]] || continue
    m=${BASH_REMATCH[0]}; c=${zb%%"$m"*}; r=${zb#*"$m"}; telo=${r%%done*}
    case "$c$telo" in *sleep*) ;; *) continue ;; esac
    [[ $c =~ $RE_READ ]] && continue
    if [[ "$c $r" =~ $RE_CAS ]] && [[ "$c $r" =~ $RE_POROVNANI ]]; then continue; fi
    cele=$t; nasel=0
    while [[ $cele =~ $RE_ZMENA ]]; do
      v="${BASH_REMATCH[2]}${BASH_REMATCH[5]}${BASH_REMATCH[6]}${BASH_REMATCH[9]}${BASH_REMATCH[11]}"; cele=${cele#*"${BASH_REMATCH[0]}"}
      [ -n "$v" ] || continue
      re='\$\{?'"$v"'\}?"?[[:space:]]+(-(lt|le|gt|ge|eq|ne)|==?|!=)[[:space:]]|[[:space:]]-(lt|le|gt|ge|eq|ne)[[:space:]]+"?\$\{?'"$v"'\}?([^A-Za-z0-9_]|$)|\(\([[:space:]]*\$?'"$v"'[[:space:]]*([<>]|[=!]=)|([<>]=?|[=!]=)[[:space:]]*\$?'"$v"'[[:space:]]*\)\)'
      if [[ "$c $r" =~ $re ]]; then nasel=1; break; fi
    done
    [ "$nasel" = 1 ] && continue
    return 0
  done
  return 1
}
sub_bash() {
  local cmd="$1" seg w rng x y n k a prog d
  case "$cmd" in *"<<"*) return 0 ;; esac
  smycka_bez_stropu "$cmd" && deny "$SMYCKA_BEZ_STROPU"
  while IFS= read -r seg; do
    # Roura v segmentu (|| není roura): do kontextu jde až výstup posledního členu. Výstup přesměrovaný do souboru do
    # kontextu nejde (sed -n 177,866p a.ts > $TMPDIR/a.ts je zápis, ne čtení). 2> a >&2 se nepočítají: chyby a stderr
    # kontext dostane.
    case "${seg//||/}" in *"|"*) continue ;; esac
    printf '%s' "$seg" | grep -Eq '(^|[^0-9&>])>>?[[:space:]]*[^&[:space:]]' && continue
    w=$(first_word "$seg")
    case "$w" in
      cd)
        # cd posune základ relativních cest pro další segmenty (cd apps/web && cat src/big.ts)
        d=$(file_args "$seg" | head -1); d=${d%\)}
        case "$d" in '') BASE="$cwd" ;; *) BASE=$(abspath "$d") ;; esac ;;
      cat|less|more|bat) check_files "$seg" ;;
      sed)
        printf '%s' "$seg" | grep -Eq '(^|[[:space:]])-[A-Za-z]*i' && continue
        if printf '%s' "$seg" | grep -Eq -- "-n(e|[[:space:]]+-e)?[[:space:]]*['\"]?p['\"]?([[:space:]]|$)"; then check_files "$seg"; continue; fi
        rng=$(printf '%s' "$seg" | sed -nE "s/.*-n(e|[[:space:]]+-e)?[[:space:]]*['\"]?([0-9]+),(\\$|[0-9]+)p['\"]?.*/\2 \3/p")
        [ -n "$rng" ] || continue
        x=${rng% *}; y=${rng#* }
        if [ "$y" = '$' ]; then check_rest "$seg" "$x"
        elif [ $((y - x + 1)) -ge "$USEK" ]; then check_files "$seg"; fi ;;
      head)
        n=$(printf '%s' "$seg" | sed -nE 's/.*head[[:space:]]+(-n[[:space:]]*|-)([0-9]+).*/\2/p')
        [ -n "$n" ] && [ "$n" -ge "$USEK" ] && check_files "$seg" ;;
      tail)
        k=$(printf '%s' "$seg" | sed -nE 's/.*tail[[:space:]]+-n[[:space:]]*\+([0-9]+).*/\1/p')
        if [ -n "$k" ]; then check_rest "$seg" "$k"
        else
          n=$(printf '%s' "$seg" | sed -nE 's/.*tail[[:space:]]+(-n[[:space:]]*|-)([0-9]+).*/\2/p')
          [ -n "$n" ] && [ "$n" -ge "$USEK" ] && check_files "$seg"
        fi ;;
      awk)
        # jen holý průchod celým souborem (program i s mezerami mezi uvozovkami); awk s programem stráž neřeší
        prog=$(printf '%s' "$seg" | sed -nE "s/^[[:space:]]*[({]?[[:space:]]*awk[[:space:]]+(['\"]([^'\"]*)['\"]|([^[:space:]]+)).*/\2\3/p" | tr -d ' ')
        case "$prog" in '{print}'|'{print$0}'|1) check_files "$seg" ;; esac ;;
    esac
  done < <(printf '%s\n' "$cmd" | tr ';&' '\n')
}

# docs/.verify-passed píše jen scripts/verify-marker.sh (verify agent po zelené plné bráně, deploy přenosem --zvedni).
VERIFY_MARK="docs/.verify-passed zapisuje jen scripts/verify-marker.sh po zelené plné bráně (verify agent v bloku stavby). Ručně zapsaný marker by pre-commit hooku podvrhl doklad, že suita proběhla; to není oprava, to je obcházení brány. Když je brána červená, oprav příčinu a nech verify proběhnout znovu."
is_verify_marker_path() { case "$(abspath "$1")" in */docs/.verify-passed) return 0 ;; esac; return 1; }
# Zápis = cílem je sám marker: přesměrování do něj, tee/touch/install/truncate s ním, cp/mv/ln s ním jako cílem, dd of=,
# sed/perl -i nad ním, nebo skript (python, node…), který ho zmiňuje a zapisuje. Čtení markeru s `2>/dev/null` jinde
# v příkazu zápis není.
bash_writes_verify_marker() {
  case "$1" in *".verify-passed"*) ;; *) return 1 ;; esac
  if printf '%s' "$1" | grep -Eq "$INTERPRET_HEREDOC" \
     && printf '%s' "$1" | grep -Eq "write|['\"][wa]b?\+?['\"]|['\"]>>?['\"]"; then
    return 0
  fi
  local seg w posl
  while IFS= read -r seg; do
    case "$seg" in *".verify-passed"*) ;; *) continue ;; esac
    case "$seg" in *verify-marker.sh*) continue ;; esac
    printf '%s' "$seg" | grep -Eq ">[>|]?[[:space:]]*[\"']?[^[:space:]\"'|;&<>]*\\.verify-passed" && return 0
    w=$(first_word "$seg")
    case "$w" in
      tee|touch|install|truncate) return 0 ;;
      cp|mv|ln|rsync)
        posl=$(printf '%s' "$seg" | awk '{print $NF}' | tr -d "'\"")
        case "$posl" in *.verify-passed) return 0 ;; esac ;;
      dd) printf '%s' "$seg" | grep -Eq 'of=[^[:space:]]*\.verify-passed' && return 0 ;;
      sed|perl) printf '%s' "$seg" | grep -Eq '(^|[[:space:]])-[A-Za-z]*i' && return 0 ;;
    esac
  done < <(segmenty "$1")
  return 1
}
# Do docs/reviews/ patří reporty .md, doklady .json a logy; pomocný skript ne: brána ho lintuje (eslint . lintuje
# i gitignorované soubory), zčervená cizímu řezu a fix brány pak sahá na sdílenou konfiguraci.
REVIEW_SKRIPT_EXT='mjs|cjs|js|jsx|ts|tsx|mts|cts|py|sh|bash|zsh|rb|pl|php'
REVIEW_SKRIPT="Do docs/reviews/ patří jen reporty .md, doklady .json a logy, ne skripty: brána je lintuje (eslint . vidí i gitignorované soubory), skript tam shodí bránu cizímu řezu a fix brány pak sahá na sdílenou konfiguraci. Pomocný skript dej do scratchpadu agenta; když jím něco dokládáš, uveď v reportu příkaz."
is_review_script() { printf '%s' "$1" | tr -d "'\"" | grep -Eq "(^|/)docs/reviews/([^[:space:]]*/)?[^/[:space:]]+\.($REVIEW_SKRIPT_EXT)$"; }
bash_writes_review_script() {
  case "$1" in *docs/reviews*) ;; *) return 1 ;; esac
  local seg w posl a
  while IFS= read -r seg; do
    case "$seg" in *docs/reviews*) ;; *) continue ;; esac
    printf '%s' "$seg" | grep -Eq ">[>|]?[[:space:]]*[\"']?[^[:space:]\"'|;&<>]*docs/reviews/[^[:space:]\"'|;&<>]*\.($REVIEW_SKRIPT_EXT)([\"'[:space:]]|$)" && return 0
    w=$(first_word "$seg")
    case "$w" in
      tee) for a in $(file_args "$seg"); do is_review_script "$a" && return 0; done ;;
      cp|mv|ln|install|rsync)
        posl=$(printf '%s' "$seg" | awk '{print $NF}' | tr -d "'\"")
        if is_review_script "$posl"; then return 0; fi
        # cíl je adresář docs/reviews(/): rozhoduje přípona zdroje
        case "$posl" in
          docs/reviews|docs/reviews/|*/docs/reviews|*/docs/reviews/)
            for a in $(printf '%s' "$seg" | awk '{for (i = 2; i < NF; i++) if ($i !~ /^-/) print $i}' | tr -d "'\""); do
              case "$a" in *.*) printf '%s' "${a##*.}" | grep -Eqx "$REVIEW_SKRIPT_EXT" && return 0 ;; esac
            done ;;
        esac ;;
    esac
  done < <(segmenty "$1")
  return 1
}
# Auto-paměť Claude Code (<config>/projects/<projekt>/memory/) se v běhu nepíše: orchestrátor ani subagent do ní
# nezapisují rozhodnutí ani stav (rozhodnutí patří do vize-spory, stav do journalu). Čtení paměti projde.
PAMET="Auto-paměť se v běhu nepíše; rozhodnutí patří do docs/vize-spory.md, stav běhu do journalu a handoffu."
CFG_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
# Cesta do paměti: absolutní, s ~, $HOME, ${HOME}, $CLAUDE_CONFIG_DIR, ${CLAUDE_CONFIG_DIR} (literály se rozvinou), nebo
# jakýkoli <něco>/.claude/projects/<projekt>/memory. Projektový adresář src/memory/ paměť není.
is_memory_path() {
  local p; p=$(printf '%s' "$1" | tr -d "'\"")
  p=${p//\$\{HOME\}/$HOME}; p=${p//\$HOME/$HOME}; p=${p//\$\{CLAUDE_CONFIG_DIR\}/$CFG_DIR}; p=${p//\$CLAUDE_CONFIG_DIR/$CFG_DIR}
  p=$(abspath "$p")
  case "$p" in
    "$CFG_DIR"/projects/*/memory|"$CFG_DIR"/projects/*/memory/*|*/.claude/projects/*/memory|*/.claude/projects/*/memory/*) return 0 ;;
  esac
  return 1
}
# Relativní cíl zápisu po `cd <paměť>` v témže příkazu je zápis do paměti; absolutní cíl se posuzuje sám.
memory_cil() {
  is_memory_path "$1" && return 0
  [ "$V_PAMETI" = 1 ] || return 1
  case "$(printf '%s' "$1" | tr -d "'\"")" in /*|"~"*|"\$"*) return 1 ;; *) return 0 ;; esac
}
V_PAMETI=0
bash_writes_memory() {
  case "$1" in *memory*) ;; *) return 1 ;; esac
  local seg w a cil
  # Heredoc do interpretu (python, node): zápis + token s cestou do paměti kdekoli v textu; projektová cesta
  # (apps/api/src/memory/store.ts) nestačí.
  if printf '%s' "$1" | grep -Eq "$INTERPRET_HEREDOC" \
     && printf '%s' "$1" | grep -Eq "write|['\"][wa]b?\+?['\"]|['\"]>>?['\"]"; then
    for a in $(printf '%s' "$1" | grep -oE "[^[:space:]'\"(),;]*memory[^[:space:]'\"(),;]*"); do
      is_memory_path "$a" && return 0
    done
  fi
  V_PAMETI=0
  while IFS= read -r seg; do
    [ -z "${seg// /}" ] && continue
    w=$(first_word "$seg")
    if [ "$w" = cd ]; then
      a=$(printf '%s' "$seg" | awk '{print $2}')
      if [ -n "$a" ] && is_memory_path "$a"; then V_PAMETI=1; else V_PAMETI=0; fi
      continue
    fi
    case "$seg" in *memory*) ;; *) [ "$V_PAMETI" = 1 ] || continue ;; esac
    for cil in $(printf '%s' "$seg" | grep -oE ">[>|]?[[:space:]]*[\"']?[^[:space:]\"'|;&<>]+" | sed -E "s/^>[>|]?[[:space:]]*[\"']?//"); do
      memory_cil "$cil" && return 0
    done
    case "$w" in
      tee|touch|install|truncate|cp|mv|ln|rsync|mkdir|rm)
        for a in $(file_args "$seg"); do memory_cil "$a" && return 0; done ;;
      dd) for a in $(printf '%s' "$seg" | grep -oE 'of=[^[:space:]]+' | sed 's/^of=//'); do memory_cil "$a" && return 0; done ;;
      sed|perl)
        if printf '%s' "$seg" | grep -Eq '(^|[[:space:]])-[A-Za-z]*i'; then
          for a in $(file_args "$seg"); do memory_cil "$a" && return 0; done
        fi ;;
    esac
  done < <(segmenty "$1")
  return 1
}
# Obrázek nad IMG_MAX se nečte celý do kontextu: snímky obrazovky se srovnávají skriptem (rozměry, hash, compare)
# a obrázek se čte jen při neshodě, zmenšený na nejvýš 1 000 px.
IMG_MAX="${DEV_PIPELINE_IMAGE_MAX_BYTES:-409600}"
is_image_path() { case "${1##*.}" in jpg|jpeg|png|webp|gif|JPG|JPEG|PNG|WEBP|GIF|Jpg|Jpeg|Png) return 0 ;; esac; return 1; }
big_image() {
  local p; p=$(abspath "$1")
  [ -f "$p" ] || return 1
  is_image_path "$p" || return 1
  IMG_BYTES=$(wc -c < "$p" | tr -d ' ')
  [ "$IMG_BYTES" -gt "$IMG_MAX" ]
}
IMG_BYTES=0
image_reason() {
  printf 'Obrázek %s má %s kB. Celé velké obrázky se nečtou: snímky porovnej skriptem (rozměry, hash, compare z ImageMagick, když je) a obrázek čti jen při neshodě nebo když kritérium žádá vizuální posouzení; před čtením ho zmenši na nejvýš 1 000 px (sips -Z 1000 na macOS, magick jinde) a čti náhled.' "$1" "$((IMG_BYTES / 1024))"
}

# Kam subagent zapíše: předfiltr bez podprocesů, rozbor příkazu dělá guard_zapis.py (týž lexer jako guard tajemství).
ZAPIS_PRD=0
case "${typ0:-}" in dev-pipeline:prd|dev-pipeline:prd-check) ZAPIS_PRD=1 ;; esac
RE_CD='(^|[;&|({]|'"$NL"')[[:space:]]*cd[[:space:]]+("[^"]*"|'"'[^']*'"'|[^[:space:];&|)]+)'
# Příkaz s `cd`, u kterého nejde bez rozboru říct, že složka existuje.
cd_nejiste() {
  local r=$1 d
  case "$r" in *"cd "*[\;"$NL"]*) ;; *) return 1 ;; esac
  while [[ $r =~ $RE_CD ]]; do
    d=${BASH_REMATCH[2]}; r=${r#*"${BASH_REMATCH[0]}"}
    d=${d#[\"\']}; d=${d%[\"\']}
    case "$d" in *'$'*|*'`'*) return 0 ;; esac
    [ -d "$(abspath "$d")" ] || return 0
  done
  return 1
}
sub_zapis() {
  local r=$1 v
  r=${r//2>&1/}; r=${r//>\/dev\/null/}; r=${r//> \/dev\/null/}
  case "$r" in
    *">"*|*"tee "*|*"touch "*|*"mkdir "*|*"cp "*|*"mv "*|*"ln "*|*"install "*|*"rsync "*|*"ditto "*|*" -"[ip]*|*"of="*|*"open("*|*"writeFile"*|*"appendFile"*|*".write_"*) ;;
    *) return 0 ;;
  esac
  [ "$ZAPIS_PRD" = 1 ] || cd_nejiste "$1" || return 0
  v=$(printf '%s' "$input" | CLAUDE_PROJECT_DIR="$proj" python3 -I "$plugin_root/hooks/guard_zapis.py" 2>/dev/null)
  [ -n "$v" ] && deny "$v"
  return 0
}
# Nástroje Write a Edit agenta PRD: tytéž cesty jako POVOLENE v guard_zapis.py.
prd_write_ok() {
  local p; p=$(abspath "$1")
  case "$p" in
    */../*) return 1 ;;
    "$proj"/docs/.vyhled/*|"$proj"/docs/prd/*|"$proj"/docs/e2e/*|"$proj"/docs/reviews/*|"$proj"/docs/vize-spory.md) return 0 ;;
    "$proj"/*) return 1 ;;
  esac
  return 0
}
PRD_WRITE="Agent PRD píše v projektu jen do docs/.vyhled/, docs/prd/, docs/e2e/, docs/reviews/ a docs/vize-spory.md. Vedle něj se staví jiný řez a jeho kontrola i nasazení chtějí strom beze změny; pomocný soubor patří do scratchpadu."

# Zsh příznaky expanze ${(f)x}, ${(s: :)x}, ${(z)x}, ${(P)x}: parser Claude Code je nepřečte a příkaz pošle člověku i pod
# --dangerously-skip-permissions. V běhu dialog hned zamítne dialog-v-behu.sh, jenže tutéž událost dostanou i cizí hooky (Orca
# kvůli ní ukáže „Needs you“), proto se příkaz zamítá už tady, než dialog vznikne. Z 58 dialogů devíti dnů běhů jich 50 vyvolal tenhle
# tvar a skoro žádný příkaz s ním neprošel; rm s proměnnou (291 průchodů, 4 dialogy) ani ostatní tvary spolehlivé nejsou a zůstávají
# na dialogu. Tvar za závorkou (jméno, uvozovka, $) odliší příznak od ${(výraz)} v šabloně JavaScriptu. Text v jednoduchých uvozovkách,
# v komentáři a v těle heredocu se nesoudí: tam patří skript, který se spustí ze souboru. Rozbor běží jen nad příkazem s „${(“.
ZSH_PRIZNAK='Zsh příznak expanze v příkazu (${(f)…}, ${(s: :)…}, ${(z)…}, ${(P)…}) pošle Claude Code člověku ke schválení a v běhu ho nikdo nepotvrdí. Akce se NEPROVEDLA. Přepiš příkaz a spusť ho znovu: rozdělení na slova ${=x} (parser ho přečte), řádky while IFS= read -r, nepřímou proměnnou přes asociativní pole nebo přímé jméno; složitější postup zapiš jako skript do scratchpadu a spusť zsh <soubor>.'
zsh_priznak() {
  case "$1" in *'${('*) ;; *) return 1 ;; esac
  printf '%s' "$1" | awk 'BEGIN { RS = "\001"; sq = "\047"; nal = 1 } {
    # zásobník vnoření: d = dvojité uvozovky, p = závorka ($( … ) i podshell); heredoc, komentář a jednoduché uvozovky platí i v "$( … )"
    s = $0; n = length(s); v = 0; k = 0
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1)
      if (c == "\\") { i++; continue }
      if (substr(s, i, 3) == "${(" && match(substr(s, i, 80), /^\$\{\([^(){}\n]*\)["$A-Za-z_@]/)) { nal = 0; exit }
      if (substr(s, i, 2) == "$(") { z[++v] = "p"; i++; continue }
      if (c == "\"") { if (v && z[v] == "d") v--; else z[++v] = "d"; continue }
      if (v && z[v] == "d") continue
      if (c == "(") { z[++v] = "p"; continue }
      if (c == ")") { if (v) v--; continue }
      if (c == sq) {
        ansi = (i > 1 && substr(s, i - 1, 1) == "$")
        while (++i <= n) { c = substr(s, i, 1); if (ansi && c == "\\") i++; else if (c == sq) break }
        continue
      }
      if (c == "#" && (i == 1 || substr(s, i - 1, 1) ~ /[ \t\n;&|(]/)) { while (i < n && substr(s, i + 1, 1) != "\n") i++; continue }
      if (c == "<" && substr(s, i, 3) == "<<<") { i += 2; continue }
      if (c == "<" && match(substr(s, i, 120), /^<<-?[ \t]*["\\\047]?[A-Za-z_][A-Za-z0-9_]*/)) {
        d = substr(s, i, RLENGTH); i += RLENGTH - 1; sub(/^<<-?[ \t]*["\\\047]?/, "", d); hd[++k] = d
        if (substr(s, i + 1, 1) ~ /["\047]/) i++
        continue
      }
      if (c == "\n" && k) {
        for (j = 1; j <= k; j++) while (i < n) {
          p = index(substr(s, i + 1), "\n"); r = p ? substr(s, i + 1, p - 1) : substr(s, i + 1); i = p ? i + p : n
          gsub(/^[ \t]+|[ \t]+$/, "", r); if (r == hd[j]) break
        }
        k = 0
      }
    }
  } END { exit nal }'
}

case "$tool" in
  Write|Edit|MultiEdit|NotebookEdit)
    fp=$(j '.tool_input.file_path // .tool_input.notebook_path'); [ -n "$fp" ] && is_verify_marker_path "$fp" && deny "$VERIFY_MARK"
    [ -n "$fp" ] && is_review_script "$fp" && deny "$REVIEW_SKRIPT (soubor: $fp)"
    [ -n "$fp" ] && is_memory_path "$fp" && deny "$PAMET (soubor: $fp)" ;;
  Bash)
    [ -n "$cmd" ] && zsh_priznak "$cmd" && deny "$ZSH_PRIZNAK"
    [ -n "$cmd" ] && bash_writes_verify_marker "$cmd" && deny "$VERIFY_MARK"
    [ -n "$cmd" ] && bash_writes_review_script "$(strip_data_heredocs "$cmd")" && deny "$REVIEW_SKRIPT"
    [ -n "$cmd" ] && bash_writes_memory "$cmd" && deny "$PAMET" ;;
esac

if [ -z "$agent_id" ]; then
  case "$tool" in
    AskUserQuestion)
      deny "Běh vize je autonomní, uživatele se během něj neptáš. Rozhodni podle vize a plánu. Změna cesty k cíli: zapiš důvod do tabulky plánu a pokračuj. Předpoklad: zapiš do docs/vize-spory.md a pokračuj. Důvod ze zavřeného seznamu zastavení: zapiš do handoffu „stav běhu: zastaveno: <důvod>“ a napiš uživateli zprávu." ;;
    Read)
      fp=$(j '.tool_input.file_path'); [ -n "$fp" ] && ! orch_read_ok "$fp" && deny "$ORCH_READ (soubor: $fp)" ;;
    Grep|Glob)
      p=$(j '.tool_input.path'); [ -z "$p" ] && p="$cwd"
      orch_read_ok "$p" || deny "$ORCH_READ (hledání v: $p)" ;;
    Bash)
      [ -n "$cmd" ] && orch_bash "$(strip_data_heredocs "$cmd")" ;;
    Write|Edit|MultiEdit|NotebookEdit)
      fp=$(j '.tool_input.file_path // .tool_input.notebook_path'); [ -n "$fp" ] && ! orch_write_ok "$fp" && deny "$ORCH_EDIT (soubor: $fp)" ;;
  esac
else
  case "$tool" in
    Read) sub_read ;;
    Bash) [ -n "$cmd" ] && sub_zapis "$cmd" && sub_bash "$cmd" ;;
    Write|Edit|MultiEdit|NotebookEdit)
      if [ "$ZAPIS_PRD" = 1 ]; then
        fp=$(j '.tool_input.file_path // .tool_input.notebook_path'); [ -n "$fp" ] && ! prd_write_ok "$fp" && deny "$PRD_WRITE (soubor: $fp)"
      fi ;;
  esac
fi
exit 0
