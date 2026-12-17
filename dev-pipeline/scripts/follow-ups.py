#!/usr/bin/env python3
"""Přehled docs/follow-ups.md podle osudu a oblasti, aby nikdo nemusel číst celý soubor.

Použití:
  follow-ups.py <cwd> [--osud <osud>] [--oblast <text>] [--rez <NN|kolecko>] [--text <text>] [--od-commitu <hash> | --beh] [--json] [--soubor <cesta>]

Bez voleb: počty osud × oblast a seznam položek [rozhodnutí] (ty jediné potřebují majitele).
  --osud oprava      položky daného osudu seskupené podle oblasti a cesty (adresář první cesty v textu)
  --oblast <text>    jen oblasti, které text obsahují (bez ohledu na velikost písmen)
  --rez 5 | 05 | kolecko   jen položky daného řezu (ze značky, jinak z nadpisu sekce)
  --text <text>      jen položky, jejichž text za značkami řetězec obsahuje (bez ohledu na velikost písmen)
  --od-commitu <hash>  jen položky vzniklé od commitu (start_commit běhu z docs/.orchestrator-run): položka, kterou verze
                     souboru v commitu (git show <hash>:docs/follow-ups.md) mezi otevřenými položkami neměla. Porovnává
                     se celý text položky za značkami (i pokračovací řádky), ne čísla řádků: po sjednocení mezer a odrážky
                     a s archivními cestami docs/archive/<slug>/(e2e|prd)/… zpět v živém tvaru docs/(e2e|prd)/… (odkazy
                     přepisuje setup při archivaci; vzor nese scripts/odkazy-archivu.py). Stará položka, které archivace
                     přepsala odkaz, kterou formátovač přeformátoval, kterou někdo přesunul nebo jí dopsal osud, nová není;
                     stejný text dvakrát je nový jen tolikrát, kolikrát přibyl. Necommitnuté položky jsou nové a soubor,
                     který commit ještě neměl, je nový celý. Jde kombinovat s ostatními filtry. Číslo řezu se mezi vizemi
                     opakuje, commit ne. Neexistující hash nebo projekt bez gitu je kód 2.
  --beh              totéž co --od-commitu <start_commit z <cwd>/docs/.orchestrator-run>: položky vzniklé v běžícím běhu
                     (orchestrátor marker nečte, hash za něj vezme skript). Bez markeru nebo bez start_commit v něm kód 2;
                     spolu s --od-commitu je to chyba argumentů (kód 2).
  --json             strojový výstup pro agenty: {soubor, otevrene, uzavrene, pocty, polozky[]} (s --od-commitu a --beh i od_commitu)
  --soubor <cesta>   jiný soubor než <cwd>/docs/follow-ups.md

Tvar položky (TVAR-DOKUMENTU, sekce Follow-ups): „- [řez NN · <oblast>] [<osud>] text“, kolečko „[kolečko · <oblast>]“;
osud je rozhodnutí | oprava | nápad | obsah a smí stát i jako první značka („[oprava] [řez NN · oblast] …“) nebo sám
(„[oprava] text“: řez z nadpisu, oblast „?“). Položka bez osudu se vede jako „bez osudu“ (starší zápisy), řádek s ~~ je
uzavřená položka a do přehledu nejde. Odsazené řádky pod odrážkou patří k ní. Nadpisy „## Řez NN …“ dávají řez položkám
bez značky řezu.
"""
import importlib.util
import json
import os
import re
import subprocess
import sys
from collections import Counter

OSUDY = ("rozhodnutí", "oprava", "nápad", "obsah")
OSUD_ALIAS = {"rozhodnuti": "rozhodnutí", "rozhodnutí": "rozhodnutí", "oprava": "oprava", "napad": "nápad", "nápad": "nápad",
              "obsah": "obsah"}
BEZ_OSUDU = "bez osudu"
ODRAZKA = re.compile(r"^\s*[-*]\s+(.*)$")
NADPIS = re.compile(r"^#{2,4}\s+(.*)$")
ZNACKA = re.compile(r"^\[([^\]]*)\]\s*")
REZ = re.compile(r"řez\s*0*(\d+[a-z]?)", re.I)
KOLECKO = re.compile(r"kole[čc]k", re.I)
CESTA = re.compile(r"(?<![\w/])((?:[\w.@-]+/)+[\w.@-]+|[\w-]+\.(?:ts|tsx|js|mjs|cjs|py|astro|md|json|css|scss|sql|sh|yml|yaml|toml|html|vue|svelte))(?![\w/])")


def nn(x):
    s = str(x or "").strip()
    m = re.match(r"0*(\d+)([a-z]?)$", s)
    return (m.group(1).zfill(2) + m.group(2)) if m else s


def rozeber_znacku(znacka, rez_nadpisu):
    """[řez 03 · api] → (rez "03", oblast "api"); [E2E kosmetika řez 06] → ("06", "E2E kosmetika"); [kolečko · web] → ("kolecko", "web")."""
    rez = None
    kusy = [k.strip() for k in re.split(r"\s*[·|]\s*", znacka) if k.strip()]
    zbytek = []
    for k in kusy:
        m = REZ.search(k)
        if m and rez is None:
            rez = nn(m.group(1))
            z = REZ.sub("", k).strip(" -:")
            if z:
                zbytek.append(z)
        elif KOLECKO.search(k) and rez is None:
            rez = "kolecko"
            z = KOLECKO.sub("", k).strip(" -:oů")
            if z and not re.fullmatch(r"[a-zěščřžýáíéúů]{0,2}", z):
                zbytek.append(z)
        else:
            zbytek.append(k)
    oblast = zbytek[-1] if zbytek else "?"
    return rez or rez_nadpisu or "?", oblast


def polozky(text):
    """Seznam položek a počet uzavřených; položka = {radek, rez, oblast, osud, text, cesty}."""
    out, uzavrene = [], 0
    rez_nadpisu = None
    akt = None   # (radek, text, rez_nadpisu)

    def uzavri():
        nonlocal akt, uzavrene
        if akt is None:
            return
        radek, t, rn = akt
        akt = None
        t = " ".join(t.split())
        if "~~" in t:
            uzavrene += 1
            return
        # Osud je první NEBO druhá hranatá značka ([řez NN · oblast] [oprava] …, [oprava] [řez NN · oblast] …, holé
        # [oprava] text); značka, která není osud, nese řez a oblast. Osud se nikdy nevykazuje jako oblast.
        rez, oblast, osud, znacka_rezu = None, None, BEZ_OSUDU, False
        for _ in range(2):
            m = ZNACKA.match(t)
            if not m:
                break
            kand = m.group(1).strip().lower()
            if kand in OSUD_ALIAS:
                if osud != BEZ_OSUDU:
                    break
                osud = OSUD_ALIAS[kand]
            elif not znacka_rezu:
                rez, oblast = rozeber_znacku(m.group(1), rn)
                znacka_rezu = True
            else:
                break
            t = t[m.end():]
        if not znacka_rezu:
            rez, oblast = rn or "?", "?"
        out.append({"radek": radek, "rez": rez, "oblast": oblast, "osud": osud, "text": t.strip(),
                    "cesty": sorted(set(c for c in CESTA.findall(t) if "/" in c or "." in c))})

    for i, r in enumerate(text.splitlines(), 1):
        mh = NADPIS.match(r)
        if mh:
            uzavri()
            h = mh.group(1)
            m = REZ.search(h)
            rez_nadpisu = nn(m.group(1)) if m else ("kolecko" if KOLECKO.search(h) else None)
            continue
        mo = ODRAZKA.match(r)
        if mo and not r.startswith((" ", "\t")):
            uzavri()
            akt = (i, mo.group(1), rez_nadpisu)
            continue
        if akt is not None:
            if r.strip() == "":
                uzavri()
            elif r.startswith((" ", "\t")):
                akt = (akt[0], akt[1] + " " + r.strip(), akt[2])
            else:
                uzavri()
    uzavri()
    return out, uzavrene


class ChybaGitu(Exception):
    pass


def text_v_commitu(cwd, soubor, commit):
    """Obsah souboru v commitu (git show <commit>:<soubor>); None = soubor commit ještě neměl. ChybaGitu, když cwd není
    repozitář, commit neexistuje nebo git selže."""
    def git(*args, v=cwd):
        try:
            return subprocess.run(["git", "-C", v, "-c", "core.quotepath=off", *args], capture_output=True, timeout=120)
        except (OSError, subprocess.SubprocessError) as e:
            raise ChybaGitu(f"git nejde spustit ({e})")
    if git("rev-parse", "--git-dir").returncode != 0:
        raise ChybaGitu(f"{cwd} není git repozitář; položky běhu se určují proti verzi souboru v commitu")
    if git("rev-parse", "--verify", "--quiet", f"{commit}^{{commit}}").returncode != 0:
        raise ChybaGitu(f"commit {commit} v repozitáři {cwd} neexistuje (čeká se start_commit z docs/.orchestrator-run)")
    koren = git("rev-parse", "--show-toplevel").stdout.decode("utf-8", "replace").strip()
    rel = os.path.relpath(os.path.realpath(soubor), os.path.realpath(koren)) if koren else ""
    if not rel or rel.startswith(".."):
        raise ChybaGitu(f"{soubor} leží mimo repozitář {koren or cwd}")
    rel = rel.replace(os.sep, "/")
    # cesta od kořene repozitáře: projekt smí být jeho podadresář, proto git od kořene
    if git("cat-file", "-e", f"{commit}:{rel}", v=koren).returncode != 0:
        return None
    d = git("show", f"{commit}:{rel}", v=koren)
    if d.returncode != 0:
        raise ChybaGitu(f"git show {commit}:{rel} selhal: {d.stderr.decode('utf-8', 'replace').strip()[:200]}")
    return d.stdout.decode("utf-8", "replace")


def ziva_cesta():
    """Funkce ziva_cesta ze scripts/odkazy-archivu.py: archivní cesty v textu zpět v živém tvaru (opak přepisu setupu)."""
    cesta = os.path.join(os.path.dirname(os.path.abspath(__file__)), "odkazy-archivu.py")
    try:
        spec = importlib.util.spec_from_file_location("odkazy_archivu_pro_follow_ups", cesta)
        modul = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(modul)
        return modul.ziva_cesta
    except Exception as e:
        raise ChybaGitu(f"scripts/odkazy-archivu.py nejde načíst ({e}); bez vzoru archivních cest nejde poznat staré položky")


def vznikle_od(items, stary_text):
    """Položky, které verze souboru v commitu mezi otevřenými neměla. Klíč je celý text položky za značkami po sjednocení
    mezer (odrážku, odsazení a zalomení sjednotil už rozbor) a s archivními cestami v živém tvaru: stará položka přepsaná
    archivací, přeformátovaná, přesunutá nebo s dopsaným osudem tak nová není. Stejný text se páruje po kusech."""
    ziva = ziva_cesta()

    def klic(it):
        return " ".join(ziva(it["text"]).split())
    zbyva = Counter(klic(it) for it in polozky(stary_text)[0])
    nove = []
    for it in items:
        k = klic(it)
        if zbyva[k] > 0:
            zbyva[k] -= 1
        else:
            nove.append(it)
    return nove


def start_commit_behu(cwd):
    """start_commit z docs/.orchestrator-run (píše ho orchestrate-setup.sh); ChybaGitu s tím, co chybí."""
    marker = os.path.join(cwd, "docs", ".orchestrator-run")
    try:
        with open(marker, encoding="utf-8") as f:
            m = json.load(f)
    except OSError:
        raise ChybaGitu("chybí docs/.orchestrator-run (běh neběží nebo je uklizený); hash dej přes --od-commitu <hash>")
    except ValueError:
        raise ChybaGitu("docs/.orchestrator-run není čitelný JSON; hash dej přes --od-commitu <hash>")
    sc = str(m.get("start_commit") or "").strip() if isinstance(m, dict) else ""
    if not sc:
        raise ChybaGitu("docs/.orchestrator-run nenese start_commit (běh založil starší setup); "
                        "hash dej přes --od-commitu <hash>")
    return sc


def pocty(items):
    p = {}
    for it in items:
        p.setdefault(it["oblast"], {}).setdefault(it["osud"], 0)
        p[it["oblast"]][it["osud"]] += 1
    return p


def tabulka(p, celkem):
    sloupce = list(OSUDY) + [BEZ_OSUDU]
    sirka = max([len("oblast")] + [len(o) for o in p]) if p else len("oblast")
    radky = ["oblast".ljust(sirka) + "  " + "  ".join(s.rjust(10) for s in sloupce) + "  " + "celkem".rjust(7)]
    for o in sorted(p, key=lambda k: -sum(p[k].values())):
        radky.append(o.ljust(sirka) + "  " + "  ".join(str(p[o].get(s, 0) or "·").rjust(10) for s in sloupce)
                     + "  " + str(sum(p[o].values())).rjust(7))
    radky.append("celkem".ljust(sirka) + "  " + "  ".join(str(sum(x.get(s, 0) for x in p.values()) or "·").rjust(10) for s in sloupce)
                 + "  " + str(celkem).rjust(7))
    return "\n".join(radky)


def radek_polozky(it, s_oblasti=True):
    hlava = f"řez {it['rez']}" if it["rez"] not in ("kolecko", "?") else ("kolečko" if it["rez"] == "kolecko" else "?")
    return f"- {hlava}" + (f" · {it['oblast']}" if s_oblasti else "") + f": {it['text']} (ř. {it['radek']})"


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0
    cwd = os.path.abspath(argv[0])
    opt = {"osud": None, "oblast": None, "rez": None, "text": None, "json": False, "soubor": None, "od-commitu": None,
           "beh": False}
    i = 1
    while i < len(argv):
        a = argv[i]
        if a in ("--json", "--beh"):
            opt[a[2:]] = True
        elif a in ("--osud", "--oblast", "--rez", "--text", "--soubor", "--od-commitu") and i + 1 < len(argv):
            opt[a[2:]] = argv[i + 1]
            i += 1
        else:
            print(f"follow-ups: neznámý nebo neúplný argument {a}", file=sys.stderr)
            return 2
        i += 1
    if opt["beh"] and opt["od-commitu"] is not None:
        print("follow-ups: --beh a --od-commitu nejdou dohromady (--beh bere hash z docs/.orchestrator-run)", file=sys.stderr)
        return 2
    soubor = opt["soubor"] or os.path.join(cwd, "docs", "follow-ups.md")
    try:
        with open(soubor, encoding="utf-8") as f:
            text = f.read()
    except OSError as e:
        print(f"follow-ups: {soubor} nejde přečíst ({e})", file=sys.stderr)
        return 2
    items, uzavrene = polozky(text)
    od_commitu = (opt["od-commitu"] or "").strip()
    if opt["od-commitu"] is not None or opt["beh"]:
        volba = "--beh" if opt["beh"] else "--od-commitu"
        try:
            if opt["beh"]:
                od_commitu = start_commit_behu(cwd)
            elif not od_commitu:
                raise ChybaGitu("chybí hash commitu")
            stary_text = text_v_commitu(cwd, soubor, od_commitu)
            if stary_text is not None:
                items = vznikle_od(items, stary_text)
        except ChybaGitu as e:
            print(f"follow-ups: {volba}: {e}", file=sys.stderr)
            return 2
    if opt["osud"]:
        chci = OSUD_ALIAS.get(opt["osud"].strip().lower(), opt["osud"].strip().lower())
        if chci not in OSUDY and chci != BEZ_OSUDU:
            print(f"follow-ups: neznámý osud {opt['osud']} (rozhodnutí, oprava, nápad, obsah, bez osudu)", file=sys.stderr)
            return 2
        items = [it for it in items if it["osud"] == chci]
    if opt["oblast"]:
        hled = opt["oblast"].lower()
        items = [it for it in items if hled in it["oblast"].lower()]
    if opt["rez"]:
        r = "kolecko" if KOLECKO.search(opt["rez"]) else nn(opt["rez"])
        items = [it for it in items if it["rez"] == r]
    if opt["text"]:
        hled = opt["text"].lower()
        items = [it for it in items if hled in it["text"].lower()]
    p = pocty(items)
    rel = os.path.relpath(soubor, cwd) if soubor.startswith(cwd) else soubor

    if opt["json"]:
        out = {"soubor": rel, "otevrene": len(items), "uzavrene": uzavrene, "pocty": p, "polozky": items}
        if od_commitu:
            out["od_commitu"] = od_commitu
        print(json.dumps(out, ensure_ascii=False, indent=1))
        return 0

    print(f"follow-ups: {len(items)} otevřených položek, {uzavrene} uzavřených ({rel})"
          + (f"; jen položky přidané od commitu {od_commitu[:12]}" if od_commitu else ""))
    if not items:
        return 0
    if opt["osud"]:
        print()
        for oblast in sorted(p, key=lambda k: -sum(p[k].values())):
            sk = [it for it in items if it["oblast"] == oblast]
            print(f"## {oblast} ({len(sk)})")
            skupiny = {}
            for it in sk:
                klic = os.path.dirname(it["cesty"][0]) or it["cesty"][0] if it["cesty"] else "bez cesty"
                skupiny.setdefault(klic, []).append(it)
            for klic in sorted(skupiny, key=lambda k: (k == "bez cesty", k)):
                print(f"### {klic} ({len(skupiny[klic])})")
                for it in skupiny[klic]:
                    print(radek_polozky(it, s_oblasti=False))
            print()
        return 0
    print()
    print(tabulka(p, len(items)))
    rozh = [it for it in items if it["osud"] == "rozhodnutí"]
    print(f"\n[rozhodnutí] ({len(rozh)}):")
    for it in rozh:
        print(radek_polozky(it))
    bez = sum(1 for it in items if it["osud"] == BEZ_OSUDU)
    if bez:
        print(f"\n{bez} položek bez osudu (starší zápis bez značky): výběr přes --osud 'bez osudu' nebo --oblast.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
