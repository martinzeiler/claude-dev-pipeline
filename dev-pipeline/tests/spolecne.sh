# Společný začátek testovacích sad (načítá se přes source hned za `set -…`).
# Proměnné session, ze které se testy pouštějí, výsledek nemění. S ORCA_TERMINAL_HANDLE by hook StopFailure zakládal skutečné
# terminály Orcy s hlídačem limitu; testy samospouštění si proměnnou nastaví samy a orca mají jako stub.
unset CLAUDE_CONFIG_DIR ORCA_TERMINAL_HANDLE ${!DEV_PIPELINE_@}
# grep -q skončí s první shodou a zavře rouru; pod zátěží pak `printf … | grep -q` s pipefail vrátí chybu zápisu a test ohlásí pád, i když
# text sedí. Tady grep dočte vstup celý a jen nic nevypíše. Hooky a skripty pod testem funkci nedostanou (neexportuje se).
grep() {
  local x a=() ticho=0 konec=0
  for x in "$@"; do
    if [ "$konec" = 0 ]; then
      case "$x" in
        --) konec=1 ;;
        --*) ;;
        -*q*) ticho=1; x=${x//q/}; [ "$x" = - ] && continue ;;
      esac
    fi
    a+=("$x")
  done
  if [ "$ticho" = 1 ]; then command grep "${a[@]}" > /dev/null; else command grep "${a[@]}"; fi
}
