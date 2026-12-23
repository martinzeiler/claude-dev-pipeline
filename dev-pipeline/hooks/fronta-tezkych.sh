#!/usr/bin/env bash
# dev-pipeline fronta těžkých příkazů (PreToolUse, matcher Bash).
#
# Aktivní JEN pro subagenta (vstup s agent_id) session, jejíž session_id nese docs/.orchestrator-run, nebo některé
# z předchozích session běhu (historie_session markeru: agent rozběhnutý před převzetím po /login); jinak exit 0 bez výstupu.
# Těžký příkaz (suita testů, typecheck, cílené testy, instalace, build, git commit s pre-commit branou) přepíše přes updatedInput
# na obal, který nejdřív čeká na místo v rozpočtu stroje (scripts/tezky.py, váha podle tabulky v TRIDENI); lehký projde beze
# změny. Vitest v obalu dostane strop forků: cílený příkaz vždy, plná suita taky a běží na pozadí, protože s čekáním ve frontě
# a se stropem forků by se do desetiminutového limitu Bash nástroje nevešla. Proč: souběžné části řezu si dělí 8 jader a 16 GB, myšlení agentů běží na serverech a stroj zatěžují jen místní
# příkazy (bez fronty se stroj přehřívá). Přepis přes updatedInput funguje u subagenta i agenta Workflow. Obal běží ve stejném shellu jako původní příkaz, $$ je PID toho shellu; když ho zabije
# timeout, místo uvolní tezky.py sám podle mrtvého PID.
# Celá kontrola projektu (stálé pole běhu kontrola v docs/.run-args.json, např. node scripts/provoz/nasad.mjs kontrola) je
# plná suita: drží celý rozpočet a běží na pozadí, ale bez stropu forků. Proč: strop chrání stroj před souběhem, a když
# suita drží celý rozpočet, nic dalšího neběží; se stropem 2 trvala suita CK Go2 12 až 15 minut, bez něj celá kontrola 8.
# E2E verifikátor těžké příkazy nesmí vůbec: ověřuje běžící aplikaci, kritéria nad kódem změřila brána.
# Těžký příkaz s „&“ (běh na pozadí) zamítne s návodem: obal by místo uvolnil s koncem shellu a proces by běžel mimo frontu.
# Fail-open: cokoli nejednoznačného projde beze změny.
set -uo pipefail

input=$(cat)
proj="${CLAUDE_PROJECT_DIR:-}"
[ -n "$proj" ] || proj=$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)
marker="$proj/docs/.orchestrator-run"
[ -n "$proj" ] && [ -f "$marker" ] || exit 0
IFS=$'\037' read -r sid msid aid typ <<EOF
$(printf '%s' "$input" | jq -r --slurpfile m "$marker" '. as $i | [.session_id, (($m[0] // {}) as $mm | ($i.session_id // "") as $s | if ($i.agent_id // "") != "" and $s != "" and (((($mm.historie_session // []) | map(.id)) + [$mm.predchozi_session // empty]) | index($s)) != null then $s else ($mm.session_id? // "") end), .agent_id, .agent_type] | map(. // "" | tostring) | join("\u001f")' 2>/dev/null)
EOF
[ -n "${aid:-}" ] && [ -n "${sid:-}" ] && [ "$sid" = "${msid:-}" ] || exit 0
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null)
[ -n "$cmd" ] || exit 0
# Už obalený příkaz (agent zopakoval obal z výstupu, nebo hook běží dvakrát) se znovu neobaluje.
case "$cmd" in *tezky.py*) exit 0 ;; esac

# Třídění po segmentech (&&, ||, ;, |, řádky) bez těl heredoců a bez přesměrování. Výstup „váha zákaz suita plna pozadí volna“: váha je
# nejvyšší váha segmentu, zákaz = 1, když by příkaz E2E verifikátor nesměl (cokoli těžkého kromě git commit, nebo git worktree
# add), suita = 1 u váhy 4 mimo git commit, plna = 1 u suity přes skript projektu nebo turbo (holý vitest bez cesty jede v popředí),
# volna = 1 u příkazu z pole kontrola (bez stropu forků).
#   Váha odpovídá změřené spotřebě jader a paměti (tsc 1,5 až 2 jádra a 2 až 4 GB, depcruise 1 jádro).
#   4  celá kontrola projektu (pole kontrola, pnpm|npm|yarn check); suita testů: pnpm test, pnpm -r test, pnpm --filter X test, turbo test, npm test, yarn test, vitest bez cesty; git commit
#   3  typecheck nebo lint celého repa: pnpm typecheck, pnpm -r typecheck, turbo (mimo test a build), pnpm verify:arch
#   2  instalace (pnpm install|i|add, npm ci|install), build (pnpm build, turbo build, vite|next|astro build, tsc -b),
#      typecheck jednoho balíčku (tsc -p|--noEmit, pnpm --filter X typecheck, pnpm -C dir typecheck),
#      vitest nad adresářem (argument je cesta bez .test./.spec.), víc testových souborů (*.test.*),
#      mutační smyčka (python3 …/mut*.py; uvnitř pouští testy, zvenku je hook nevidí), audit přes tsx (tsx …audit…)
#   1  jeden testový soubor, depcruise
# Předpona gtimeout|timeout N příkaz se přeskakuje jako sudo nebo env: bez toho šel příkaz mimo frontu.
read -r -d '' TRIDENI <<'AWK'
function zapis(v, commit) { if (v > vaha) vaha = v; if (v > 0 && !commit) zakaz = 1; if (v == 4 && !commit) suita = 1 }
function testy(i,   j, t, soubor, adr) {
  soubor = 0; adr = 0
  for (j = i; j <= n; j++) { t = tok[j]; if (t ~ /^-/) continue
    if (t ~ /\.(test|spec)\./) soubor++; else if (t ~ /\//) adr = 1 }
  return adr ? 2 : (soubor == 1 ? 1 : (soubor ? 2 : 4))
}
function nastroj(w, i,   j) {
  if (w == "vitest" || w == "jest") { if (tok[i] == "run") i++; return testy(i) }
  if (w == "turbo") {
    # Dlouho běžící úlohy (dev server, watch) by držely místo ve frontě, dokud žije jejich shell: frontou nejdou.
    for (j = i; j <= n; j++) if (tok[j] ~ /^(dev|start|serve|preview|watch)(:|$)/) return 0
    for (j = i; j <= n; j++) if (tok[j] == "test" || tok[j] ~ /^test:/) { plna = 1; return 4 }
    for (j = i; j <= n; j++) if (tok[j] == "build" || tok[j] ~ /^build:/) return 2
    return 3
  }
  if (w == "tsc") { for (j = i; j <= n; j++) if (tok[j] == "-w" || tok[j] == "--watch") return 0; return 2 }
  if (w == "depcruise") return 1
  if (w == "tsx") { for (j = i; j <= n; j++) if (tok[j] ~ /audit/) return 2; return 0 }
  if (w ~ /^python[0-9.]*$/) { for (j = i; j <= n; j++) if (tok[j] ~ /(^|\/)mut[^\/]*\.py["']?$/) return 2; return 0 }
  if ((w == "vite" || w == "next" || w == "astro") && tok[i] == "build") return 2
  return 0
}
function skript(s, i, filtr,   v) {
  if (s == "test" || s == "t" || s ~ /^test:/) { v = testy(i); if (v == 4) plna = 1; return v }
  if (s == "typecheck" || s ~ /^typecheck:/ || s == "lint" || s ~ /^lint:/) return filtr ? 2 : 3
  if (s == "verify:arch") return 3
  if (s == "check") { plna = 1; return 4 }
  if (s == "build" || s ~ /^build:/) return 2
  return nastroj(s, i)
}
function holy(t) { gsub(/["']/, "", t); sub(/^(\.\/)+/, "", t); return t }
function stejne(a, b) { a = holy(a); b = holy(b); return a == b || (a ~ /^\// && b ~ /\// && b !~ /^\// && length(a) > length(b) && substr(a, length(a) - length(b)) == "/" b) }
function jmeno(w) { sub(/.*\//, "", w); sub(/@.*/, "", w); return w }
function segment(seg,   raw, m, k, t, i, j, w, filtr) {
  m = split(seg, raw, " "); n = 0; split("", tok)
  for (k = 1; k <= m; k++) {
    t = raw[k]
    if (t ~ /^[0-9]*(<|>|&>)/) { if (t ~ /^[0-9]*(<|>>?|&>>?)$/) k++; continue }
    gsub(/^[({!]+|[)};]+$/, "", t)
    if (t != "" && t != "&") tok[++n] = t
  }
  # Režim --watch běží, dokud ho někdo nezabije: místo ve frontě by držel trvale (suita brány by ho pak nikdy nedostala).
  for (j = 1; j <= n; j++) if (tok[j] ~ /^--watch(=|$)/) return
  i = 1
  while (i <= n) {
    if (tok[i] ~ /^(sudo|env|time|nice|nohup|command|exec|do|then|else|if|while|until)$/ || tok[i] ~ /^[A-Za-z_][A-Za-z0-9_]*=/) { i++; continue }
    if (tok[i] ~ /^g?timeout$/) {
      i++
      while (i <= n && tok[i] ~ /^-/) i += (tok[i] == "-k" || tok[i] == "-s") ? 2 : 1
      i++   # délka limitu
      continue
    }
    break
  }
  if (i > n) return
  # Celá kontrola projektu: příkaz segmentu začíná slovy z pole kontrola (bez předpony proměnných; ./ a absolutní cesta je totéž).
  if (kn > 0 && n - i + 1 >= kn) {
    for (j = 1; j <= kn; j++) if (!stejne(tok[i + j - 1], ktok[j])) break
    if (j > kn) { zapis(4, 0); plna = 1; volna = 1; return }
  }
  w = jmeno(tok[i])
  if (w == "git") {
    j = i + 1
    while (j <= n && tok[j] ~ /^-/) j += (tok[j] == "-C" || tok[j] == "-c") ? 2 : 1
    if (tok[j] == "commit") zapis(4, 1)
    else if (tok[j] == "worktree" && tok[j + 1] == "add") zakaz = 1
    return
  }
  if (w == "npx" || w == "bunx") {
    j = i + 1; while (j <= n && tok[j] ~ /^-/) j++
    if (j <= n) zapis(nastroj(jmeno(tok[j]), j + 1), 0)
    return
  }
  if (w == "pnpm" || w == "npm" || w == "yarn" || w == "bun") {
    filtr = 0; j = i + 1
    while (j <= n) {
      t = tok[j]
      if (t == "--filter" || t == "-F" || t == "-C" || t == "--dir" || t == "--prefix" || t == "--workspace") { filtr = 1; j += 2; continue }
      if (t ~ /^--(filter|dir|prefix|workspace)=/) { filtr = 1; j++; continue }
      if (t ~ /^-/ || t == "run" || t == "run-script") { j++; continue }
      break
    }
    if (j > n) { if (w == "yarn") zapis(2, 0); return }
    t = tok[j]
    if (t == "exec" || t == "dlx" || t == "x") {
      j++; while (j <= n && tok[j] ~ /^-/) j++
      if (j <= n) zapis(nastroj(jmeno(tok[j]), j + 1), 0)
      return
    }
    if (t == "install" || t == "i" || t == "add" || t == "ci") { zapis(2, 0); return }
    zapis(skript(t, j + 1, filtr), 0)
    return
  }
  zapis(nastroj(w, i + 1), 0)
}
# Běh na pozadí: „&“ mimo uvozovky a těla heredoců, které není &&, |&, přesměrování (2>&1, >&2, <&3) ani &> / &>>.
# Řetězce se odstraňují přes celý příkaz, takže uvozovky přes víc řádků (git commit -m "…") se počítají správně.
function na_pozadi(t) {
  gsub(/\\./, "", t); gsub(/"[^"]*"/, "", t); gsub(/'[^']*'/, "", t)
  gsub(/&&|\|&|[0-9]*[<>]&[0-9-]*|&>>?/, "", t)
  return index(t, "&") > 0 ? 1 : 0
}
BEGIN { vaha = 0; zakaz = 0; suita = 0; plna = 0; volna = 0; konec = ""; vse = ""; kn = 0
  kv = split(ENVIRON["DP_KONTROLA"], kslova, " ")
  for (k = 1; k <= kv; k++) if (kn > 0 || (kslova[k] != "env" && kslova[k] !~ /^[A-Za-z_][A-Za-z0-9_]*=/)) ktok[++kn] = kslova[k] }
{
  if (konec != "") { r = $0; gsub(/^[ \t]+|[ \t]+$/, "", r); if (r == konec) konec = ""; next }
  vse = vse "\n" $0
  h = $0; gsub(/<<</, "", h)
  if (match(h, /<<-?[ \t]*['"]?[A-Za-z_][A-Za-z0-9_]*/)) { konec = substr(h, RSTART, RLENGTH); sub(/^<<-?[ \t]*['"]?/, "", konec) }
  radek = $0; gsub(/&&|\|\||[;|]/, "\n", radek)
  pocet = split(radek, segs, "\n")
  for (s = 1; s <= pocet; s++) segment(segs[s])
}
END { print vaha, zakaz, suita, plna, na_pozadi(vse), volna }
AWK
# Pole kontrola: grep napřed, jq stojí při každém Bash ~10 ms.
kontrola=""
ra="$proj/docs/.run-args.json"
[ -f "$ra" ] && grep -q '"kontrola"' "$ra" 2>/dev/null && kontrola=$(jq -r '.kontrola // "" | if type == "string" then . else "" end' "$ra" 2>/dev/null)
read -r vaha zakaz suita plna pozadi volna <<EOF
$(printf '%s\n' "$cmd" | DP_KONTROLA="$kontrola" awk "$TRIDENI" 2>/dev/null)
EOF

case "${typ:-}" in
  dev-pipeline:e2e-verifier|e2e-verifier)
    if [ "${zakaz:-0}" = 1 ]; then
      jq -cn --arg r "E2E ověřuje běžící aplikaci, ne kód: worktree, instalace, testy ani typecheck nespouštíš. Kritéria nad kódem (značka [měřidlo]) změřila brána nad odevzdávaným stromem, výsledek je v reportu brány ze zadání; měřidlo nad starší revizí jen přes git objekty (git show <rev>:<soubor>, git grep <vzor> <rev>)." \
        '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
      exit 0
    fi ;;
esac
case "${vaha:-0}" in ''|*[!0-9]*|0) exit 0 ;; esac
# Těžký příkaz s „&“: obal by místo uvolnil s koncem shellu, zatímco proces na pozadí dál běží mimo frontu.
if [ "${pozadi:-0}" = 1 ]; then
  jq -cn --arg r "Těžký příkaz (testy, typecheck, build, instalace, commit) nespouštěj s „&“: proces na pozadí uteče frontě těžkých příkazů, ta mu uvolní místo hned po konci shellu a stroj pak nese dva těžké běhy najednou. Spusť ho bez „&“; plnou suitu přesune na pozadí fronta sama, dočkej se jí podle Společných pravidel a kód čti z výstupu té úlohy. Server nebo jiný dlouhý proces spusť zvlášť přes run_in_background." \
    '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
  exit 0
fi
command -v python3 >/dev/null 2>&1 || exit 0

# Strop forků vitestu (nativní proměnná vitestu): DEV_PIPELINE_TEZKY_FORKY pro cílené příkazy, DEV_PIPELINE_TEZKY_FORKY_SUITA pro
# suitu (0 = bez stropu); příkaz z pole kontrola strop nemá; git commit strop nedostane, jeho pre-commit by jinak s pomalejší suitou narazil na limit Bash nástroje.
# Obal nastaví obě jména: Vitest 3 čte jen VITEST_MAX_FORKS, Vitest 4 jen VITEST_MAX_WORKERS (druhé jméno ta verze ignoruje).
forky=${DEV_PIPELINE_TEZKY_FORKY:-2}
case "$forky" in ''|*[!0-9]*|0) forky=2 ;; esac
forky_suita=${DEV_PIPELINE_TEZKY_FORKY_SUITA:-2}
case "$forky_suita" in ''|*[!0-9]*) forky_suita=2 ;; esac
# Kontrola projektu drží celý rozpočet, i když ho DEV_PIPELINE_TEZKY_ROZPOCET zvedne nad 4: tezky.py váhu srazí na rozpočet.
[ "${volna:-0}" = 1 ] && { forky_suita=0; vaha=99; }

# Obal: vezmi čeká na místo (kód 75 po vypršení, pak se příkaz nespustí), vrat uvolní místo i po chybě příkazu;
# návratový kód je kód původního příkazu. Popis pro co-dela: prvních 80 znaků příkazu, jednoduché uvozovky nahrazené.
tezky="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/scripts/tezky.py"
read -r -d '' OBAL <<'JQ'
.tool_input as $ti
| ($ti.command | split("\n") | join(" ") | split("'") | join("\"") | .[0:80]) as $popis
| ([($ti.timeout // 120000), 600000] | max) as $to
# Čekání ve frontě se počítá do timeoutu příkazu: v popředí zbude na samotný běh aspoň 420 s (commit s branou), u váhy pod 4 aspoň 300 s.
# Na pozadí limit nástroje neplatí: 30 minut, protože jedna kontrola jiného běhu na témž stroji trvá déle než výchozích 5.
| ($ti.run_in_background == true or $pl == 1) as $pozadi
| (if $pozadi then " --max-cekani 1800" else " --max-cekani \([(($to / 1000) - (if $v < 4 then 300 else 420 end)), 60] | max | floor)" end) as $mc
| (if $v < 4 then "export VITEST_MAX_FORKS=\($f) VITEST_MAX_WORKERS=\($f)\n" elif $su == 1 and $fs > 0 then "export VITEST_MAX_FORKS=\($fs) VITEST_MAX_WORKERS=\($fs)\n" else "" end) as $strop
| "python3 '\($py)' vezmi --vaha \($v) --pid $$ --popis '\($popis)'\($mc) && {\n\($strop)\($ti.command)\n}; __dp_rc=$?; python3 '\($py)' vrat --pid $$; (exit $__dp_rc)" as $obal
| {hookSpecificOutput:{hookEventName:"PreToolUse", permissionDecision:"allow",
   updatedInput:($ti + {command:$obal, timeout:$to} + (if $pozadi then {run_in_background:true} else {} end))}}
JQ
printf '%s' "$input" | jq -c --arg py "$tezky" --argjson v "$vaha" --argjson su "${suita:-0}" --argjson pl "${plna:-0}" --argjson f "$forky" --argjson fs "$forky_suita" "$OBAL" 2>/dev/null
exit 0
