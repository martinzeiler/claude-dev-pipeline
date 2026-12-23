#!/usr/bin/env python3
"""Odhad délky běhu: jediné místo s konstantami a výpočtem.

vize-check.py z něj před během vypíše řádek `odhad délky běhu: …`, dalkove.py při každém zápisu stavu pole odhad ve
stav.json, aby čtenář mimo session věděl, kdy běh nejspíš skončí:
  {"do": "slot"|"konec", "rezu_zbyva": N, "hodin_od": H, "hodin_do": H, "hotovo_od": ISO|null, "hotovo_do": ISO|null,
   "zaklad": "plan"|"tempo", "kdy": ISO}
do: slot = hotové finále a výsledek na zkušebním slotu, bez kola připomínek a povýšení; konec = konec běhu projektu bez slotu.
Je to hrubý rozsah, ne slib: 0,5 až 1,2násobek zbylých řezů plus 0,7 až 2,5násobek finální fáze, v celých hodinách; čtyři
změřené běhy se do něj vešly. Stání na limitu, na slotu a na majiteli v něm není. Před prvním hotovým řezem platí plán, potom
tempo: zbylé řezy se násobí poměrem skutečné a odhadnuté doby hotových (0,4 až 2). Rozdělaný krok se zkracuje o čas, který už
běží, nejvýš o tři čtvrtiny.

Podklady: tabulka plánu v docs/handoff.md (které řezy zbývají), odhad řádků z Plánu řezů vize, začátek běhu z markeru a časy
souborů docs/.vysledek-stavba-NN.json. Bez tabulky plánu (údržbový běh) a po závěrečné zprávě odhad není.

Ručně: odhad.py <cwd>   vypíše objekt odhadu, nebo null
"""
import json
import os
import re
import sys
import time

# Konstanty v desetinách hodiny. Řez: pevná část (skill vize, bod 11) a hodina na 1 000 řádků odhadu (bod 14); běh
# whatsapp-v-nastaveni: odhad 2,3 h, naměřeno 2 h 46 min. Finální fáze plné cesty: review nad diffem, bezpečnost, E2E
# kolečka, validátor, závěr a jeden mini-řez z nálezů.
PEVNA_CAST_REZU = 15              # 1,5 h na každý řádek plánu
RADKU_NA_DESETINU = 100           # 1 h na 1 000 řádků odhadu
FINALE_LEHKA = 5                  # 0,5 h; s bezpečnostním čtením ~1 h, to se z vize nepozná
FINALE_PLNA = 20                  # 2 h
MINI_REZ = 15                     # 1,5 h, plná cesta počítá jeden

ROZSAH_REZU = (0.5, 1.2)
ROZSAH_FINALE = (0.7, 2.5)
MEZE_TEMPA = (0.4, 2.0)
STROP_ODPRACOVANEHO = 0.75
CAS = "%Y-%m-%dT%H:%M:%SZ"
VYPUSTENY = re.compile(r"vypu[šs]t|zru[šs]en|slou[čc]en|follow-ups", re.I)


def rezy_desetin(odhady):
    """Desetiny hodiny na řezy s odhady řádků (None = jen pevná část); půlky zaokrouhluje nahoru."""
    cisla = [o or 0 for o in odhady]
    return (PEVNA_CAST_REZU * RADKU_NA_DESETINU * len(cisla) + sum(cisla) + RADKU_NA_DESETINU // 2) // RADKU_NA_DESETINU


def finale_desetin(lehka, mini_rez=True):
    return FINALE_LEHKA if lehka else FINALE_PLNA + (MINI_REZ if mini_rez else 0)


def hodiny(desetiny):
    return f"{desetiny // 10},{desetiny % 10}"


def odhad_delky(odhady, cesta):
    """Řádek vize-check.py: odhad délky běhu z odhadů řádků plánu a cesty."""
    rezy, finale = rezy_desetin(odhady), finale_desetin(cesta == "lehká")
    prvni = f"~{hodiny(rezy_desetin(odhady[:1]))} h" if odhady else "nezjištěno (plán nemá řádek)"
    return (f"odhad délky běhu: řezy ~{hodiny(rezy)} h + finální fáze ~{hodiny(finale)} h (cesta {cesta}) = ~{hodiny(rezy + finale)} h; "
            f"do prvního nasazení {prvni}; bez čekání na čas a stání na limitu")


def odhad_radku(text):
    """Počet řádků z buňky odhadu („~1,2 k“, „800 ř.“), nebo None."""
    t = re.sub("[\u00a0\u202f\u2009]", " ", text).lower()
    t = re.sub(r"[~≈]|cca|ř\.|řádků|radku", " ", t)
    m = re.search(r"(\d+(?:[.,]\d+)?)\s*k\b", t)
    if m:
        return round(float(m.group(1).replace(",", ".")) * 1000)
    m = re.search(r"\d[\d ]*", t)
    if m and m.group(0).replace(" ", ""):
        return int(m.group(0).replace(" ", ""))
    return None


def rozsah(rezy, finale):
    """(hodin od, hodin do) z hodin zbylých řezů a finále; celé hodiny směrem ven, horní mez aspoň jedna."""
    od = ROZSAH_REZU[0] * rezy + ROZSAH_FINALE[0] * finale
    do = ROZSAH_REZU[1] * rezy + ROZSAH_FINALE[1] * finale
    return int(od), max(1, -int(-do // 1))


def precti(cesta):
    try:
        with open(cesta, encoding="utf-8") as f:
            return f.read()
    except (OSError, ValueError):
        return ""


def klic_rezu(cislo):
    m = re.fullmatch(r"0*(\d+)([a-z]?)", cislo.strip())
    return f"{int(m.group(1)):02d}{m.group(2)}" if m else None


def tabulka_planu(text):
    """[(klíč řezu, {hlavička: buňka})] z první tabulky se sloupcem „#“."""
    hlavicka, radky = None, []
    for r in text.splitlines():
        if not r.lstrip().startswith("|"):
            if radky:
                break
            hlavicka = None
            continue
        b = [c.strip() for c in re.split(r"(?<!\\)\|", r.strip())[1:]]
        if hlavicka is None:
            hlavicka = [c.lower() for c in b] if b[0] == "#" else []
        elif hlavicka and klic_rezu(b[0]):
            radky.append((klic_rezu(b[0]), dict(zip(hlavicka, b))))
    return radky


def bunka(radek, slovo):
    return next((v for k, v in radek.items() if slovo in k), "")


def epocha(cas):
    try:
        import calendar
        return calendar.timegm(time.strptime(cas, CAS))
    except (TypeError, ValueError):
        return None


def odhad_behu(cwd, marker, ted, stoji=False):
    """Pole odhad běhu ve složce cwd, nebo None. marker je obsah docs/.orchestrator-run, ted čas ISO v UTC; stojící běh čas
    konce nemá. Se závěrečnou zprávou je finále hotové (kolo připomínek, srovnání s hlavní větví) a zbývají jen nedodělané
    řezy; bez nich odhad není."""
    handoff = precti(os.path.join(cwd, "docs", "handoff.md"))
    plan = tabulka_planu(handoff)
    nyni = epocha(ted)
    if not plan or nyni is None:
        return None
    ve_vizi = {k: odhad_radku(bunka(r, "odhad")) for k, r in tabulka_planu(precti(os.path.join(cwd, str(marker.get("vize") or ""))))}
    hotove = [k for k, r in plan if re.match(r"hotov", bunka(r, "stav"), re.I)]
    zbyva = [k for k, r in plan if k not in hotove and not VYPUSTENY.search(bunka(r, "stav"))]
    finale_hotove = os.path.exists(os.path.join(cwd, "docs", "zaverecna-zprava.md"))
    if not zbyva and finale_hotove:
        return None
    lehka = bool(re.search(r"^cesta:\s*lehk", handoff, re.M | re.I))
    mini_rez = not any(re.search(r"mini-?[řr]ez", bunka(r, "název"), re.I) for _, r in plan)
    finale = 0 if finale_hotove else finale_desetin(lehka, mini_rez) / 10

    zacatek, konce = epocha(marker.get("started")), []
    for k in hotove:
        try:
            konce.append(os.path.getmtime(os.path.join(cwd, "docs", f".vysledek-stavba-{k}.json")))
        except OSError:
            pass
    zaklad, tempo = "plan", 1.0
    if konce and zacatek and max(konce) > zacatek:
        zaklad = "tempo"
        pomer = (max(konce) - zacatek) / 3600 / (rezy_desetin([ve_vizi.get(k) for k in hotove]) / 10)
        tempo = min(MEZE_TEMPA[1], max(MEZE_TEMPA[0], pomer))
    od = max(konce + [zacatek or nyni])
    bezi = max(0.0, (nyni - od) / 3600)
    rezy = tempo * rezy_desetin([ve_vizi.get(k) for k in zbyva]) / 10
    if zbyva:
        rezy -= min(bezi, STROP_ODPRACOVANEHO * tempo * rezy_desetin([ve_vizi.get(zbyva[0])]) / 10)
    else:
        finale -= min(bezi, STROP_ODPRACOVANEHO * finale)
    hodin_od, hodin_do = rozsah(rezy, finale)
    try:
        args = json.loads(precti(os.path.join(cwd, "docs", ".run-args.json")) or "{}")
        slot = isinstance(args.get("slot"), dict) and bool(args["slot"].get("tabulka"))
    except (AttributeError, ValueError):
        slot = False
    konec = lambda h: None if stoji else time.strftime(CAS, time.gmtime(nyni + 3600 * h))
    return {"do": "slot" if slot else "konec", "rezu_zbyva": len(zbyva), "hodin_od": hodin_od, "hodin_do": hodin_do,
            "hotovo_od": konec(hodin_od), "hotovo_do": konec(hodin_do), "zaklad": zaklad, "kdy": ted}


def main(argv):
    if len(argv) != 1 or argv[0].startswith("-"):
        print(__doc__.strip(), file=sys.stderr)
        return 0 if argv in (["-h"], ["--help"]) else 2
    try:
        marker = json.loads(precti(os.path.join(argv[0], "docs", ".orchestrator-run")) or "{}")
    except ValueError:
        marker = {}
    print(json.dumps(odhad_behu(argv[0], marker, time.strftime(CAS, time.gmtime())), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
