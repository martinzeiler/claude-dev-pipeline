#!/usr/bin/env bash
# dev-pipeline: kontrola instalace na tomto stroji. Nic nemění, jen hlásí. Spusť: bash setup/check.sh
# Návratový kód 0 = vše nutné je na místě; 1 = něco nutného chybí (řádky FAIL).
set -uo pipefail
ok=0; warn=0; fail=0
OK()   { printf 'OK    %s\n' "$1"; ok=$((ok+1)); }
WARN() { printf 'WARN  %s\n' "$1"; warn=$((warn+1)); }
FAIL() { printf 'FAIL  %s\n' "$1"; fail=$((fail+1)); }
have() { command -v "$1" >/dev/null 2>&1; }
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
settings="$HOME/.claude/settings.json"
claude_json="$HOME/.claude.json"

echo "== nástroje"
for t in claude git node uv; do
  if have "$t"; then OK "$t: $($t --version 2>&1 | head -1)"; else FAIL "$t chybí"; fi
done
# jq a python3 potřebují hooky pluginu: bez jq guardy, hlídač kontextu i fronta všechno propustí (fail-open),
# bez python3 fronta těžkých příkazů (scripts/tezky.py) nic neobalí. python3 z macOS bez Command Line Tools jen vyzve k instalaci.
if have jq && jq -n '"{" | fromjson? // 1' >/dev/null 2>&1; then OK "jq: $(jq --version 2>&1 | head -1)"
else FAIL "jq chybí nebo nefunguje (brew install jq): hooky pluginu ho potřebují, bez něj guardy i hlídač kontextu všechno propustí"; fi
if have python3 && python3 -c 'import fcntl, json' >/dev/null 2>&1; then OK "python3: $(python3 --version 2>&1 | head -1)"
else FAIL "python3 chybí nebo nefunguje (xcode-select --install): bez něj fronta těžkých příkazů (scripts/tezky.py) nic neobalí"; fi
have rg && OK "rg: $(rg --version 2>&1 | head -1)" || WARN "rg není systémová binárka; agentům v Bash nástroji Claude Code podstrkuje vlastní ripgrep funkcí rg, takže běh to nepotřebuje (brew install ripgrep jen pro tvůj terminál)"
have gh && OK "gh: $(gh --version | head -1)" || WARN "gh chybí (jen pro práci s GitHubem, pipeline ho nepotřebuje)"
have orca && OK "orca" || WARN "orca chybí (jen pro hlídač limitu účtu scripts/limit-watcher.sh: bez ní session na další účet nepřepne)"
have tmux && OK "tmux" || WARN "tmux chybí (jen pro starší ovladač hlídače limitu mimo Orcu, --terminal tmux:<session>)"
if have claude; then
  v=$(claude --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)
  # Pod 2.1.281 čeká dotaz Claude Code na mazání kritické cesty (rm $S/*) i v bypassPermissions bez časového limitu:
  # v běhu bez-dluhu (2.1.280) na něm stál celý běh 40 minut. Od 2.1.281 ho po 2 min sám zamítne.
  if [ -n "$v" ] && [ "$(printf '%s\n2.1.281\n' "$v" | sort -V | head -1)" = "2.1.281" ]; then OK "Claude Code $v ≥ 2.1.281 (autoContinueAtUsageLimit, statusLine.refreshInterval, dotaz na mazání s limitem 2 min)"
  else WARN "Claude Code ${v:-?} < 2.1.281: dotaz na mazání (rm s nechráněnou proměnnou) čeká v bypassPermissions bez časového limitu a zastaví běh; aktualizuj (claude update)"; fi
  claude --help 2>/dev/null | grep -q -- '--autocompact' && OK "claude --autocompact k dispozici (orchestrátor spouštěj s --autocompact 400k)" || WARN "claude --autocompact není v --help; použij /autocompact 400k v session"
fi

echo "== Serena"
if have serena; then OK "serena: $(serena --version 2>&1 | head -1)"; else FAIL "serena chybí (uv tool install serena-agent)"; fi
have serena-hooks && OK "serena-hooks" || FAIL "serena-hooks chybí (je součást balíku serena-agent; zkontroluj PATH na ~/.local/bin)"
if [ -f "$claude_json" ] && jq -e '.mcpServers.serena' "$claude_json" >/dev/null 2>&1; then
  args=$(jq -r '.mcpServers.serena.args | join(" ")' "$claude_json")
  case "$args" in *"--project-from-cwd"*) OK "MCP server serena (user scope): $args" ;; *) WARN "MCP server serena je registrovaný, ale bez --project-from-cwd: $args" ;; esac
else FAIL "MCP server serena není v ~/.claude.json (claude mcp add --scope user serena -- \$HOME/.local/bin/serena start-mcp-server --context claude-code --project-from-cwd)"; fi
if [ -f "$settings" ]; then
  for h in "activate" "auto-approve" "cleanup"; do
    jq -r '.hooks // {} | .. | .command? // empty' "$settings" | grep -q "serena-hooks $h" && OK "hook serena-hooks $h" || WARN "hook serena-hooks $h chybí v settings.json (setup/settings.snippet.json)"
  done
fi
[ -f "$HOME/.claude/CLAUDE.md" ] && grep -q 'mcp__serena__' "$HOME/.claude/CLAUDE.md" && OK "~/.claude/CLAUDE.md má sekci o Sereně" || WARN "~/.claude/CLAUDE.md nemá sekci o Sereně (setup/CLAUDE.global.md)"
serena_cfg="$HOME/.serena/serena_config.yml"
if [ ! -f "$serena_cfg" ]; then WARN "~/.serena/serena_config.yml zatím není (vznikne při prvním startu Sereny); pak v něm nastav web_dashboard_open_on_launch: false"
elif grep -qiE '^web_dashboard_open_on_launch:[[:space:]]*false' "$serena_cfg"; then OK "Serena neotevírá dashboard při startu"
else WARN "Serena otevře s každou session dashboard v prohlížeči (web_dashboard_open_on_launch: false v ~/.serena/serena_config.yml)"; fi
[ -n "${MCP_TIMEOUT:-}" ] && OK "MCP_TIMEOUT=$MCP_TIMEOUT" || WARN "MCP_TIMEOUT není nastaven (export MCP_TIMEOUT=60000 v profilu shellu; start language serveru u velkého repa trvá)"

echo "== Claude Code nastavení"
if [ -f "$settings" ]; then
  jq -e '.extraKnownMarketplaces["claude-dev-pipeline"]' "$settings" >/dev/null 2>&1 && OK "marketplace claude-dev-pipeline: $(jq -r '.extraKnownMarketplaces["claude-dev-pipeline"].source.path' "$settings")" || FAIL "marketplace claude-dev-pipeline chybí v settings.json"
  [ "$(jq -r '.enabledPlugins["dev-pipeline@claude-dev-pipeline"]' "$settings")" = "true" ] && OK "plugin dev-pipeline zapnutý" || FAIL "plugin dev-pipeline není zapnutý (claude plugin install dev-pipeline@claude-dev-pipeline)"
  [ "$(jq -r '.autoContinueAtUsageLimit' "$settings")" = "true" ] && OK "autoContinueAtUsageLimit: true" || FAIL "autoContinueAtUsageLimit není true (Workflow po usage limitu nepokračuje)"
  # Orchestrátor se stropuje přepínačem claude --autocompact 400k (jen ta session): compact kolem 370 k proběhl v běhu bez
  # ztráty, stav je na disku; subagenty běhu předá nástupci hlídač kontextu dřív. Horní klíč autoCompactWindow a klíče per
  # model (modelSettings.<model>, kam je ukládá /autocompact v session) se vypisují zvlášť: klíč per model stropuje
  # i ruční sessions na tom modelu, proto je to jen informace, ne doporučení.
  acw=$(jq -r '.autoCompactWindow // empty' "$settings")
  [ -n "$acw" ] && OK "autoCompactWindow (horní klíč, všechny sessions): $acw" || OK "autoCompactWindow bez horního klíče (orchestrátor spouštěj s claude --autocompact 400k; setup běhu to kontroluje)"
  while IFS= read -r m; do
    [ -n "$m" ] && WARN "modelSettings.${m%% *}.autoCompactWindow: ${m#* } (z /autocompact v session; stropuje i ruční sessions na tom modelu, orchestrátorovi stačí přepínač claude --autocompact 400k)"
  done < <(jq -r '(.modelSettings // {}) | to_entries[] | select(.value.autoCompactWindow? != null) | "\(.key) \(.value.autoCompactWindow)"' "$settings" 2>/dev/null)
  # allowWrite vždy: sandbox může zapínat i projekt (.claude/settings.local.json), user settings pak sandbox.enabled nemají
  # a zápis orchestrátora do feedback souboru přesto selže.
  if jq -e '.sandbox.filesystem.allowWrite // [] | index("~/dev-pipeline-feedback.md")' "$settings" >/dev/null 2>&1; then OK "sandbox: ~/dev-pipeline-feedback.md v allowWrite"
  else WARN "~/dev-pipeline-feedback.md není v sandbox.filesystem.allowWrite (sandbox může zapnout i projekt; orchestrátor pak nezapíše nálezy o pipeline, setup běhu to ohlásí)"; fi
  [ "$(jq -r '.enabledPlugins["context7@claude-plugins-official"]' "$settings")" = "true" ] && OK "plugin context7 zapnutý" || WARN "plugin context7 není zapnutý (implement agent bez aktuální dokumentace knihoven)"
  [ "$(jq -r '.enabledPlugins["claude-security@claude-plugins-official"]' "$settings")" = "true" ] && OK "plugin claude-security zapnutý (sken jen na vyžádání)" || WARN "plugin claude-security není zapnutý (volitelný)"
  if jq -e '.statusLine' "$settings" >/dev/null 2>&1; then
    ri=$(jq -r '.statusLine.refreshInterval // empty' "$settings")
    [ -n "$ri" ] && OK "statusLine s refreshInterval $ri s" || WARN "statusLine bez refreshInterval: segment agentů se v tiché session nepřekreslí"
  else WARN "statusLine není nastavená (volitelné: setup/statusline.sh)"; fi
  [ -f "$HOME/.claude/statusline.sh" ] && grep -q 'co-dela.sh' "$HOME/.claude/statusline.sh" && OK "~/.claude/statusline.sh volá co-dela.sh --status" || WARN "~/.claude/statusline.sh nevolá co-dela.sh (volitelné)"
else FAIL "$settings neexistuje"; fi
# Strop souběhu agentů jednoho Workflow: Claude Code pouští najednou nejvýš min(16, jádra − 2) agentů, zbytek čeká ve frontě
# (review a thermo po částech mají 9–17 agentů). Proměnná ho přepíše; agenti myslí na serverech, těžké příkazy řadí fronta pluginu.
jadra=$(sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || echo "?")
wfmax=${CLAUDE_CODE_WORKFLOW_MAX_CONCURRENT_AGENTS:-}
case "$jadra" in ''|*[!0-9]*) vychozi="jádra − 2" ;; *) vychozi=$(( jadra - 2 < 2 ? 2 : (jadra - 2 > 16 ? 16 : jadra - 2) )) ;; esac
case "$wfmax" in
  '') WARN "CLAUDE_CODE_WORKFLOW_MAX_CONCURRENT_AGENTS není nastavená: Workflow pustí najednou nejvýš $vychozi agentů (jádra − 2, strop 16), zbytek review a částí čeká ve frontě (export CLAUDE_CODE_WORKFLOW_MAX_CONCURRENT_AGENTS=8 v profilu shellu)" ;;
  *[!0-9]*) WARN "CLAUDE_CODE_WORKFLOW_MAX_CONCURRENT_AGENTS=$wfmax není číslo" ;;
  *) if [ "$wfmax" -ge 8 ]; then OK "CLAUDE_CODE_WORKFLOW_MAX_CONCURRENT_AGENTS=$wfmax (strop souběhu agentů jednoho Workflow)"
     else WARN "CLAUDE_CODE_WORKFLOW_MAX_CONCURRENT_AGENTS=$wfmax: pod 8 čeká review a thermo po částech ve frontě (doporučeno 8)"; fi ;;
esac
case "${ANTHROPIC_SMALL_FAST_MODEL:-}" in
  claude-sonnet-*) OK "ANTHROPIC_SMALL_FAST_MODEL=$ANTHROPIC_SMALL_FAST_MODEL (pevná verze, zkratku proměnná nebere: po vydání nového Sonnetu přepiš)" ;;
  *) WARN "ANTHROPIC_SMALL_FAST_MODEL není claude-sonnet-* (pomocné úlohy pojedou na výchozím malém modelu)" ;;
esac

echo "== plugin"
inst=$(ls -d "$HOME/.claude/plugins/cache/claude-dev-pipeline/dev-pipeline/"*/ 2>/dev/null | sort -V | tail -1)
src=$(jq -r '.version' "$repo/dev-pipeline/.claude-plugin/plugin.json")
if [ -n "$inst" ]; then
  iv=$(jq -r '.version' "$inst/.claude-plugin/plugin.json" 2>/dev/null)
  [ "$iv" = "$src" ] && OK "nainstalovaná verze $iv = zdroj $src" || WARN "nainstalovaná verze $iv, zdroj má $src (claude plugin update dev-pipeline@claude-dev-pipeline)"
else FAIL "plugin není v cache (claude plugin install dev-pipeline@claude-dev-pipeline)"; fi
nx=0; for f in "$repo"/dev-pipeline/hooks/*.sh "$repo"/dev-pipeline/scripts/*.sh; do [ -x "$f" ] || { nx=$((nx+1)); }; done
[ "$nx" = 0 ] && OK "hooky a skripty pluginu jsou spustitelné" || FAIL "$nx skriptů pluginu není spustitelných (chmod +x dev-pipeline/hooks/*.sh dev-pipeline/scripts/*.sh)"

echo "== E2E"
if have agent-browser; then
  OK "agent-browser $(agent-browser --version 2>&1 | head -1)"
  agent-browser doctor >/dev/null 2>&1 && OK "agent-browser doctor: bez nálezu" || WARN "agent-browser doctor hlásí problém (agent-browser install; agent-browser doctor --fix)"
else WARN "agent-browser chybí (npm i -g agent-browser && agent-browser install); bez něj běží E2E jen jako doložení kritérií bez prohlížeče"; fi

echo
printf 'OK %d · WARN %d · FAIL %d\n' "$ok" "$warn" "$fail"
[ "$fail" = 0 ]
