#!/usr/bin/env bash
# Repo pluginu nenese soubor, který vynechává jeho vlastní .gitignore (zkompilovaný Python): git add -f ho přidá bez varování.
# Výjimka jsou rozbory docs/analyza*, ty se přidávají schválně. Mimo git (nainstalovaná kopie) není co měřit.
# Spusť: bash dev-pipeline/tests/skripty/repo.sh
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../spolecne.sh"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); plugin=$(cd "$here/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/repo-test.XXXXXX"); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); }; ko() { fail=$((fail+1)); echo "FAIL $*"; }
vynechane() { git -C "$1" ls-files -c -i --exclude-per-directory=.gitignore | grep -v '^docs/analyza'; }

koren=$(git -C "$plugin" rev-parse --show-toplevel 2>/dev/null)
if [ -z "$koren" ] || [ ! -f "$koren/dev-pipeline/.claude-plugin/plugin.json" ]; then echo 'repo: mimo git, není co měřit'; exit 0; fi
nalez=$(vynechane "$koren"); [ -z "$nalez" ] && ok || ko "v gitu je soubor z .gitignore (git rm --cached): $nalez"
# kontrola sama: soubor přidaný přes -f najde, rozbor nechá být
git init -q "$tmp/r"; cp "$koren/.gitignore" "$tmp/r/"; mkdir -p "$tmp/r/a/__pycache__" "$tmp/r/docs/analyza-x"; touch "$tmp/r/a/b.py" "$tmp/r/a/__pycache__/b.pyc" "$tmp/r/docs/analyza-x/s.md"
git -C "$tmp/r" add -A -f; [ "$(vynechane "$tmp/r")" = a/__pycache__/b.pyc ] && ok || ko "vynechane: $(vynechane "$tmp/r")"

echo "repo: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
