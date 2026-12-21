#!/usr/bin/env python3
"""dev-pipeline: jména klíčů ze souboru s tajemstvím, bez hodnot.

  nazvy-klicu.py <soubor>…

Agent, který potřebuje vědět, jak se proměnná nebo pole jmenuje, soubor nesmí číst (hooks/guard-tajemstvi.sh). Skript vypíše:
  KLIC=hodnota    jména před rovnítkem (jen když tak vypadá každý neprázdný řádek mimo komentáře a žádné jméno nevypadá jako údaj)
  JSON            cesty klíčů s typem hodnoty; klíče, které vypadají jako údaj (e-mail, ID relace, dlouhý řetězec), nahradí <klíč>
  jiný tvar       jen počet řádků: řádky bez jmen (účty, hesla) by jménem polí vypsaly i hodnoty
Kódy: 0 vypsáno, 2 soubor nejde přečíst nebo chybí argument.
"""
import json
import os
import re
import sys

JMENO = re.compile(r"^(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)=")


def jako_udaj(jmeno):
    """Slovo, které vypadá jako hodnota, ne jako jméno: klíč v base64 zakončený „=“, ID relace, tajemství TOTP."""
    if len(jmeno) < 16 or ("_" in jmeno and jmeno == jmeno.upper()):
        return False
    return len(re.findall(r"[0-9]", jmeno)) >= 2 or bool(re.match(r"^[0-9a-f]+$", jmeno)) or (len(jmeno) >= 24 and "_" not in jmeno and jmeno not in (jmeno.lower(), jmeno.upper()))


def klice_json(v, cesta=""):
    if isinstance(v, dict):
        ven = []
        for k, h in v.items():
            jmeno = k if re.match(r"^[A-Za-z_][A-Za-z0-9_-]{0,39}$", k) and not jako_udaj(k) else "<klíč>"
            ven += klice_json(h, "%s.%s" % (cesta, jmeno) if cesta else jmeno)
        return ven or ["%s: {}" % cesta]
    if isinstance(v, list):
        return (klice_json(v[0], cesta + "[]") if v else ["%s: []" % cesta])
    return ["%s: %s" % (cesta or "(hodnota)", {str: "text", bool: "ano/ne", type(None): "null"}.get(type(v), "číslo"))]


def vypis(cesta):
    with open(os.path.expanduser(cesta), encoding="utf-8", errors="replace") as f:
        text = f.read()
    try:
        data = json.loads(text)
    except ValueError:
        data = None
    if isinstance(data, (dict, list)):
        return list(dict.fromkeys(klice_json(data)))
    radky = [r.strip() for r in text.splitlines() if r.strip() and not r.strip().startswith("#")]
    jmena = [m.group(1) for m in (JMENO.match(r) for r in radky) if m]
    if radky and len(jmena) == len(radky) and not any(jako_udaj(j) for j in jmena):
        return list(dict.fromkeys(jmena))
    return ["(tvar bez jmen klíčů, řádků: %d; přihlášení dá jen nástroj projektu)" % len(radky)]


def main():
    if len(sys.argv) < 2:
        print("použití: nazvy-klicu.py <soubor>…", file=sys.stderr)
        return 2
    kod = 0
    for c in sys.argv[1:]:
        try:
            radky = vypis(c)
        except OSError as e:
            print("nazvy-klicu: %s: %s" % (c, e.strerror), file=sys.stderr)
            kod = 2
            continue
        if len(sys.argv) > 2:
            print("# %s" % c)
        print("\n".join(radky))
    return kod


if __name__ == "__main__":
    sys.exit(main())
