#!/usr/bin/env python3
"""Kontrola tvaru vize před commitem (skill vize, krok Ulož): ověří řádky, které čtou orchestrátor, bloky a zprava.py.

Použití:
  vize-check.py <vize.md>
  vize-check.py --udrzba <docs/udrzba.md>

Co kontroluje (tvary popisuje skills/vize/SKILL.md, sekce Tvar řádků):
  sekce      povinné nadpisy úrovně 2 (Proč, Cíle, Ne-cíle, Uživatelské scénáře, Funkční požadavky, Technické mantinely,
             Rizika a rozhodnutí, Mantinely a Povolení, Provozní poznámky, Plán řezů); neprázdné Otevřené otázky
  Cíle       odrážka `- **C1 Název.** text` nebo `- **C1** text`, značky jedinečné
  Ne-cíle    každá odrážka nese tučný zápor (**není**, **nejde**, **nikdy** …)
  F          oblast `### F1 Název`, požadavek `- **F1.1 Název.** text` nebo `- **F1.1** text`; požadavek bez oblasti,
             duplicita; požadavek bez věty s kritériem jen upozorní
  R, P       `- **R1 Název.** text`, plocha `### P1 Název`; značky jedinečné
  plán       tabulka se sloupci # · Název · Body vize · Odhad řádků · Definice hotového · Závislosti · Poznámka;
             odhad čitelný a do ~5 k (nad 8 k / 1,5 ho blok PRD rozdělí vždy), odkazy na C, F, R, P existují,
             závislosti míří na řádky plánu, každý Cíl má řez
  provoz     Provozní poznámky nesou řádky Cesta běhu, Čekání na čas a Merge do main po běhu
  cesta      řádek `**Cesta běhu:** lehká | plná (<důvody>)` (pravidla skills/vize/CESTA.md): první slovo za dvojtečkou je
             lehká nebo plná; lehká s více než jedním řádkem plánu nebo s odhadem nad prahem lehké cesty (konstanta
             PRAH_VIZE_RADKU v scripts/cesta-behu.py) je chyba; lehká s Čekáním na čas jiným než „žádné“ jen upozorní
  Povolení   odrážka Povolení (pod podnadpisem Povolení, nebo se značkou PV1, P1 či slovem Povolení na začátku) s počtem
             zápisů („nejvýš N za běh“, „N zápisů za den“, „nejvýš N reseedů za běh“, „N×“) jen upozorní: Povolení se píše účelem
             a hranicemi; částka s měnou a procenta se nehlásí, ochranné mechanismy (M1 …) se neprohledávají
  zveřejnění řádky `**Zveřejnění<volitelná značka>:** rovnou | za flag `<jméno flagu>`, zmizet do <datum>` kdekoli ve vizi mimo
             bloky kódu (i jako odrážka, i s pokračovacími řádky): první slova za dvojtečkou jsou „rovnou“ nebo „za flag“;
             „za flag“ nese jméno flagu ve zpětných apostrofech a „zmizet do <datum>“ (RRRR-MM-DD nebo D. M. RRRR, platné
             datum). Tučný štítek `**Zveřejnění…:**` je vyhrazený: jediná dvojtečka stojí na konci tučného, značka ji
             nenese; štítek s dvojtečkou jinde (za tučným, uvnitř značky) je chyba tvaru, ne ticho. Pokračovací řádek končí
             i na řádku, který začíná dalším tučným štítkem. Vize bez řádku je v pořádku (projekt bez flagů). Řádky čte
             funkce zverejneni; stejnou volá scripts/zprava.py pro sekci Zveřejnění závěrečné zprávy
  zpráva     scripts/zprava.py (funkce cile) přečte z vize tutéž množinu Cílů C; jinak by závěrečná zpráva Cíle nevypsala

Výstup: `<řádek>: chyba: <problém>` a `<řádek>: upozornění: <problém>`, na konci jeden řádek souhrnu se součtem odhadů
a odhadem délky běhu: `odhad délky běhu: řezy ~X h + finální fáze ~Y h (cesta <c>) = ~Z h; do prvního nasazení ~W h; bez
čekání na čas a stání na limitu`. Řezy: za každý řádek plánu 1,5 h pevné části a 1 h na 1 000 řádků odhadu. Finální fáze:
lehká cesta 0,5 h (bezpečnostní čtení, které ji prodlouží na ~1 h, vize nepozná), plná 2 h a 1,5 h na jeden mini-řez; vize
bez řádku Cesta běhu se počítá jako plná. Do prvního nasazení: první řádek plánu. Vize s řádky Zveřejnění má na konci
souhrnu navíc `; funkcí za flagem N, rovnou M`.
Exit 0 bez chyb (upozornění smí být), 1 s chybami, 2 když soubor nejde číst.

--udrzba: stálý dokument údržbového běhu (docs/udrzba.md) má tvar vize bez plánu. Povinné sekce Cíle (značky C jako ve
vizi), Ne-cíle, Mantinely a Povolení a Provozní poznámky; v Provozních poznámkách povinně řádek Merge do main po běhu
a volitelně `**Velikost běhu:** čitelnost <N> várek, opravy <M> várek` (N 0 až 5, M 0 až 3; 0 = ten druh várek se nepouští;
bez řádku platí 5 a 3). Řádek Velikost běhu v jiném tvaru nebo mimo rozsah je chyba. Plán řezů, Funkční požadavky, řádky
Cesta běhu, Čekání na čas a Zveřejnění se nekontrolují a odhad délky se nevypisuje; Cíle, Ne-cíle, Povolení a křížová kontrola se
zprava.py platí jako u vize. Souhrn: `vize-check: chyb N, upozornění M; údržba: várek čitelnosti nejvýš N, várek oprav
nejvýš M (…)`. Řádek Velikost běhu čte funkce velikost_behu; stejnou volá scripts/args-bloku.py při skládání args kolečka.
"""
import importlib.util
import os
import re
import sys
import unicodedata
from datetime import date

MEZ_RADKU = 5000                  # řádek plánu do ~5 k odhadu (skill vize, bod 11)
DELI_BLOK = 8000 / 1.5            # blok PRD dělí řez, když 1,5 × odhad přesáhne ~8 k
# Odhad délky běhu v desetinách hodiny (spec 1.13.0, C). Řez: pevná část (skill vize, bod 11) a hodina na 1 000 řádků
# odhadu (bod 14); běh whatsapp-v-nastaveni: odhad 2,3 h, naměřeno 2 h 46 min. Finální fáze plné cesty: review nad diffem,
# bezpečnost s nasazením a E2E, validátor, sklizeň a zpráva (tamtéž naměřeno 2 h 06 min) a jeden mini-řez.
PEVNA_CAST_REZU = 15              # 1,5 h na každý řádek plánu
RADKU_NA_DESETINU = 100           # 1 h na 1 000 řádků odhadu
FINALE_LEHKA = 5                  # 0,5 h; s bezpečnostním čtením ~1 h, to se z vize nepozná
FINALE_PLNA = 20                  # 2 h
MINI_REZ = 15                     # 1,5 h, plná cesta počítá jeden
CESTY = ("lehká", "plná")
# Údržbový běh: stropy várek kolečka (až 5 várek čitelnosti a 3 várky oprav po 40 položkách); řádek Velikost běhu je smí snížit.
VARKY_CITELNOSTI_MAX = 5
VARKY_DLUHU_MAX = 3
POVINNE_UDRZBA = ("cile", "ne-cile", "mantinely a povoleni", "provozni poznamky")

POVINNE = [
    ("proc", "Proč"), ("cile", "Cíle"), ("ne-cile", "Ne-cíle"), ("uzivatelske scenare", "Uživatelské scénáře"),
    ("funkcni pozadavky", "Funkční požadavky"), ("technicke mantinely", "Technické mantinely"),
    ("rizika", "Rizika a rozhodnutí"), ("mantinely a povoleni", "Mantinely a Povolení"),
    ("provozni poznamky", "Provozní poznámky pro orchestrátora"), ("plan rezu", "Plán řezů"),
]
SLOUPCE = [("#", "#"), ("nazev", "Název"), ("body", "Body vize"), ("odhad", "Odhad řádků"),
           ("definice", "Definice hotového"), ("zavislost", "Závislosti"), ("poznam", "Poznámka")]

ODRAZKA = re.compile(r"^[-*]\s+")
C_KAN = re.compile(r"^[-*]\s+\*\*C(\d+)\s+[^*]*?\S\*\*\s*\S")
C_ALT = re.compile(r"^[-*]\s+\*\*C(\d+)\*\*\s*\S")
F_OBLAST = re.compile(r"^#{3,4}\s+F(\d+)\b[.:]?\s+\S")
F_POLOZKA = re.compile(r"^[-*]\s+\*\*F(\d+)(?:\.(\d+[a-z]?))?(?:\s+[^*]*?\S)?\*\*")
F_VNITRNI = re.compile(r"\*\*F(\d+\.\d+[a-z]?)\b")
R_VNITRNI = re.compile(r"\*\*R(\d+(?:\.\d+)?[a-z]?)\b")
R_POLOZKA = re.compile(r"^[-*]\s+\*\*R(\d+)\b[^*]*\*\*")
P_PLOCHA = re.compile(r"^#{3,4}\s+P(\d+)\b[.:]?\s+\S")
ZAPOR = re.compile(r"\*\*[^*]*?(?<!\w)(ne\w*|nikdy|žádn\w*|bez)(?!\w)[^*]*\*\*", re.I)
ODKAZ = re.compile(r"(?<![\w.])([CFRP])(\d+(?:\.\d+)?[a-z]?)(?![\w])")
# Povolení: odrážka se značkou (PV1, starší vize P1) nebo slovem Povolení na začátku; mantinel má značku M1.
PV_ODRAZKA = re.compile(r"^[-*]\s+\*{0,2}(?:PV?\d|Povolení\b)")
M_ODRAZKA = re.compile(r"^[-*]\s+\*{0,2}M\d")
# Počet zápisů: počet s obdobím se stropem i bez něj („nejvýš 10 za běh“, „7 za běh“, „20 zápisů za den“, „nejvýš 3 reseedy
# za běh“, „nejvýš 30 provedení a 2 000 operací API za pražský den“) a násobek („3×“, „2× za běh“). Částka s měnou
# a procenta („nejvýš 5 AUD/den“, „100 USD za běh“, „nejvýš 15 % za týden“) vzoru nevyhoví: hned za číslem musí stát období
# nebo druh operace. Bez stropu číslo nesmí navazovat na slovo, desetinnou čárku ani tečku.
_CISLO = r"\d+(?:[   ]\d{3})*"
_ZACATEK = r"(?:(?:[Nn]ejvýše?|[Mm]aximálně)\s+|(?<![\w,.]))"
_OBDOBI = r"(?:za\s+(?:\w+\s+)?(?:běh|den|vizi)|na\s+(?:řez|den)|denně)\b"
_CO = r"(?:zápis|proveden|odevzdán|operac|změn|volán|zpráv|požadavk|kus|reseed|synchroniz|spuštěn|běh)\w*"
POCET_ZAPISU = re.compile(
    rf"{_ZACATEK}{_CISLO}\s+{_OBDOBI}"
    rf"|{_ZACATEK}{_CISLO}\s+{_CO}[^.,;:()]{{0,60}}?\s{_OBDOBI}"
    r"|(?<![\w,.])\d+×")


def norm(s):
    s = unicodedata.normalize("NFKD", s.strip().lower())
    s = "".join(ch for ch in s if not unicodedata.combining(ch))
    return re.sub(r"^\d+[a-z]?\.\s*", "", s)


def bunky(radek):
    casti = re.split(r"(?<!\\)\|", radek.strip())
    if casti and casti[0] == "":
        casti = casti[1:]
    if casti and casti[-1] == "":
        casti = casti[:-1]
    return [c.strip() for c in casti]


def odhad_radku(text):
    t = text.replace(" ", " ").replace(" ", " ").replace(" ", " ").lower()
    t = re.sub(r"[~≈]|cca|ř\.|řádků|radku", " ", t)
    m = re.search(r"(\d+(?:[.,]\d+)?)\s*k\b", t)
    if m:
        return round(float(m.group(1).replace(",", ".")) * 1000)
    m = re.search(r"\d[\d ]*", t)
    if m and m.group(0).replace(" ", ""):
        return int(m.group(0).replace(" ", ""))
    return None


CESTA_RADEK = re.compile(r"\*\*Cesta běhu:\*\*\s*(.*)$", re.I)


def cesty_behu(radky):
    """[(číslo řádku, cesta, první slovo)] pro každý řádek s `**Cesta běhu:**` mimo bloky kódu; cesta je „lehká“, „plná“,
    nebo None, když první slovo za dvojtečkou není ani jedno (velikost písmen nerozhoduje). Stejně řádek čte setup."""
    out, kod = [], False
    for i, r in enumerate(radky, 1):
        if r.lstrip().startswith("```"):
            kod = not kod
            continue
        m = None if kod else CESTA_RADEK.search(r)
        if m:
            slovo = re.match(r"[^\W\d_]+", m.group(1).strip())
            slovo = slovo.group(0) if slovo else ""
            out.append((i, slovo.lower() if slovo.lower() in CESTY else None, slovo))
    return out


VELIKOST_RADEK = re.compile(r"\*\*Velikost běhu:\*\*\s*(.*)$", re.I)
VELIKOST_TVAR = re.compile(r"čitelnost\s+(\d+)\s+vár\w*\s*,\s*opravy\s+(\d+)\s+vár\w*", re.I)


def velikost_behu(radky):
    """Řádek `**Velikost běhu:** čitelnost <N> várek, opravy <M> várek` dokumentu údržby (první mimo bloky kódu) jako
    (číslo řádku, N, M, chyba). Bez řádku (None, None, None, None): platí stropy VARKY_CITELNOSTI_MAX a VARKY_DLUHU_MAX.
    Řádek v jiném tvaru nebo mimo rozsah 0 až strop vrací (číslo řádku, None, None, text chyby)."""
    kod = False
    for i, r in enumerate(radky, 1):
        if r.lstrip().startswith("```"):
            kod = not kod
            continue
        m = None if kod else VELIKOST_RADEK.search(r)
        if not m:
            continue
        t = VELIKOST_TVAR.match(m.group(1).strip())
        if not t:
            return i, None, None, "řádek Velikost běhu mimo tvar „**Velikost běhu:** čitelnost <N> várek, opravy <M> várek“"
        n, o = int(t.group(1)), int(t.group(2))
        if n > VARKY_CITELNOSTI_MAX:
            return i, None, None, f"řádek Velikost běhu: čitelnost {n} várek je mimo rozsah 0 až {VARKY_CITELNOSTI_MAX}"
        if o > VARKY_DLUHU_MAX:
            return i, None, None, f"řádek Velikost běhu: opravy {o} várek jsou mimo rozsah 0 až {VARKY_DLUHU_MAX}"
        return i, n, o, None
    return None, None, None, None


# Zveřejnění funkce: řádek `**Zveřejnění<značka>:** rovnou | za flag `<jméno>`, zmizet do <datum>`. Značka je cokoli mezi
# slovem Zveřejnění a dvojtečkou (F1, název funkce), smí chybět.
ZVEREJNENI_RADEK = re.compile(r"\*\*Zveřejnění(?![^\W\d_])([^*:]*):\*\*\s*(.*)$", re.I)
# Tučný štítek Zveřejnění s dvojtečkou, který tvaru neodpovídá: dvojtečka za tučným, nebo jinde než na jeho konci.
ZVEREJNENI_MIMO_TVAR = re.compile(r"\*\*Zveřejnění(?![^\W\d_])(?:[^*]*:[^*]*\*\*|[^*]*\*\*\s*:)", re.I)
ZVEREJNENI_HODNOTA = re.compile(r"(rovnou|za\s+flag)(?![\w-])", re.I)
ZVEREJNENI_FLAG = re.compile(r"`([^`]+)`")
_DATUM_ISO = r"(\d{4})-(\d{2})-(\d{2})"
_DATUM_CS = r"(\d{1,2})\.\s?(\d{1,2})\.\s?(\d{4})"
DATUM = re.compile(rf"(?:{_DATUM_ISO}|{_DATUM_CS})(?!\d)")
ZMIZET_DO = re.compile(rf"zmizet\s+do\s+({_DATUM_ISO}|{_DATUM_CS})(?!\d)", re.I)


def zverejneni(radky):
    """Řádky `**Zveřejnění<značka>:** …` mimo bloky kódu jako [{radek, znacka, hodnota, flag, datum, vady}]: hodnota je
    „rovnou“, „za flag“, nebo None (jiná první slova); flag a datum („zmizet do“, jak je ve vizi) jen u „za flag“ a None,
    když na řádku chybí; vady jsou texty chyb. Řádek se čte i s pokračovacími řádky (do prázdného řádku, další odrážky,
    nadpisu, tabulky, bloku kódu nebo řádku, který začíná tučným štítkem). Štítek mimo tvar je položka s hodnotou None
    a vadou. Stejně řádky čte scripts/zprava.py."""
    out, kod = [], False
    for i, r in enumerate(radky, 1):
        if r.lstrip().startswith("```"):
            kod = not kod
            continue
        if kod:
            continue
        m = ZVEREJNENI_RADEK.search(r)
        if not m:
            if ZVEREJNENI_MIMO_TVAR.search(r):
                out.append({"radek": i, "znacka": "", "hodnota": None, "flag": None, "datum": None, "vady": [
                    "řádek Zveřejnění mimo tvar „**Zveřejnění<značka>:** rovnou | za flag `<jméno>`, zmizet do <datum>“ "
                    "(jediná dvojtečka patří na konec tučného štítku, značka ji nenese)"]})
            continue
        text = m.group(2)
        for d in radky[i:]:
            t = d.strip()
            if not t or ODRAZKA.match(t) or t.startswith(("#", "|", "```", "**")) or "**Zveřejnění" in t:
                break
            text += " " + t
        text = " ".join(text.split())
        z = {"radek": i, "znacka": " ".join(m.group(1).split()), "hodnota": None, "flag": None, "datum": None, "vady": []}
        out.append(z)
        h = ZVEREJNENI_HODNOTA.match(text)
        if not h:
            z["vady"].append("řádek Zveřejnění: první slova za dvojtečkou musí být „rovnou“ nebo „za flag“ "
                             f"(je „{' '.join(text.split()[:2])}“)")
            continue
        z["hodnota"] = "rovnou" if h.group(1).lower() == "rovnou" else "za flag"
        if z["hodnota"] == "rovnou":
            continue
        zbytek = text[h.end():]
        z["flag"] = next((f.strip() for f in ZVEREJNENI_FLAG.findall(zbytek) if f.strip() and not DATUM.fullmatch(f.strip())), None)
        if z["flag"] is None:
            z["vady"].append("řádek Zveřejnění: „za flag“ bez jména flagu ve zpětných apostrofech (za flag `<jméno flagu>`)")
        d = ZMIZET_DO.search(re.sub(r"[*_`]", "", zbytek))
        if not d:
            z["vady"].append("řádek Zveřejnění: „za flag“ bez „zmizet do <datum>“ (datum RRRR-MM-DD nebo D. M. RRRR)")
            continue
        z["datum"] = d.group(1)
        rok, mesic, den = (d.group(2), d.group(3), d.group(4)) if d.group(2) else (d.group(7), d.group(6), d.group(5))
        try:
            date(int(rok), int(mesic), int(den))
        except ValueError:
            z["vady"].append(f"řádek Zveřejnění: „zmizet do {z['datum']}“ není platné datum")
    return out


def prah_lehke_cesty():
    """Práh odhadu řádku plánu pro lehkou cestu z scripts/cesta-behu.py (jediné místo s prahy); None, když nejde načíst."""
    cesta = os.path.join(os.path.dirname(os.path.abspath(__file__)), "cesta-behu.py")
    try:
        spec = importlib.util.spec_from_file_location("cesta_behu_pro_vize_check", cesta)
        modul = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(modul)
        return int(modul.PRAH_VIZE_RADKU)
    except Exception:
        return None


def hodiny(desetiny):
    return f"{desetiny // 10},{desetiny % 10}"


def odhad_delky(odhady, cesta):
    """Řetězec odhadu délky běhu z odhadů řádků plánu a cesty; počítá v desetinách hodiny, půlky zaokrouhluje nahoru."""
    cisla = [o or 0 for o in odhady]
    rezy = (PEVNA_CAST_REZU * RADKU_NA_DESETINU * len(cisla) + sum(cisla) + RADKU_NA_DESETINU // 2) // RADKU_NA_DESETINU
    finale = FINALE_LEHKA if cesta == "lehká" else FINALE_PLNA + MINI_REZ
    prvni = (f"~{hodiny((PEVNA_CAST_REZU * RADKU_NA_DESETINU + cisla[0] + RADKU_NA_DESETINU // 2) // RADKU_NA_DESETINU)} h"
             if cisla else "nezjištěno (plán nemá řádek)")
    return (f"odhad délky běhu: řezy ~{hodiny(rezy)} h + finální fáze ~{hodiny(finale)} h (cesta {cesta}) = ~{hodiny(rezy + finale)} h; "
            f"do prvního nasazení {prvni}; bez čekání na čas a stání na limitu")


def cile_zpravy(text):
    """Množina Cílů C, kterou přečte scripts/zprava.py (funkce cile); None, když zprava.py nejde načíst."""
    cesta = os.path.join(os.path.dirname(os.path.abspath(__file__)), "zprava.py")
    try:
        spec = importlib.util.spec_from_file_location("zprava_pro_vize_check", cesta)
        modul = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(modul)
        return {int(z[1:]) for z, _ in modul.cile(text) if z.startswith("C")}
    except Exception:
        return None


def zkontroluj(radky, udrzba=False):
    """(chyby, upozornění, souhrn) vize; udrzba=True kontroluje stálý dokument údržbového běhu (bez plánu, F a cesty)."""
    chyby, upoz = [], []
    ch = lambda i, t: chyby.append((i, t))
    up = lambda i, t: upoz.append((i, t))

    # sekce úrovně 2 mimo bloky kódu
    sekce, kod = [], False
    for i, r in enumerate(radky, 1):
        if r.lstrip().startswith("```"):
            kod = not kod
            continue
        if not kod and re.match(r"^##\s+\S", r) and not r.startswith("###"):
            sekce.append((i, norm(r[2:])))
    def rozsah(klic):
        for j, (i, n) in enumerate(sekce):
            if n.startswith(klic) and not (klic == "cile" and n.startswith("ne-")):
                konec = sekce[j + 1][0] - 1 if j + 1 < len(sekce) else len(radky)
                return i, konec
        return None
    for klic, nazev in POVINNE:
        if udrzba and klic not in POVINNE_UDRZBA:
            continue
        if not rozsah(klic):
            ch(1, f"chybí sekce „{nazev}“")
    oo = rozsah("otevrene otazky")
    if oo and any(ODRAZKA.match(radky[k - 1]) for k in range(oo[0] + 1, oo[1] + 1)):
        ch(oo[0], "sekce Otevřené otázky není prázdná; před uložením ji vyřeš a smaž")

    def radky_sekce(klic):
        r = rozsah(klic)
        return [] if not r else [(k, radky[k - 1]) for k in range(r[0] + 1, r[1] + 1)]

    def polozka(seznam, idx):
        """Text odrážky včetně pokračovacích řádků (do další odrážky, nadpisu nebo prázdného řádku)."""
        text = seznam[idx][1]
        for _, r in seznam[idx + 1:]:
            if not r.strip() or ODRAZKA.match(r) or r.startswith("#"):
                break
            text += " " + r.strip()
        return text

    # Cíle
    cile = {}
    seznam = radky_sekce("cile")
    for j, (k, r) in enumerate(seznam):
        if not ODRAZKA.match(r):
            continue
        text = polozka(seznam, j)
        m = C_KAN.match(text) or C_ALT.match(text)
        if not m:
            ch(k, "odrážka v Cílech mimo tvar `- **C1 Název.** text`")
            continue
        c = int(m.group(1))
        if c in cile:
            ch(k, f"Cíl C{c} je dvakrát (poprvé ř. {cile[c]})")
        cile.setdefault(c, k)

    # Ne-cíle
    seznam = radky_sekce("ne-cile")
    for j, (k, r) in enumerate(seznam):
        if ODRAZKA.match(r) and not ZAPOR.search(polozka(seznam, j)):
            ch(k, "Ne-cíl bez tučného záporu (tvar „X **není** v Y“)")

    # Funkční požadavky
    oblasti, pozadavky, bez_oblasti = {}, {}, set()
    seznam = [] if udrzba else radky_sekce("funkcni pozadavky")
    vnitrni = {f"F{m.group(1)}" for _, r in seznam for m in F_VNITRNI.finditer(r)}
    for j, (k, r) in enumerate(seznam):
        m = F_OBLAST.match(r)
        if m:
            f = int(m.group(1))
            if f in oblasti:
                ch(k, f"oblast F{f} je dvakrát (poprvé ř. {oblasti[f]})")
            oblasti.setdefault(f, k)
            continue
        if not ODRAZKA.match(r) or not re.match(r"^[-*]\s+\*\*F", r):
            continue
        m = F_POLOZKA.match(r)
        if not m:
            ch(k, "požadavek mimo tvar `- **F1.1 Název.** text`")
            continue
        f, pod = int(m.group(1)), m.group(2)
        znacka = f"F{f}.{pod}" if pod else f"F{f}"
        if znacka in pozadavky:
            ch(k, f"požadavek {znacka} je dvakrát (poprvé ř. {pozadavky[znacka]})")
        pozadavky.setdefault(znacka, k)
        if pod and f not in oblasti and f not in bez_oblasti:
            bez_oblasti.add(f)
            ch(k, f"požadavky F{f}.x nemají oblast `### F{f} Název`")
        if "kritéri" not in polozka(seznam, j).lower():
            up(k, f"požadavek {znacka} bez věty s kritériem („Kritérium: …“)")

    # Rizika a rozhodnutí, UI plochy
    rozh = {}
    rozh_vnitrni = {m.group(1) for _, r in radky_sekce("rizika") for m in R_VNITRNI.finditer(r)}
    for k, r in radky_sekce("rizika"):
        if not re.match(r"^[-*]\s+\*\*R", r):
            continue
        m = R_POLOZKA.match(r)
        if not m:
            ch(k, "rozhodnutí mimo tvar `- **R1 Název.** text`")
            continue
        n = int(m.group(1))
        if n in rozh:
            ch(k, f"rozhodnutí R{n} je dvakrát (poprvé ř. {rozh[n]})")
        rozh.setdefault(n, k)
    plochy = {}
    for k, r in radky_sekce("tvar ui"):
        m = P_PLOCHA.match(r)
        if m:
            n = int(m.group(1))
            if n in plochy:
                ch(k, f"plocha P{n} je dvakrát (poprvé ř. {plochy[n]})")
            plochy.setdefault(n, k)

    def existuje(typ, cislo):
        if typ == "C":
            return cislo.isdigit() and int(cislo) in cile
        if typ == "R":
            hlava = re.match(r"\d+", cislo)
            return cislo in rozh_vnitrni or (hlava is not None and int(hlava.group(0)) in rozh)
        if typ == "P":
            return cislo.isdigit() and int(cislo) in plochy
        return f"F{cislo}" in pozadavky or f"F{cislo}" in vnitrni or (cislo.isdigit() and int(cislo) in oblasti)

    # Provozní poznámky
    provoz = " ".join(r for _, r in radky_sekce("provozni poznamky")).lower()
    pr = rozsah("provozni poznamky")
    if pr:
        if "čekání na čas" not in provoz and not udrzba:
            ch(pr[0], "Provozní poznámky bez řádku „**Čekání na čas:** …“")
        if "merge do main" not in provoz:
            ch(pr[0], "Provozní poznámky bez řádku „**Merge do main po běhu:** ano | ne“")
    # Údržbový dokument: volitelný řádek Velikost běhu snižuje stropy várek kolečka
    velikost = None
    if udrzba:
        k, n, o, vada = velikost_behu(radky)
        if vada:
            ch(k, vada)
        else:
            velikost = {"radek": k, "citelnost": VARKY_CITELNOSTI_MAX if k is None else n, "opravy": VARKY_DLUHU_MAX if k is None else o}

    # Povolení: počet zápisů jen upozorní (odrážky Povolení v sekci Mantinely a Povolení, včetně pokračovacích řádků)
    def pocty_zapisu(blok):
        text, zacatky, nalezy = "", [], {}
        for k, r in blok:
            zacatky.append((len(text), k))
            text += r.strip().replace("*", "") + " "   # tučné „nejvýš **10 běhů**“ je týž počet
        for m in POCET_ZAPISU.finditer(text):
            k = max(z for z in zacatky if z[0] <= m.start())[1]
            nalezy.setdefault(k, []).append(re.sub(r"\s+", " ", m.group(0)))
        for k, kusy in sorted(nalezy.items()):
            citace = ", ".join(f"„{x}“" for x in kusy)
            up(k, f"Povolení nese počet zápisů (ř. {k}: {citace}): nahraď účelem a hranicemi; "
                  "číselný strop jen u peněz nebo jako pojistku, kterou vyslovil majitel")

    pod_povolenim, blok, po_prazdnem = False, [], False
    for k, r in radky_sekce("mantinely a povoleni"):
        if re.match(r"^#{3,6}\s", r):
            pocty_zapisu(blok)
            blok, pod_povolenim = [], norm(r.lstrip("#")).startswith("povolen")
        elif ODRAZKA.match(r):
            pocty_zapisu(blok)
            je_povoleni = bool(PV_ODRAZKA.match(r)) or (pod_povolenim and not M_ODRAZKA.match(r))
            blok, po_prazdnem = ([(k, r)] if je_povoleni else []), False
        elif not r.strip():
            po_prazdnem = True
        elif blok and (r[0] in " \t" or not po_prazdnem):
            blok.append((k, r))
        else:
            pocty_zapisu(blok)
            blok = []
    pocty_zapisu(blok)

    # Plán řezů (údržbový dokument plán nemá a nekontroluje se)
    plan = [] if udrzba else radky_sekce("plan rezu")
    tab = []
    for k, r in plan:
        if r.lstrip().startswith("|"):
            tab.append((k, r))
        elif tab:
            if bunky(tab[0][1])[:1] == ["#"]:
                break
            tab = []
    soucet, odhady = 0, []
    if plan and not (tab and bunky(tab[0][1])[:1] == ["#"]):
        ch(rozsah("plan rezu")[0], "Plán řezů nemá tabulku se sloupcem „#“")
    elif tab:
        hlav = [norm(c) for c in bunky(tab[0][1])]
        idx = {}
        for klic, nazev in SLOUPCE:
            poz = next((i for i, h in enumerate(hlav) if (h == "#" if klic == "#" else klic in h)), None)
            if poz is None:
                ch(tab[0][0], f"tabulka plánu bez sloupce „{nazev}“")
            idx[klic] = poz
        cisla, pokryte, zav = {}, set(), []
        for k, r in tab[1:]:
            b = bunky(r)
            if all(re.fullmatch(r":?-{2,}:?", x or "--") for x in b):
                continue
            bunka = lambda klic: b[idx[klic]] if idx.get(klic) is not None and idx[klic] < len(b) else ""
            cislo = bunka("#")
            if not re.fullmatch(r"\d+[a-z]?", cislo):
                ch(k, f"řádek plánu bez čísla v sloupci # („{cislo}“)")
            elif cislo in cisla:
                ch(k, f"řez {cislo} je v plánu dvakrát (poprvé ř. {cisla[cislo]})")
            else:
                cisla[cislo] = k
            body = bunka("body")
            if not body.strip():
                ch(k, f"řez {cislo}: prázdné Body vize")
            for m in re.finditer(r"(?<![\w.])([CFRP])(\d+(?:\.\d+)?[a-z]?)\s+až\s+([CFRP])?(\d+(?:\.\d+)?[a-z]?)", body):
                if not existuje(m.group(3) or m.group(1), m.group(4)):
                    ch(k, f"řez {cislo}: rozsah končí neexistující značkou {(m.group(3) or m.group(1))}{m.group(4)}")
            for m in ODKAZ.finditer(body):
                typ, c = m.group(1), m.group(2)
                if not existuje(typ, c):
                    ch(k, f"řez {cislo}: odkaz na neexistující značku {typ}{c}")
                elif typ == "C":
                    pokryte.add(int(c))
            if idx.get("definice") is not None and not bunka("definice").strip():
                ch(k, f"řez {cislo}: prázdná Definice hotového")
            o = None
            if idx.get("odhad") is not None:
                o = odhad_radku(bunka("odhad"))
                if o is None:
                    ch(k, f"řez {cislo}: odhad řádků chybí nebo nejde přečíst („{bunka('odhad')}“)")
                else:
                    soucet += o
                    if o > DELI_BLOK:
                        ch(k, f"řez {cislo}: odhad {o} ř. je nad ~5 k; blok PRD by ho rozdělil (1,5 × odhad nad ~8 k), rozděl ho v plánu")
                    elif o > MEZ_RADKU:
                        up(k, f"řez {cislo}: odhad {o} ř. je na hraně ~5 k")
            odhady.append((cislo, o))
            zav.append((k, cislo, bunka("zavislost")))
        for k, cislo, z in zav:
            for d in re.findall(r"(?<![\w.])(\d+[a-z]?)(?![\w.])", z):
                if d not in cisla:
                    ch(k, f"řez {cislo}: závislost na neexistujícím řádku {d}")
                elif d == cislo:
                    ch(k, f"řez {cislo}: závisí sám na sobě")
        for c, k in sorted(cile.items()):
            if c not in pokryte:
                ch(k, f"Cíl C{c} nemá v plánu žádný řez")
    # Cesta běhu (spec 1.13.0, A1): řádek v Provozních poznámkách, první slovo lehká nebo plná; lehká jen pro jeden řez pod
    # prahem a bez čekání. Setup čte první řádek s `**Cesta běhu:**` v celé vizi, proto se hlídá i rozpor mezi výskyty.
    vsechny = [] if udrzba else cesty_behu(radky)
    v_provozu = [c for c in vsechny if pr and pr[0] <= c[0] <= pr[1]]
    cesta = None
    if udrzba:
        pass
    elif pr and not v_provozu:
        ch(pr[0], "Provozní poznámky bez řádku „**Cesta běhu:** lehká | plná (<důvody>)“")
    elif v_provozu:
        k, cesta, slovo = v_provozu[0]
        if cesta is None:
            ch(k, f"řádek Cesta běhu: první slovo za dvojtečkou musí být „lehká“ nebo „plná“ (je „{slovo}“)")
        ruzne = sorted({c[1] for c in vsechny if c[1]})
        if len(ruzne) > 1:
            ch(k, f"řádek Cesta běhu je ve vizi vícekrát s různou hodnotou (ř. {', '.join(str(c[0]) for c in vsechny)}); "
                  "setup čte první, nech jediný")
        elif cesta and vsechny[0][1] != cesta:
            ch(k, f"před řádkem Cesta běhu v Provozních poznámkách stojí jiný nečitelný řádek Cesta běhu (ř. {vsechny[0][0]}); setup čte první")
    if cesta == "lehká":
        k = v_provozu[0][0]
        if len(odhady) > 1:
            ch(k, f"cesta lehká, ale plán má víc řezů ({len(odhady)}): lehká cesta je jen pro běh o jednom řezu, napiš plná")
        prah = prah_lehke_cesty()
        if prah is None:
            up(k, "scripts/cesta-behu.py nejde načíst, práh odhadu lehké cesty se nekontroloval")
        else:
            for cislo, o in odhady:
                if o is not None and o > prah:
                    ch(k, f"cesta lehká, ale odhad řezu {cislo} je {o} ř., práh lehké cesty je {prah} ř.: napiš plná")
        cekani = next((r for _, r in radky_sekce("provozni poznamky") if "čekání na čas" in r.lower()), "")
        hodnota = norm(re.sub(r"[*`_]", "", cekani.split(":", 1)[1] if ":" in cekani else "").strip(" .;"))
        if cekani and not (hodnota.startswith("zadn") or hodnota in ("", "-", "–", "—", "ne", "nic")):
            up(k, "cesta lehká a Čekání na čas není „žádné“: lehká cesta nemá čekání ani krok na pozadí, zvaž plnou")
    # Zveřejnění: funkce jde ven rovnou, nebo za flagem se jménem a datem, do kdy má flag zmizet; vize bez řádku je
    # projekt bez flagů. Údržbový dokument funkce nemá.
    zver = [] if udrzba else zverejneni(radky)
    for z in zver:
        for vada in z["vady"]:
            ch(z["radek"], vada)
    # Křížová kontrola se zprava.py: zpráva vypisuje Cíle svými vzory, rozdíl znamená, že by je nepřečetla
    zpravou = cile_zpravy("\n".join(radky))
    if zpravou is None:
        up(1, "scripts/zprava.py nejde načíst, křížová kontrola Cílů se nekonala")
    else:
        for c in sorted(set(cile) - zpravou):
            ch(cile[c], f"Cíl C{c}: zpráva by Cíle nepřečetla (scripts/zprava.py ho nenajde; tučný název na jednom řádku)")
        for c in sorted(zpravou - set(cile)):
            k = next((i for i, r in enumerate(radky, 1) if re.search(rf"\*\*C{c}\b|^#{{2,5}}\s*C{c}\b", r)), 1)
            ch(k, f"zpráva by Cíle nepřečetla: čte navíc C{c} mimo odrážky sekce Cíle")
    # cesta pro odhad délky: první čitelný řádek ve vizi (ten čte setup); bez něj None = plná
    return chyby, upoz, {"soucet": soucet, "odhady": odhady, "cesta": vsechny[0][1] if vsechny else None, "velikost": velikost,
                         "zverejneni": zver}


def main(argv):
    args = argv[1:]
    udrzba = "--udrzba" in args
    args = [a for a in args if a != "--udrzba"]
    if len(args) != 1 or args[0] in ("-h", "--help") or args[0].startswith("--"):
        print(__doc__.strip())
        return 0 if args[:1] in (["-h"], ["--help"]) else 2
    try:
        with open(args[0], encoding="utf-8") as f:
            radky = f.read().splitlines()
    except OSError as e:
        print(f"vize-check: soubor nejde číst: {e}", file=sys.stderr)
        return 2
    chyby, upoz, plan = zkontroluj(radky, udrzba=udrzba)
    for i, t in sorted([(i, f"chyba: {t}") for i, t in chyby] + [(i, f"upozornění: {t}") for i, t in upoz]):
        print(f"{i}: {t}")
    if udrzba:
        v = plan["velikost"]
        velikost = ("velikost běhu nejde přečíst" if v is None else
                    f"várek čitelnosti nejvýš {v['citelnost']}, várek oprav nejvýš {v['opravy']} "
                    + ("(výchozí, řádek Velikost běhu chybí)" if v["radek"] is None else "(řádek Velikost běhu)"))
        print(f"vize-check: chyb {len(chyby)}, upozornění {len(upoz)}; údržba: {velikost}")
        return 1 if chyby else 0
    # Vize bez čitelného řádku Cesta běhu je plná (stejně ji bere setup).
    delka = odhad_delky([o for _, o in plan["odhady"]], plan["cesta"] or "plná")
    zver = plan["zverejneni"]
    flagy = (f"; funkcí za flagem {sum(1 for z in zver if z['hodnota'] == 'za flag')}, "
             f"rovnou {sum(1 for z in zver if z['hodnota'] == 'rovnou')}") if zver else ""
    print(f"vize-check: chyb {len(chyby)}, upozornění {len(upoz)}; součet odhadů {plan['soucet']} ř.; {delka}{flagy}")
    return 1 if chyby else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
