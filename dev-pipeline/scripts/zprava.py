#!/usr/bin/env python3
"""Kostra závěrečné zprávy běhu (docs/zaverecna-zprava.md) z dokumentů běhu; orchestrátor doplní jen prózu.

Použití:
  zprava.py <cwd> --plugin-root <root> [--vystup docs/zaverecna-zprava.md] [--bez-cisel] [--prepsat-cisla] [--session <dir>]

Co skládá: hlavičku (vize, verze pluginu, od–do a délka, větev a cesta běhu z řádku „cesta:“ v docs/handoff.md; handoff
bez řádku je plná cesta), pevný blok Cílů se značkami a názvy do 5 slov z vize (C vždy,
ve tvaru „**C1** text“ i „**C1 Název.** text“; F a R, když je vize má; bez C varování), sekci Rozhodni (próza
orchestrátora a dotazník ze docs/vize-spory.md: každý otevřený záznam jako blok s účelem, navrženou odpovědí, řádkem
„Proti vizi“ a prázdným řádkem „Odpověď:“; nejdřív záznamy s „Proti vizi“ a s rozhodnutím, pak ostatní), sekci Měl bys
vědět (Změny plánu z handoffu a záznamy vize-spory s řádkem „**Měl bys vědět:**“), sekci Rozhodl orchestrátor (záznamy
s řádkem „**Uzavřel orchestrátor:**“, jeden řádek na záznam, spojené duplicity vynechá), tabulku řezů z docs/handoff.md
(řez, název, stav, pokusy z výsledků bloků, Dveře · Dosah ze zápisů nasazení docs/e2e/rez-NN-nasazeni*.md, poznámka),
čísla běhu z `co-dela.sh --zprava` (cena, délka, agenti, restarty, compacty orchestrátora, předávky, bloky, zamítnuté
dialogy), follow-ups podle osudu s [rozhodnutí] pro majitele vzniklými v běhu, starší počtem (scripts/follow-ups.py;
položky „rozhodne orchestrátor:“ jen počtem; na lehké cestě navíc položky vzniklé v běhu, `follow-ups.py --beh`, s větou, že
je vezme údržbový běh, a když marker běhu start_commit nenese, větu, že je oddělit nešlo) a seznam všech záznamů vize-spory.
Přechod z lehké cesty na plnou je záznam ve Změnách plánu handoffu, takže ho nese sekce Měl bys vědět.

Zveřejnění a slot (bez obojího se zpráva nemění): má-li vize řádky `**Zveřejnění<značka>:** za flag …`, stojí hned za Cíli
sekce Zveřejnění s řádkem na každou funkci za flagem (značka z řádku, u značky Cíle nebo oblasti F i její název, jméno flagu
a datum „zmizet do“; co řádek nenese, je „nezjištěno“) a s větou, že zveřejnění je přepnutí flagu v adminu, ne nasazení.
Řádky čte funkce zverejneni ze scripts/vize-check.py. Nese-li vize štítek `**Zveřejnění` a řádky nejde přečíst (vize-check.py
nejde načíst, štítek mimo tvar), stojí v sekci „nezjištěno (<důvod>)“ a na stderr jde varování: funkce za flagem se ze
zprávy neztratí beze slova. Existuje-li docs/.dalkove/slot.json (zkušební slot, který běh drží;
píše ho scripts/dalkove.py) a jeho větev je větev běhu, nese hlavička pod řádkem „vize: …“ řádek „nasazeno na slot <slot>
(<adresy>); na produkci jde zvláštním krokem povýšení, větev se v běhu do main neslučuje“.

Údržbový běh (řádek „cesta: údržba“ v handoffu): nadpis „údržbový běh <slug>“, Cíle z dokumentu údržby (marker.vize, jinak
docs/udrzba.md) v sekci Cíle údržby, místo tabulky řezů sekce Údržba s čísly vlny dluhu z docs/.vysledek-kolecko.json
(opraveno, odmítnuto, z toho bez testu, už vyřešeno; čitelnost) a se seznamem `jen_testem` (kritéria E2E mimo stálé Povolení,
která kolečko živě neměřilo); sekce Follow-ups nese navíc počet otevřených položek bez osudu. Pole, které soubor výsledku
nenese, je „nezjištěno“. Otevřený záznam = bez řádku
„**Rozhodnuto majitelem:**“ (starší tvar: „rozhodnuto majitelem“ v „Co by to rozhodlo“), „**Uzavřel orchestrátor:**“
i „**Měl bys vědět:**“.

Sekce pro orchestrátora (Stav Cílů, Rozhodni, Zastavení a obnovy) stojí mezi značkami
<!-- orchestrátor: <název> --> … <!-- /orchestrátor -->; při opakovaném běhu skript kostru přepíše a tyto sekce
i vyplněné odpovědi pod „Odpověď:“ zachová (sekce starého názvu ROZHODNUTÍ PRO TEBE přejde do Rozhodni). Když čísla
teď zjistit nejde (--bez-cisel, nebo co-dela.sh po úklidu běhu nic nevrátí), převezme hlavičku, Řezy a Čísla běhu
z minulé verze zprávy, pokud je měla; --prepsat-cisla je přepíše i tak. Nic nepočítá z hlavy: co nezjistí, napíše
„nezjištěno“.
  --bez-cisel      nevolá co-dela.sh (rychlý náhled kostry)
  --prepsat-cisla  nepřebírá čísla z minulé verze zprávy
  --session        adresář session orchestrátora pro co-dela.sh, když docs/.orchestrator-run už neexistuje
Návratové kódy: 0 zapsáno · 2 chybí vstup (cwd/docs, handoff).
"""
import importlib.util
import json
import os
import re
import subprocess
import sys
from datetime import datetime, timezone

ZNACKA_ORCH = re.compile(r"<!-- orchestrátor: (.*?) -->\n(.*?)<!-- /orchestrátor -->", re.S)
SEKCE_ORCH = [
    ("Stav Cílů", "(doplň: ke každému Cíli jedna věta se stavem; u Cíle s verdiktem měření 2–3 věty: jak se měřilo, co rozhodlo, "
                  "příklad a odkaz na sekci zdůvodnění; přeskočené nebo změněné části plánu s důvodem)"),
    ("Rozhodni", "(doplň: jen položky, které mění Cíl, Ne-cíl, Rozhodnutí, Povolení nebo mantinel vize, a právní či obsahové "
                 "věci, každá s doporučením; sem patří i návrh změny docs/produkt.md; otázky z dotazníku níže ani follow-upy "
                 "sem neopisuj; bez položek napiš „nic“)"),
    ("Zastavení a obnovy", "(doplň: každé zastavení s délkou stání a s tím, co obnova změnila; výpadek spojení jen jako informace; "
                           "bez zastavení napiš „žádné“)"),
]
STARE_NAZVY = {"ROZHODNUTÍ PRO TEBE": "Rozhodni"}
CESTA = re.compile(r"^cesta:\s*(lehká|plná|údržba)(?![\w-])\s*(.*)$", re.I)
CESTA_V_HLAVICCE = re.compile(r"\s·\scesta (?:lehká|plná|údržba)(?![\w-]).*$")


def nacti(cesta):
    try:
        with open(cesta, encoding="utf-8") as f:
            return f.read()
    except OSError:
        return ""


def nn(x):
    s = str(x or "").strip()
    m = re.match(r"0*(\d+)([a-z]?)$", s)
    return (m.group(1).zfill(2) + m.group(2)) if m else s


def slov(text, n=5):
    t = re.sub(r"[*`_]", "", " ".join(text.split()))
    kusy = t.split()
    out = " ".join(kusy[:n]).rstrip(" .,;:")
    return out + ("…" if len(kusy) > n else "")


def handoff(cwd):
    txt = nacti(os.path.join(cwd, "docs", "handoff.md"))
    h = {"slug": None, "vize": None, "branch": None, "start": None, "session": None, "cesta": None, "radky": []}
    if not txt:
        return h
    hlavicka, v_hlave = None, True
    for l in txt.splitlines():
        m = re.match(r"^#\s*(?:Běh vize|Údržbový běh)\s+(.+)$", l)
        if m:
            h["slug"] = m.group(1).strip()
        # Cesta běhu: řádek „cesta: lehká | plná | plná (od <datum>: <důvod>) | údržba“ pod „stav běhu:“, jen v hlavě handoffu
        if l.startswith("## "):
            v_hlave = False
        m = CESTA.match(l.strip()) if v_hlave and h["cesta"] is None else None
        if m:
            h["cesta"] = (m.group(1).lower() + " " + m.group(2).strip()).strip()
        for klic in ("vize", "branch", "start", "session"):
            m = re.search(r"(?:^|·)\s*" + klic + r":\s*([^·]+)", l)
            if m and h[klic] is None and not l.startswith("|"):
                h[klic] = m.group(1).strip()
        if l.startswith("|"):
            bunky = [c.strip() for c in l.strip().strip("|").split("|")]
            if hlavicka is None and bunky and bunky[0] in ("#", "č.", "řez"):
                hlavicka = [c.lower() for c in bunky]
            elif hlavicka is not None and bunky and re.fullmatch(r"\d+[a-z]?", bunky[0]):
                h["radky"].append(bunky)
    def sloupec(rx):
        if hlavicka:
            for i, c in enumerate(hlavicka):
                if re.search(rx, c):
                    return i
        return None
    i_nazev, i_stav, i_pozn = sloupec(r"n[áa]zev"), sloupec(r"stav"), sloupec(r"pozn|commit|e2e")
    if i_nazev is None:
        i_nazev = 1
    out = []
    for r in h["radky"]:
        out.append({"rez": nn(r[0]), "nazev": r[i_nazev] if i_nazev < len(r) else "",
                    "stav": r[i_stav] if i_stav is not None and i_stav < len(r) else "",
                    "pozn": r[i_pozn] if i_pozn is not None and i_pozn < len(r) else ""})
    h["radky"] = out
    return h


def cile(vize_txt):
    """[(značka, název do 5 slov)] pro C vždy, F (nadpisy nebo odrážky nejvyšší úrovně) a R, když je vize má."""
    out, videne = [], set()
    for l in vize_txt.splitlines():
        # odrážka „**C1** text“, nebo „**C1 Název.** text“ (název uvnitř tučného); „**F1.1 …**“ není F1
        for p in ("C", "F"):
            m = (re.match(r"^\s*[-*]\s*\*\*(" + p + r"\d+)\*\*\s*(.+)$", l)
                 or re.match(r"^\s*[-*]\s*\*\*(" + p + r"\d+)(?![.\d])[.:]?\s*([^*]+)\*\*\s*(.*)$", l)
                 or re.match(r"^#{2,5}\s*(" + p + r"\d+)\b(?!\.\d)[.:]?\s*(.*)$", l))
            if m:
                z = m.group(1)
                if z not in videne:
                    videne.add(z); out.append((z, slov(m.group(2) if m.group(2).strip() else (m.group(3) if m.lastindex >= 3 else ""))))
                break
        if m:
            continue
        m = re.match(r"^\s*[-*]\s*\*\*(R\d+)\b[.:]?\s*([^*]*)\*\*\s*(.*)$", l) or re.match(r"^\s*[-*]\s*\*\*(R\d+)\*\*\s*(.+)$", l)
        if m:
            z = m.group(1)
            text = m.group(2) if m.group(2).strip() else (m.group(3) if m.lastindex >= 3 else "")
            if z not in videne:
                videne.add(z); out.append((z, slov(text)))
    def klic(x):
        return ("CFR".index(x[0][0]), int(re.sub(r"\D", "", x[0]) or 0))
    return sorted(out, key=klic)


def dvere_dosah(cwd):
    """{NN: "jednosměrné · data"} z posledního řádku Dveře/Dosah posledního zápisu nasazení řezu."""
    out = {}
    e2e = os.path.join(cwd, "docs", "e2e")
    if not os.path.isdir(e2e):
        return out
    for f in sorted(os.listdir(e2e)):
        m = re.match(r"rez-(\d+[a-z]?)-nasazeni(?:-\d+)?\.md$", f)
        if not m:
            continue
        for l in nacti(os.path.join(e2e, f)).splitlines():
            mm = re.search(r"Dveře:\s*([^·|]+?)\s*[·|]\s*Dosah:\s*(\S+)", l)
            if mm:
                out[nn(m.group(1))] = f"{mm.group(1).strip()} · {mm.group(2).strip().rstrip('.,;')}"
    return out


def vize_spory(cwd):
    txt = nacti(os.path.join(cwd, "docs", "vize-spory.md"))
    zaznamy, akt = [], None
    for l in txt.splitlines():
        m = re.match(r"^##\s+(\S+)\s*\|\s*(.+?)\s*\|\s*(.+)$", l)
        if m:
            akt = {"datum": m.group(1), "rez": m.group(2).strip(), "agent": m.group(3).strip(), "pole": {}, "posledni": None}
            zaznamy.append(akt)
            continue
        if akt is None:
            continue
        mp = re.match(r"^\*\*([^*]+?):\*\*\s*(.*)$", l)
        if mp:
            akt["pole"][mp.group(1).strip().lower()] = mp.group(2).strip()
            akt["posledni"] = mp.group(1).strip().lower()
        elif l.strip() and akt["posledni"]:
            akt["pole"][akt["posledni"]] += " " + l.strip()
    for z in zaznamy:
        p = z["pole"]
        z["rozpor"] = p.get("rozpor nebo předpoklad", "")
        z["jak"] = p.get("jak jsem se zachoval", "")
        z["co"] = p.get("co by to rozhodlo", "")
        z["hledal"] = p.get("hledal jsem ve vizi", "")
        z["proti"] = p.get("proti vizi", "")
        z["rozhodnuto"] = p.get("rozhodnuto majitelem", "")
        z["uzavrel"] = p.get("uzavřel orchestrátor", "")
        z["vedet"] = p.get("měl bys vědět", "")
        # otevřená otázka = záznam bez řádku **Rozhodnuto majitelem:** (zapisuje orchestrátor citací; starší tvar
        # „rozhodnuto majitelem“ v Co by to rozhodlo platí jako druhá možnost), bez **Uzavřel orchestrátor:**
        # (uzavřel sám, i bezpředmětné a spojené duplicity) a bez **Měl bys vědět:** (informace, ne otázka)
        z["otazka"] = not (z["rozhodnuto"].strip() or re.search(r"rozhodnuto majitelem", z["co"], re.I)
                           or z["uzavrel"].strip() or z["vedet"].strip())
        zaklad = z["rozpor"] or z["vedet"]
        z["titul"] = slov(re.split(r"(?<=[.;:])\s", zaklad, 1)[0], 12) if zaklad else "(bez rozporu)"
    return zaznamy


def zmeny_planu(cwd):
    """Odrážky sekce „Změny plánu“ z docs/handoff.md (orchestrátor je píše s důvodem)."""
    out, uvnitr = [], False
    for l in nacti(os.path.join(cwd, "docs", "handoff.md")).splitlines():
        if l.startswith("## "):
            uvnitr = l[3:].strip().lower().startswith("změny plánu")
            continue
        if uvnitr and re.match(r"^\s*[-*]\s+\S", l):
            out.append(re.sub(r"^\s*[-*]\s+", "", l).strip())
    return out


def sekce_zpravy(txt):
    """{nadpis ## : text sekce bez nadpisu} a řádek hlavičky („vize: …“) ze stávající zprávy."""
    sekce, akt, buf, hlavicka = {}, None, [], None
    for l in txt.splitlines() + ["## konec"]:
        if l.startswith("## "):
            if akt is not None:
                sekce[akt] = "\n".join(buf).strip("\n")
            akt, buf = l[3:].strip(), []
            continue
        if akt is None and hlavicka is None and l.startswith("vize: `"):
            hlavicka = l
        if akt is not None:
            buf.append(l)
    return sekce, hlavicka


def cele(v):
    """Počet jako text; cokoli jiného než celé číslo je „nezjištěno“ (nic se nedopočítává z hlavy)."""
    return str(v) if isinstance(v, int) and not isinstance(v, bool) else "nezjištěno"


def sekce_udrzby(cwd):
    """Řádky sekce Údržba z docs/.vysledek-kolecko.json (závěr kolečka): čísla vlny dluhu a seznam jen_testem; None,
    když soubor chybí nebo nenese objekt."""
    try:
        with open(os.path.join(cwd, "docs", ".vysledek-kolecko.json"), encoding="utf-8") as f:
            v = json.load(f)
    except (OSError, ValueError):
        return None
    if not isinstance(v, dict):
        return None
    d = v.get("dluh") if isinstance(v.get("dluh"), dict) else {}

    def pocet(klic, seznam):
        # počet z objektu dluh, jinak délka plného seznamu, který závěr do souboru zapsal
        if isinstance(d.get(klic), int) and not isinstance(d.get(klic), bool):
            return d[klic]
        return len(v[seznam]) if seznam and isinstance(v.get(seznam), list) else None

    out = [f"- opravy dluhu: opraveno {cele(pocet('opraveno', 'dluh_opraveno'))}, odmítnuto {cele(pocet('odmitnuto', None))} "
           f"(z toho bez testu {cele(pocet('bez_testu', None))}), už vyřešeno dříve {cele(pocet('uz_vyreseno', 'dluh_uz_vyreseno'))}"]
    c = d.get("citelnost")
    if isinstance(c, dict):
        out.append(f"- čitelnost: opraveno {cele(c.get('opraveno'))} z {cele(c.get('polozek'))}, ve follow-ups zbývá {cele(c.get('zbyva'))}")
    jt = v.get("jen_testem")
    if not isinstance(jt, list):
        out.append("- jen testem: nezjištěno (docs/.vysledek-kolecko.json pole jen_testem nenese)")
    elif not jt:
        out.append("- jen testem: žádné kritérium (kolečko nevynechalo žádné živé měření)")
    else:
        out.append(f"- jen testem ({len(jt)}): kritéria E2E mimo stálé Povolení, kolečko je živě neměřilo")
        out.extend(f"  - {' '.join(str(x).split())}" for x in jt)
    return out


def vize_check():
    """scripts/vize-check.py jako modul: řádky Zveřejnění čte jen funkce zverejneni tam (stejně je ověřuje před commitem vize)."""
    cesta = os.path.join(os.path.dirname(os.path.abspath(__file__)), "vize-check.py")
    spec = importlib.util.spec_from_file_location("vize_check_pro_zpravu", cesta)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def sekce_zverejneni(vize_txt, nazvy):
    """Řádky sekce Zveřejnění (bez nadpisu) z řádků vize „za flag“: značka (s názvem, když je to značka z Cílů), jméno
    flagu a datum „zmizet do“. [] jen když vize štítek `**Zveřejnění` nenese nebo nese jen řádky „rovnou“. Co nejde
    přečíst (vize-check.py nejde načíst, štítek mimo tvar), je řádek „nezjištěno (<důvod>)“ a varování na stderr."""
    if "**zveřejnění" not in vize_txt.lower():
        return []
    try:
        radky = vize_check().zverejneni(vize_txt.splitlines())
    except Exception as e:
        duvod = " ".join(f"{type(e).__name__}: {e}".split())[:200]
        print(f"zprava: varování: řádky Zveřejnění vize nejde přečíst ({duvod}); sekce Zveřejnění nese nezjištěno", file=sys.stderr)
        return [f"- nezjištěno (řádky Zveřejnění vize nejde přečíst: {duvod})"]
    out, za_flagem = [], False
    for z in radky:
        if z["hodnota"] is None:
            print(f"zprava: varování: řádek Zveřejnění vize (ř. {z['radek']}) nejde přečíst", file=sys.stderr)
            out.append(f"- nezjištěno (ř. {z['radek']} vize: {(z['vady'] or ['řádek Zveřejnění nejde přečíst'])[0]})")
        elif z["hodnota"] == "za flag":
            hlava = ""
            if z["znacka"]:
                hlava = f"**{z['znacka']}**" + (f" ({nazvy[z['znacka']]})" if nazvy.get(z["znacka"]) else "") + ": "
            flag = f"`{z['flag']}`" if z["flag"] else "nezjištěno"
            out.append(f"- {hlava}flag {flag}, zmizet do {z['datum'] or 'nezjištěno'}")
            za_flagem = True
    if za_flagem:
        out += ["", "Zveřejnění je přepnutí flagu v adminu, ne nasazení."]
    return out


def radek_slotu(cwd, vetev):
    """Řádek hlavičky o zkušebním slotu z docs/.dalkove/slot.json ({slot, vetev, adresy}); None, když soubor chybí, nenese
    jméno slotu, nebo slot drží jiná větev než větev běhu (držení slotu je vázané na větev)."""
    try:
        with open(os.path.join(cwd, "docs", ".dalkove", "slot.json"), encoding="utf-8") as f:
            sl = json.load(f)
    except (OSError, ValueError):
        return None
    if not isinstance(sl, dict) or not isinstance(sl.get("slot"), str) or not sl["slot"].strip():
        return None
    if vetev and isinstance(sl.get("vetev"), str) and sl["vetev"].strip() and sl["vetev"].strip() != vetev.strip():
        return None
    adresy = sl.get("adresy") if isinstance(sl.get("adresy"), dict) else {}
    vycet = ", ".join(f"{k}: {v}" for k, v in adresy.items() if isinstance(v, str) and v.strip())
    return (f"nasazeno na slot {sl['slot'].strip()} ({vycet or 'adresy nezjištěno'}); na produkci jde zvláštním krokem povýšení, "
            "větev se v běhu do main neslučuje")


POLOZKY_BEHU = "Položky vzniklé v běhu"
ROZHODNUTI_BEHU = "[rozhodnutí] pro majitele z tohoto běhu"


def polozky_behu_z_minule(sekce, zacatek=POLOZKY_BEHU):
    """Odstavec „<zacatek> (N): …“ s odrážkami (nebo „…: žádné.“) ze sekce Follow-ups minulé verze zprávy."""
    out = []
    for l in sekce.splitlines():
        if not out and not re.match(rf"^{re.escape(zacatek)}(?: \(\d+\))?:", l):
            continue
        if out and not l.strip():
            break
        out.append(l)
    return out


def spust(prikaz, cwd):
    return spust_s_chybou(prikaz, cwd)[0]


def spust_s_chybou(prikaz, cwd):
    """(JSON ze stdout, None) při kódu 0, jinak (None, poslední řádek stderr)."""
    try:
        r = subprocess.run(prikaz, cwd=cwd, capture_output=True, text=True, timeout=900)
    except (OSError, subprocess.SubprocessError) as e:
        return None, str(e)
    if r.returncode != 0 or not r.stdout.strip():
        return None, (r.stderr.strip().splitlines() or [f"kód {r.returncode}"])[-1]
    try:
        return json.loads(r.stdout), None
    except ValueError:
        return None, "výstup není JSON"


def existujici(cesta):
    """(sekce orchestrátora podle názvu, odpovědi podle titulu otázky) ze stávající zprávy."""
    txt = nacti(cesta)
    sekce = {STARE_NAZVY.get(m.group(1).strip(), m.group(1).strip()): m.group(2).strip("\n") for m in ZNACKA_ORCH.finditer(txt)}
    odpovedi, titul, sbiram, buf = {}, None, False, []
    for l in txt.splitlines() + ["## konec"]:
        if l.startswith("### "):
            if titul and buf:
                odpovedi[titul] = "\n".join(buf).strip()
            titul, sbiram, buf = l[4:].strip(), False, []
            continue
        if l.startswith("## "):
            if titul and buf:
                odpovedi[titul] = "\n".join(buf).strip()
            titul, sbiram, buf = None, False, []
            continue
        if titul and l.startswith("Odpověď:"):
            sbiram = True
            zb = l[len("Odpověď:"):].strip()
            if zb:
                buf.append(zb)
            continue
        if sbiram and l.strip():
            buf.append(l.rstrip())
    return sekce, odpovedi


def fmt_cas(iso):
    if not iso:
        return "nezjištěno"
    try:
        return datetime.fromisoformat(iso.replace("Z", "+00:00")).astimezone().strftime("%-d. %-m. %Y %H:%M")
    except ValueError:
        return iso


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0
    cwd = os.path.abspath(argv[0])
    opt = {"plugin-root": None, "vystup": "docs/zaverecna-zprava.md", "bez-cisel": False, "prepsat-cisla": False, "session": None}
    i = 1
    while i < len(argv):
        a = argv[i]
        if a in ("--bez-cisel", "--prepsat-cisla"):
            opt[a[2:]] = True
        elif a in ("--plugin-root", "--vystup", "--session") and i + 1 < len(argv):
            opt[a[2:]] = argv[i + 1]
            i += 1
        else:
            print(f"zprava: neznámý nebo neúplný argument {a}", file=sys.stderr)
            return 2
        i += 1
    if not os.path.isdir(os.path.join(cwd, "docs")):
        print(f"zprava: {cwd}/docs neexistuje", file=sys.stderr)
        return 2
    root = os.path.abspath(opt["plugin-root"] or os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
    h = handoff(cwd)
    marker = {}
    try:
        with open(os.path.join(cwd, "docs", ".orchestrator-run"), encoding="utf-8") as f:
            marker = json.load(f) or {}
    except (OSError, ValueError):
        pass
    slug = marker.get("slug") or h["slug"]
    # Handoff bez řádku „cesta:“ je plná cesta (běh založený starším setupem).
    cesta = h["cesta"] or "plná"
    lehka, udrzba = cesta.split()[0] == "lehká", cesta.split()[0] == "údržba"
    if not slug and not h["radky"] and not udrzba:
        print("zprava: chybí docs/handoff.md s tabulkou plánu (nebo docs/.orchestrator-run)", file=sys.stderr)
        return 2
    vize_rel = marker.get("vize") or h["vize"] or ("docs/udrzba.md" if udrzba else f"docs/vize/{slug}.md" if slug else "")
    vize_abs = vize_rel if os.path.isabs(vize_rel) else os.path.join(cwd, vize_rel)
    vize_txt = nacti(vize_abs)
    verze = "nezjištěno"
    try:
        with open(os.path.join(root, ".claude-plugin", "plugin.json"), encoding="utf-8") as f:
            verze = str(json.load(f).get("version") or verze)
    except (OSError, ValueError):
        pass

    cisla = None
    if not opt["bez-cisel"]:
        prikaz = ["bash", os.path.join(root, "scripts", "co-dela.sh"), "--zprava"]
        if opt["session"]:
            prikaz += ["--session", opt["session"]]
        cisla = spust(prikaz, cwd)
    fu_skript = [sys.executable, "-I", os.path.join(root, "scripts", "follow-ups.py"), cwd]
    fu = spust(fu_skript + ["--json"], cwd) or {}
    # Položky vzniklé v běhu (start_commit z markeru čte follow-ups.py --beh): rozhodnutí pro majitele vypisuje zpráva jen z nich,
    # otevřená rozhodnutí celého projektu by otázky běhu utopila. Lehká cesta vypíše i ostatní, nálezy řezu neopravuje.
    fu_behu, fu_behu_chyba = spust_s_chybou(fu_skript + ["--beh", "--json"], cwd) if fu else (None, None)
    dd = dvere_dosah(cwd)
    spory = vize_spory(cwd)
    vystup = opt["vystup"] if os.path.isabs(opt["vystup"]) else os.path.join(cwd, opt["vystup"])
    sekce_stare, odpovedi_stare = existujici(vystup)
    # Po úklidu běhu (marker smazaný) co-dela.sh čísla nevrátí: hlavička, Řezy a Čísla běhu se převezmou z minulé verze
    # zprávy, pokud je měla; --prepsat-cisla je přepíše i tak.
    stare_sekce, stara_hlavicka = sekce_zpravy(nacti(vystup))
    stara_cisla = stare_sekce.get("Čísla běhu", "")
    prevzit = (not cisla and not opt["prepsat-cisla"] and bool(stara_cisla.strip())
               and not stara_cisla.strip().startswith("- nezjištěno"))

    out = []
    out.append(f"# Závěrečná zpráva: {('údržbový běh ' + (slug or '')).strip() if udrzba else slug or 'běh vize'}")
    out.append("")
    od = fmt_cas(cisla.get("od")) if cisla else fmt_cas(marker.get("started")) if marker else (h["start"] or "nezjištěno")
    do = fmt_cas(cisla.get("do")) if cisla else "nezjištěno"
    delka = f"{cisla['delka_h']} h" if cisla and cisla.get("delka_h") is not None else "nezjištěno"
    if prevzit and stara_hlavicka:
        out.append(CESTA_V_HLAVICCE.sub("", stara_hlavicka) + f" · cesta {cesta}")
    else:
        out.append(f"vize: `{vize_rel or 'nezjištěno'}` · plugin dev-pipeline {verze} · běh {od} až {do} ({delka})"
                   + (f" · větev `{marker.get('branch') or h['branch']}`" if (marker.get("branch") or h["branch"]) else "")
                   + f" · cesta {cesta}")
    slot = radek_slotu(cwd, marker.get("branch") or h["branch"])
    if slot:
        out += ["", slot]
    out.append("")
    out.append("<!-- kostru skládá scripts/zprava.py z dokumentů běhu; sekce mezi značkami orchestrátor píše orchestrátor, zbytek skript při dalším spuštění přepíše -->")
    out.append("")

    def orch(nazev):
        out.append(f"<!-- orchestrátor: {nazev} -->")
        out.append(sekce_stare.get(nazev) or dict(SEKCE_ORCH)[nazev])
        out.append("<!-- /orchestrátor -->")
        out.append("")

    out.append("## Cíle údržby" if udrzba else "## Cíle vize")
    out.append("")
    cl = cile(vize_txt)
    bez_c = bool(vize_txt) and not any(z.startswith("C") for z, _ in cl)
    if bez_c:
        out.append("- (Cíle C se z vize nepodařilo přečíst: zkontroluj tvar „**C1 Název.** text“; níže jen F a R)")
        print("zprava: varování: vize nemá Cíle ve tvaru **C1** ani **C1 Název.**", file=sys.stderr)
    if cl:
        for z, nazev in cl:
            out.append(f"- **{z}** ({nazev})")
    elif not bez_c:
        out.append("- (Cíle se z vize nepodařilo přečíst: nezjištěno)")
    out.append("")
    zver = [] if udrzba else sekce_zverejneni(vize_txt, dict(cl))
    if zver:
        out += ["## Zveřejnění", ""] + zver + [""]
    out.append("## Stav Cílů")
    out.append("")
    orch("Stav Cílů")

    out.append("## Rozhodni")
    out.append("")
    orch("Rozhodni")
    otazky = [z for z in spory if z["otazka"]]
    def poradi_otazek(z):
        return (0 if z["proti"] else 1 if re.search(r"rozhodnut", z["rozpor"] + z["co"], re.I) else 2, z["datum"])
    otazky.sort(key=poradi_otazek)
    if otazky:
        out.append("Otázky, které orchestrátor neuzavřel sám. Odpověz pod „Odpověď:“ přímo v tomto souboru; další session odpovědi přečte odtud. Nejdřív otázky, jejichž navržená odpověď jde proti znění vize, pak ty s rozhodnutím, pak ostatní.")
        out.append("")
        for z in otazky:
            titul = f"{z['rez']} · {z['titul']}"
            out.append(f"### {titul}")
            out.append(f"Účel: {z['rozpor'] or 'nezjištěno'}")
            out.append(f"Navržená odpověď: {z['jak'] or 'nezjištěno'}")
            if z["proti"]:
                out.append(f"Proti vizi: {z['proti']}")
            if z["hledal"]:
                out.append(f"Hledal jsem ve vizi: {z['hledal']}")
            out.append(f"Co by to rozhodlo: {z['co'] or 'nezjištěno'} ({z['datum']}, {z['agent']})")
            stara = odpovedi_stare.get(titul, "")
            out.append("Odpověď: " + stara if stara else "Odpověď:")
            out.append("")
    else:
        out.append("Otázky: žádné otevřené (každý záznam vize-spory rozhodl majitel nebo uzavřel orchestrátor, nebo soubor chybí).")
        out.append("")

    out.append("## Měl bys vědět")
    out.append("")
    zp_plan = zmeny_planu(cwd)
    vedet = [z for z in spory if z["vedet"].strip()]
    if zp_plan:
        out.append("Změny plánu (z handoffu):")
        for r in zp_plan:
            out.append(f"- {r}")
        out.append("")
    if vedet:
        out.append("Ze záznamů vize-spory:")
        for z in vedet:
            out.append(f"- {z['datum']} · {z['rez']}: {z['vedet']}")
        out.append("")
    if not zp_plan and not vedet:
        out.append("Nic: plán se neměnil a žádný záznam vize-spory nenese „Měl bys vědět“.")
        out.append("")

    out.append("## Rozhodl orchestrátor")
    out.append("")
    uzavrene = [z for z in spory if z["uzavrel"].strip() and not z["rozhodnuto"].strip()
                and not re.match(r"spojeno\b", z["uzavrel"].strip(), re.I)]
    if uzavrene:
        out.append("Jeden řádek na záznam; obrátit jde citací (odpověz orchestrátorovi, zapíše „Rozhodnuto majitelem“).")
        for z in uzavrene:
            out.append(f"- {z['datum']} · {z['rez']}: {z['titul']} → {z['uzavrel']}")
    else:
        out.append("Nic.")
    out.append("")

    kol = (cisla or {}).get("kolecko")
    if udrzba:
        # Údržbový běh nemá řezy: místo tabulky čísla vlny dluhu a kritéria, která kolečko živě neměřilo
        out.append("## Údržba")
        out.append("")
        radky_udrzby = sekce_udrzby(cwd)
        if radky_udrzby is None and stare_sekce.get("Údržba", "").strip():
            out.append(stare_sekce["Údržba"].strip("\n"))
        else:
            if kol:
                out.append(f"Kolečko: {'hotovo' if kol.get('ok') else 'selhalo'}" + (f" ({kol.get('faze')})" if kol.get("faze") else "")
                           + (f": {kol.get('detail')}" if kol.get("detail") else ""))
                out.append("")
            out.extend(radky_udrzby if radky_udrzby is not None else
                       ["- nezjištěno (docs/.vysledek-kolecko.json chybí: kolečko nedoběhlo k závěru, nebo je běh uklizený)"])
    elif prevzit and stare_sekce.get("Řezy", "").strip():
        out += ["## Řezy", "", stare_sekce["Řezy"].strip("\n")]
    else:
        out += ["## Řezy", ""]
        out.append("| řez | název | stav | pokusy | dveře · dosah | pozn. |")
        out.append("|---|---|---|---|---|---|")
        rezy_c = (cisla or {}).get("rezy") or {}
        for r in h["radky"]:
            rc = rezy_c.get(r["rez"]) or {}
            pokusy = rc.get("pokusy") if rc else None
            dvd = dd.get(r["rez"]) or (f"{rc.get('dvere')} · {rc.get('dosah')}" if rc.get("dvere") and rc.get("dosah") else "")
            out.append(f"| {r['rez']} | {r['nazev']} | {r['stav'] or (rc.get('vysledek') or '')} | {pokusy if pokusy is not None else ''} | {dvd} | {r['pozn']} |")
        if not h["radky"]:
            out.append("| | (tabulka plánu v docs/handoff.md nenalezena) | | | | |")
        if kol:
            out.append("")
            out.append(f"Kolečko: {'hotovo' if kol.get('ok') else 'selhalo'}" + (f" ({kol.get('faze')})" if kol.get("faze") else "")
                       + (f": {kol.get('detail')}" if kol.get("detail") else ""))
    out.append("")

    out.append("## Čísla běhu")
    out.append("")
    if prevzit:
        out.append(stara_cisla.strip("\n"))
    elif cisla:
        cm = ", ".join(f"{m} ${c:,.0f}" for m, c in sorted(cisla.get("cena_podle_modelu", {}).items(), key=lambda x: -x[1]))
        out.append(f"- cena: ${cisla.get('cena_usd', 0):,.0f}" + (f" ({cm})" if cm else ""))
        out.append(f"- délka: {od} až {do} ({delka}); agentů {cisla.get('agentu', 'nezjištěno')}")
        out.append(f"- restartů po stallu {cisla.get('restartu_stall', 0)} (ztráta ~{cisla.get('ztrata_restartu_min', 0)} min), po limitu {cisla.get('restartu_limit', 0)}; předávek {cisla.get('predavek', 0)}")
        out.append(f"- compactů orchestrátora {cisla.get('compactu_orchestratora', 0)}, compactů agentů {cisla.get('compactu_agentu', 0)}")
        b = cisla.get("bloky") or {}
        pb = ", ".join(f"{k} {v.get('hotovo', 0)}/{v.get('hotovo', 0) + v.get('selhalo', 0)}" for k, v in sorted((b.get("podle_bloku") or {}).items()))
        out.append(f"- bloky: hotovo {b.get('hotovo', 0)}, selhalo {b.get('selhalo', 0)}" + (f" ({pb})" if pb else ""))
    else:
        out.append("- nezjištěno (co-dela.sh --zprava nevrátil čísla; spusť ho zvlášť, nebo zprávu bez čísel)")
    if not prevzit and cisla and cisla.get("dialogu_zamitnuto") is not None:
        out.append(f"- zamítnutých dialogů v běhu {cisla['dialogu_zamitnuto']} (hook dialog-v-behu.sh)")
    out.append("")

    out.append("## Zastavení a obnovy")
    out.append("")
    orch("Zastavení a obnovy")

    out.append("## Follow-ups")
    out.append("")
    if fu:
        pocty = {}
        for ob in (fu.get("pocty") or {}).values():
            for osud, n in ob.items():
                pocty[osud] = pocty.get(osud, 0) + n
        poradi = ["rozhodnutí", "oprava", "nápad", "obsah", "bez osudu"]
        out.append(f"{fu.get('otevrene', 0)} otevřených ("
                   + ", ".join(f"{k} {pocty.get(k, 0)}" for k in poradi if pocty.get(k)) + f"), {fu.get('uzavrene', 0)} uzavřených; "
                   f"přehled: `python3 {os.path.relpath(os.path.join(root, 'scripts', 'follow-ups.py'), cwd)} {os.path.relpath(cwd, cwd) or '.'}`")
        rozh = [p for p in fu.get("polozky", []) if p.get("osud") == "rozhodnutí"]
        orch_rozh = [p for p in rozh if re.match(r"\s*rozhodne orchestrátor\b", p.get("text") or "", re.I)]
        maj_rozh = [p for p in rozh if p not in orch_rozh]
        z_minule = polozky_behu_z_minule(stare_sekce.get("Follow-ups", ""), ROZHODNUTI_BEHU) if fu_behu is None else []
        if z_minule:
            # po úklidu běhu marker chybí: výčet i s počtem starších se převezme z minulé verze zprávy, jako čísla běhu
            out += ["", *z_minule]
        elif maj_rozh:
            z_behu = maj_rozh
            if fu_behu is not None:
                z_behu = [p for p in fu_behu.get("polozky") or [] if p.get("osud") == "rozhodnutí"
                          and not re.match(r"\s*rozhodne orchestrátor\b", p.get("text") or "", re.I)]
            out.append("")
            out.append("[rozhodnutí] pro majitele (položky běhu nešlo oddělit, výpis je z celého projektu):" if fu_behu is None
                       else f"{ROZHODNUTI_BEHU} ({len(z_behu)}):" if z_behu else f"{ROZHODNUTI_BEHU}: žádné.")
            for p in z_behu:
                hlava = "kolečko" if p.get("rez") == "kolecko" else f"řez {p.get('rez')}"
                out.append(f"- {hlava} · {p.get('oblast')}: {p.get('text')}")
            if len(maj_rozh) > len(z_behu):
                out.append(f"Starších [rozhodnutí] pro majitele: {len(maj_rozh) - len(z_behu)}, vypíše je týž příkaz s `--osud rozhodnutí --vse`.")
        if orch_rozh:
            out.append("")
            out.append(f"[rozhodnutí] „rozhodne orchestrátor“: {len(orch_rozh)} "
                       + ("(lehká cesta mini-řezy nemá, zůstávají pro údržbový běh)" if lehka
                          else "(údržbový běh je nerozhoduje, zůstávají otevřené)" if udrzba
                          else "(orchestrátor je ve finále převede na mini-řez nebo nápad)"))
        if udrzba:
            out.append("")
            out.append(f"Otevřených položek bez osudu: {pocty.get('bez osudu', 0)} (vlna dluhu bere jen položky s osudem oprava; "
                       "roztřídění položek bez osudu je mimo běh).")
        if lehka:
            out.append("")
            if fu_behu is not None:
                pol = fu_behu.get("polozky") or []
                if pol:
                    out.append(f"Položky vzniklé v běhu ({len(pol)}): na lehké cestě se neopravují, vezme je údržbový běh.")
                    for p in pol:
                        hlava = "kolečko" if p.get("rez") == "kolecko" else f"řez {p.get('rez')}"
                        out.append(f"- {hlava} · {p.get('oblast')} [{p.get('osud')}]: {p.get('text')}")
                else:
                    out.append("Položky vzniklé v běhu: žádné.")
            elif polozky_behu_z_minule(stare_sekce.get("Follow-ups", "")):   # výchozí odstavec POLOZKY_BEHU
                # po úklidu běhu marker chybí: výčet se převezme z minulé verze zprávy, jako čísla běhu
                out.extend(polozky_behu_z_minule(stare_sekce["Follow-ups"]))
            else:
                # důvod z hlášky follow-ups.py bez rady pro volajícího („; hash dej přes --od-commitu <hash>“)
                duvod = re.sub(r"^follow-ups: (?:--beh: )?", "", fu_behu_chyba or "").split("; hash dej")[0].strip()
                out.append("Položky vzniklé v běhu nešlo oddělit" + (f" ({duvod})" if duvod else "") + "; na lehké cestě se "
                           "nálezy řezu neopravují a zůstávají mezi otevřenými položkami pro údržbový běh.")
    else:
        out.append("nezjištěno (docs/follow-ups.md chybí nebo follow-ups.py selhal)")
    out.append("")

    out.append("## Spory ve vizi")
    out.append("")
    rozhodnute = sum(1 for z in spory if z["rozhodnuto"].strip() or re.search(r"rozhodnuto majitelem", z["co"], re.I))
    uzavreno = sum(1 for z in spory if z["uzavrel"].strip() and not z["rozhodnuto"].strip())
    out.append(f"{len(spory)} záznamů v docs/vize-spory.md ({len(otazky)} otázek v Rozhodni, {rozhodnute} rozhodnutých majitelem, "
               f"{uzavreno} uzavřených orchestrátorem, {len(vedet)} pro informaci).")
    for z in spory:
        if z["otazka"]:
            stav = ""
        elif z["rozhodnuto"].strip():
            stav = f" (rozhodnuto majitelem: {z['rozhodnuto']})"
        elif re.search(r"rozhodnuto majitelem", z["co"], re.I):
            stav = " (rozhodnuto majitelem)"
        elif z["uzavrel"].strip():
            stav = f" (uzavřel orchestrátor: {z['uzavrel']})"
        else:
            stav = " (pro informaci)"
        out.append(f"- {z['datum']} · {z['rez']} · {z['agent']}: {z['titul']}{stav}")
    out.append("")

    with open(vystup, "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    rel = os.path.relpath(vystup, cwd)
    vychozi = dict(SEKCE_ORCH)
    zachovano = sum(1 for k, v in sekce_stare.items() if v.strip() and v.strip() != vychozi.get(k, ""))
    print(f"{rel}: {os.path.getsize(vystup)} B; Cílů {len(cl)}, {'údržbový běh' if udrzba else 'řezů ' + str(len(h['radky']))}, otázek {len(otazky)} z {len(spory)} záznamů, "
          f"uzavřel orchestrátor {uzavreno}, follow-ups {fu.get('otevrene', 'nezjištěno') if fu else 'nezjištěno'}, "
          f"čísla {'ano' if cisla else 'z minulé zprávy' if prevzit else 'ne'}; "
          f"doplň sekce: {', '.join(n for n, _ in SEKCE_ORCH)}"
          + (f"; zachováno {zachovano} sekcí a {len(odpovedi_stare)} odpovědí" if sekce_stare or odpovedi_stare else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
