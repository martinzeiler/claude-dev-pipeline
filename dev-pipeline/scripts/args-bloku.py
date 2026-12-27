#!/usr/bin/env python3
"""Args bloků dev-pipeline do souboru: orchestrátor předá bloku jen {cwd, plugin_root, rez, args_file} a první agent
bloku (dev-pipeline:nacteni-args) soubor načte. Workflow skript soubory číst neumí. Soubor nese i stálá pole běhu
z docs/.run-args.json, takže agent opisuje jediný soubor a nic neslučuje.

Proč: args přepisované rukou procházejí kontextem orchestrátora opakovaně a přenášejí chyby mezi řezy. Skript skládá
soubor deterministicky; výsledek bloku PRD čte sám ze souboru běhu Workflow, orchestrátor ho neopisuje.

Použití:
  args-bloku.py stavba  <cwd> <NN> --prd-run <runId> [--doplnit '<json>' | --doplnit @soubor.json]
  args-bloku.py stavba  <cwd> <NN> --prd-vysledek <soubor> [--doplnit …]           (záložní cesta)
  args-bloku.py prd     <cwd> <NN> [--puvodni-run <runId> | --puvodni-vysledek <soubor>] [--doplnit …]
  args-bloku.py kolecko <cwd> [--srovnani] [--doplnit …]
  args-bloku.py rozhodnuti <cwd> --text '<doslovná citace majitele>'
  args-bloku.py prepocet <soubor>
  (stavba, prd i kolecko navíc [--i-kdyz-bezi])

--prd-vysledek / --puvodni-vysledek: soubor .output, na který runtime odkazuje v useknuté notifikaci („full result in
…/tasks/<id>.output“: JSON s polem result), celý výsledek bloku PRD, nebo jen jeho pole stavba.

--puvodni-run uloží z výsledku dřívějšího běhu blok-prd téhož řezu jako `puvodni` jen pole, která blok PRD z předchozího
návratu čte (PUVODNI_POLE: cesty, kritéria, části, e2e_sekce, kontrakt, doklad, odhad, příznaky, cíl, souhrn, popisy lešení
a zápisu, odchylky, hypotézy, čekání, kroky po nasazení, migrace, bezpečnostní dosah, soubory řezu), ve tvaru návratu (pole
pro stavbu v podobjektu `stavba`, nahoře jen to, co stavba nenese); režim zapracování, od_faze "autori". Pole, která blok
nečte (spory, přehled částí, návrh rozdělení, kontrola, fáze, profil …), do `puvodni` nejdou. Blok ve svém návratu krátí
texty uprostřed slova a načítací agent useknuté slovo dopisoval (blok pak skončil na „opis nesedí“): skript proto v textech
`puvodni` useknuté slovo před „…“ odřízne na poslední celé. Orchestrátor předchozí návrat neopisuje.
Pokračování bloku PRD (puvodni, rezim nebo od_faze) bere za základ pole volání z existujícího docs/.prd-NN.json (plan_row,
hypotezy, profil …; bez souboru z args předchozího běhu), aby blok neskončil na „chybí plan_row“; pole režimu z minula
(rezim, nalezy, prd_path, od_faze …) do základu nejdou.
Stálá pole běhu (STALA, včetně vize, produkt a kriticke_cesty_seznam = cesta k seznamu kritických cest projektu od jeho
kořene) patří do docs/.run-args.json: skript je ze stavby z výsledku PRD vynechá (mohla zastarat) a do každého souboru
bloku vloží všechna neprázdná pole docs/.run-args.json; pole souboru (z výsledku PRD, z minulého volání, z --doplnit) mají
přednost. vize z docs/.orchestrator-run jen tehdy, když ji .run-args.json nemá.
Stálé pole `slot` (projekt se zkušebním slotem: běh nasazuje na slot, ne na produkci) je objekt {tabulka, stav, doklad,
jmeno, rezervuj, pust}: `tabulka` (cesta k JSON tabulce slotů od kořene projektu) a `stav` (příkaz stavu slotu) jsou neprázdné řetězce,
`doklad` (vzor cesty dokladů slotu se zástupkou <slot>) a `jmeno` (slot určený tím, kdo běh spouští) volitelné řetězce,
`rezervuj` a `pust` volitelné příkazy rezervace projektu bez jména slotu a větve;
jiný typ, chybějící nebo prázdné povinné pole a neznámý klíč končí kódem 2 (v docs/.run-args.json, v --doplnit i při
prepocet): blok bez čitelného pole by nasazoval jako projekt bez slotu. Tytéž pole čte scripts/dalkove.py (slot vezmi).

Stálé pole `kontrola` (řetězec): příkaz celé kontroly projektu, který jde pustit nad necommitnutým stromem a jehož doklad bere
nasazovací nástroj projektu; brána bloků pak měří jen jím a nasazení ho neopakuje.

Stálé pole `srovnani` {precislovani, obnova_slotu}: příkazy projektu pro scripts/srovnani.py. Do souborů bloků nejde, jen se
tu ověří tvar (jednoduchý příkaz bez zástupky jména slotu, bez --zapis).

Větev bez hlavní větve: v projektu se slotem `stavba` a `kolecko` ověří (scripts/srovnani.py, prekazka), že větev obsahuje
hlavní větev, ta nenese nepushnuté commity a srovnání je dokončené; když ne, args nesloží a skončí kódem 7: nasazení na slot by
brána projektu odmítla. `kolecko --srovnani` (ověření srovnané hotové vize) složí args z commitnutého srovnání: pole srovnani:
{commit, soubory, rezy} = sloučení, soubory v konfliktu a změněné oběma stranami, řezy k ověření (po kolizi migrací všechny řezy
běhu, databáze slotu je nová); k tomu totéž ze srovnání před ním, které nikdo neověřil. Fáze, dluh ani bez_review takový soubor
nenese a --doplnit je nepřidá.

Projekt se slotem nebo s polem kontrola píše PRD, scénáře a nové spory řezu do gitignorované složky docs/.vyhled/ (PRD dalšího
řezu vzniká souběžně se stavbou, jejíž kontrola a nasazení chtějí strom beze změny). `stavba` proto před složením args dokumenty
řezu NN přesune na jejich místo (docs/.vyhled/prd/rez-NN-* → docs/prd/, docs/.vyhled/e2e/rez-NN* → docs/e2e/; soubor, který
není text, beze změny),
docs/.vyhled/vize-spory.md připíše na konec docs/vize-spory.md a v přesunutých souborech i v args nahradí cesty. Druhé volání už
jen srovná cesty. Platí PRD, scénáře a části z výsledku --prd-run: starší verzi z docs/ i soubory řezu, které výsledek nejmenuje,
odloží do docs/reviews/_archiv/rez-NN-verze-<n>/ (leží-li platné PRD už v docs/ a ve složce je jiné, patří tam i scénáře ze složky). Když PRD na žádném z obou míst není, nebo se liší jiný dokument řezu (doklad),
skončí kódem 2 a nic nepřesune. Přesouvá se, jen když v session žádná stavba neběží (kód 6; --i-kdyz-bezi kontrolu vypne).
`kolecko` přesune jen spory. `prd` cesty ze složky, jejichž soubor už leží v docs/, srovná v celém souboru args (zapracování PRD
řezu, jehož stavba už začala, míří na docs/).

Pole `obnova` patří do volání bloku, ne do souboru (--doplnit s ním skončí kódem 2): načítací agent by si ho mohl vymyslet
a obnova by přehrála celou stavbu. Obnova musí nést `pokus` ≥ 1 = číslo PŘERUŠENÉHO pokusu (`pokusy` z návratu
zastaveného bloku; bez návratu číslo z labelu posledního agenta), nikdy +1: blok ten pokus dokončí a od něj čísluje
pokusy, labely a reporty, aby nepřepsal reporty dřívějších pokusů. Další klíče obnovy: `od_faze`, `znacka`,
`bez_cache` (true/false; true jen po aktualizaci pluginu nebo změně args, blok pak cache Workflow nevěří), `app_pristup`
(nové pokyny k prostředí jen pro fáze od od_faze; `.run-args.json` ani cesta k args se při obnově nemění, cache by minula),
`rozhodnuti_majitele` (přidají se k seznamu, nenahrazují ho), `pokyn_orchestratora` (provozní pokyn, netiskne se jako rozhodnutí
majitele, do 1 500 znaků), `jen_kriteria` (jen kolečko: přeměří jmenovaná kritéria, ostatní verdikty převezme z minulého kola);
neznámý klíč skript odmítne. `app_pristup` (v --doplnit, v obnově i v docs/.run-args.json) nad
1 500 znaků skončí kódem 2: nasazovací pokyny patří do runbooku projektu, args nesou odkaz a tajemství prostředí.
Pole s prázdnou hodnotou (null, "", [], {}) se do
souboru nepíšou (kromě rez); `_pole` je seřazený seznam klíčů sloučeného souboru (bez prázdných hodnot): blok podle něj
pozná, že načítací agent pole vynechal nebo přidal. `_delky` nese ke každému poli délku kompaktního JSON (ensure_ascii=False, bez
mezer) v UTF-16 jednotkách: blok ji porovná s JSON.stringify a pozná opis s jiným obsahem.

`deploy_podminky` v --doplnit stavby: pole objektů {popis, kontrola, pravidlo, plati}; jde přímo do zadání deploye. Nepovinné
`plati` je "vzdy" (nesplněná podmínka znamená odklad; platí i bez pole, skript ho nedoplňuje) nebo "pri-zasahu" (podmínka
omezuje, co nasazení smí udělat: odklad jen s doloženým zásahem). Jiný tvar nebo jiná hodnota `plati` skončí kódem 2.

Běžící blok: když v session běhu (session_id z docs/.orchestrator-run) právě běží blok téhož typu pro týž řez (u kolečka
jakékoli kolečko), skript args nesloží a skončí kódem 6: druhý běh téhož řezu by přepisoval tentýž strom (typicky po
compactu mezi spuštěním bloku a zápisem jeho task id do handoffu). Běžící bloky a jejich řez (z labelů agentů, jinak
z args běhu) zná scripts/co-dela.sh --bezici; blok bez známého řezu se nepočítá. Blok bez stavového souboru se počítá
vždy, i zombie (journal i agenti mlčí přes 2 h): stejně vypadá blok, který stojí na usage limitu a po resetu pokračuje, takže
hláška jen řekne, co ověřit. --i-kdyz-bezi kontrolu vypne (blok zastavený nebo spadlý bez stavového souboru).

kolecko: commity bez review (pole bez_review v docs/.vysledek-stavba-NN.json a docs/.vysledek-stavba-NN-zastaveno.json,
[{rez, commit, popis}], každý commit jednou) skript zapíše do souboru kolečka jako bez_review; --doplnit je smí přepsat.
Dluh jen z běhu (1.13.0): z docs/.orchestrator-run vezme start_commit a zapíše dluh: "beh" a od_commitu: <hash> (vlna dluhu
pak bere jen položky follow-ups vzniklé v běhu); --doplnit je smí přepsat (dluh: "vse" = dluh všech vizí). Marker bez
start_commit (starší setup, spuštění mimo běh): pole nezapíše a vypíše řádek „pozor:“, blok bez pole dluh bere vše.
dluh: "beh" bez od_commitu, od_commitu, které není hash (7 až 40 šestnáctkových znaků), a jiná hodnota dluh skončí
kódem 2. `faze` (jen v --doplnit kolečka): neprázdný seznam z hodnot thermo, kolo 1, dluh, bezpecnost; neznámá hodnota
nebo prázdný seznam skončí kódem 2 (bez pole běží všechny fáze). Běh na lehké cestě (řádek cesta v docs/handoff.md, bez
něj cesta v markeru) bez `faze` dostane řádek „pozor:“.

Údržbový běh (marker nese cesta: "udrzba"): skript do souboru kolečka sám zapíše faze: ["dluh", "bezpecnost"],
dluh: "vse" (bez od_commitu), rezim: "udrzba" a z řádku `**Velikost běhu:** čitelnost <N> várek, opravy <M> várek`
v dokumentu údržby (marker.vize, jinak docs/udrzba.md) varky_citelnosti a varky_dluhu; bez řádku je nezapíše a blok bere
své stropy. Řádek čte funkce velikost_behu ze scripts/vize-check.py; řádek v jiném tvaru nebo mimo rozsah a dokument, který
nejde přečíst, končí kódem 2. --doplnit smí všechna pole přepsat. `rezim` jiný než "udrzba" a varky_citelnosti nebo
varky_dluhu, které nejsou celé číslo 0 až 5 a 0 až 3, končí kódem 2.

`hypotezy.nasazeni` v --doplnit stavby a kolečka: pokyny orchestrátora k nasazení (řetězec do 1 500 znaků, jde do zadání
deploye doslova; ve stavbě se slučuje s hypotezy z bloku PRD); jiný typ nebo delší text skončí kódem 2.
Kolečko bere jen objekt {text, nasazeni}: `text` (řetězec do 2 000 znaků) jde do zadání code-review a E2E jako přednostní
nález orchestrátora. Pole, řetězec i jiný klíč skončí kódem 2 s ukázkou: blok by je nenačetl a skončil na „opis nesedí“.

prepocet: po ruční úpravě souboru args (docs/.stavba-NN.json, docs/.prd-NN.json, docs/.kolecko.json) přepočítá `_pole`
a `_delky` nad tím, co soubor nese; prázdné hodnoty vypustí a tvar polí ověří stejně jako při skládání (obnova v souboru,
app_pristup a hypotezy.nasazeni nad stropem, slot, deploy_podminky, u kolečka faze a dluh končí kódem 2 a soubor zůstane, jak byl).
Nic neslučuje a stálá pole z docs/.run-args.json nedoplňuje.

Zpětné lomítko v textu --doplnit (a při prepocet kdekoli v souboru): soubor se zapíše a pod řádkem výstupu stojí
„pozor: … zpětné lomítko v poli <pole>“. V JSON se lomítko zdvojuje a načítací agent ho při opisu snadno ztratí nebo zdvojí,
blok pak skončí na „opis nesedí“; text přepiš bez něj (cesty s lomítkem /).

rozhodnuti: rozhodnutí majitele, které mění provoz běhu, připíše do docs/.run-args.json (pole rozhodnuti_majitele, položka
"<YYYY-MM-DD HH:MM> <citace>"); platí od dalšího složeného souboru args (soubor bloku ho nese jako stálé pole). Orchestrátor JSON ručně nepřepisuje.
Nad strop 8 000 znaků skript vypíše, kolik nejstarších položek bloky nedostanou (vypadnou po celých položkách).

Výstup: docs/.stavba-NN.json, docs/.prd-NN.json, docs/.kolecko.json; na stdout jeden řádek (cesta, velikost, pole),
obsah nevypisuje; pod ním případné řádky „pozor: …“ (soubor je zapsaný, řádek říká, co ověřit).
Návratové kódy: 0 zapsáno; 2 špatné argumenty nebo nevalidní JSON; 3 výsledek bloku PRD nenalezen nebo nedokončený
(vypíše záložní cestu); 4 výsledek patří jinému řezu; 5 výsledek bloku PRD není schválené PRD pro stavbu (ok: false, konec
po architektovi s návrhem rozdělit řez, bez prd_path); 6 blok téhož řezu v session běží; 7 větev neobsahuje hlavní větev,
nejdřív srovnání (skills/orchestrate/SROVNANI.md).
"""
import glob
import importlib.util
import json
import os
import re
import subprocess
import sys
from datetime import datetime

STALA = ("app_pristup", "runbook", "deploy_mode", "deploy_okno", "ne_cile", "mapa_vize", "vize", "produkt",
         "rozhodnuti_majitele", "rychle_kontroly", "kriticke_cesty_seznam", "kontrola", "slot")
# Pole args stavby, která dává blok PRD (výsledek bez pole `stavba` = blok před 1.6.0).
ZE_STAVBY = ("prd_path", "e2e_path", "casti", "kontrakt_potreba", "e2e_sekce", "doklad_pred", "kriteria",
             "runtime_dopad", "oblasti", "casti_nad_stropem", "profil", "prd_lehke", "nove_pojmy", "bezpecnostni_dosah")
# Pole předchozího návratu bloku PRD, která blok v pokračování čte (workflows/blok-prd.js, `pu.<pole>`; pu = návrat
# přeložený jeho podobjektem stavba; spec 1.13.0, E1). Texty, které návrat krátí funkcí kratce (cil, souhrn, lesen_popis,
# zapis_popis, odchylky_od_planu, doklad_popis), zůstávají: pokračování od autorů je vrací orchestrátorovi (podle
# zapis_popis rozhoduje o zastavení) a useknuté slovo řeší cele_slovo. migrace, bezpecnostni_dosah a soubory_rezu nese
# návrat od 1.13.0.
PUVODNI_POLE = ("prd_path", "e2e_path", "cil", "kriteria", "souhrn", "casti", "e2e_sekce", "kontrakt_potreba",
                "kontrakt_odhad_radku", "doklad_pred", "doklad_popis", "odhad_radku", "cekani", "kroky_po_nasazeni",
                "lesen", "lesen_popis", "zapis_do_ziveho", "zapis_popis", "runtime_dopad", "nove_ui_plochy",
                "pokryte_body_vize", "odchylky_od_planu", "oblasti", "hypotezy", "hypotezy_pro_stavbu",
                "migrace", "bezpecnostni_dosah", "soubory_rezu")
# Pole volání bloku PRD, která pokračování (zapracování, od_faze "autori") přebírá z minulého volání téhož řezu. Šablony
# skillu je neopakují; bez plan_row blok skončí „chybí args“ (code-review 1.6.0, N2).
VOLANI_PRD = ("plan_row", "stav_po_minulem", "hypotezy", "follow_ups", "profil", "prd_lehke", "kontrakt_prd", "kontrakt_rez")


def chyba(kod, text):
    print(f"args-bloku: {text}", file=sys.stderr)
    sys.exit(kod)


def nn(x):
    s = str(x).strip()
    return s.zfill(2) if s.isdigit() else s


def nacti_json(text, odkud):
    if text.startswith("@"):
        try:
            with open(text[1:], encoding="utf-8") as f:
                text = f.read()
        except OSError as e:
            chyba(2, f"{odkud}: soubor {text[1:]} nejde přečíst ({e})")
    try:
        return json.loads(text)
    except ValueError as e:
        chyba(2, f"{odkud}: nevalidní JSON ({e})")


def sloucit(zaklad, navic):
    """Slovníky se slučují do hloubky (hypotezy z bloku PRD + hypotezy.text orchestrátora), ostatní hodnoty navic přepíše."""
    out = dict(zaklad)
    for k, v in navic.items():
        out[k] = sloucit(out[k], v) if isinstance(v, dict) and isinstance(out.get(k), dict) else v
    return out


def koren_projektu():
    return os.environ.get("DEV_PIPELINE_TRANSCRIPTS") or os.path.join(
        os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude"), "projects")


def marker_behu(cwd):
    """Marker běhu docs/.orchestrator-run jako slovník (píše ho orchestrate-setup.sh); prázdný, když chybí nebo nejde číst."""
    try:
        with open(os.path.join(cwd, "docs", ".orchestrator-run"), encoding="utf-8") as f:
            m = json.load(f)
    except (OSError, ValueError):
        return {}
    return m if isinstance(m, dict) else {}


def sid_behu(cwd):
    return str(marker_behu(cwd).get("session_id") or "")


CESTA_HANDOFFU = re.compile(r"^cesta:\s*(lehká|plná|údržba)(?![\w-])\s*(.*)$", re.I)
CESTY = {"lehká": "lehka", "plná": "plna", "údržba": "udrzba"}


def cesta_handoffu(cwd):
    """(cesta, dovětek) z řádku „cesta: lehká | plná | plná (od <datum>: <důvod>) | údržba“ v docs/handoff.md; cesta je
    "lehka", "plna", "udrzba", nebo "" bez řádku (handoff bez řádku je plná cesta, to rozhoduje volající)."""
    try:
        with open(os.path.join(cwd, "docs", "handoff.md"), encoding="utf-8") as f:
            for l in f:
                if l.startswith("## "):
                    break   # řádek stojí v hlavičce pod „stav běhu:“, ne v sekcích
                m = CESTA_HANDOFFU.match(l.strip())
                if m:
                    return CESTY[m.group(1).lower()], m.group(2).strip()
    except OSError:
        pass
    return "", ""


def adresar_session(cwd):
    """Adresář session běhu (<projekty>/<slug>/<session_id>); prázdný, když marker nebo adresář chybí."""
    sid = sid_behu(cwd)
    if not sid:
        return ""
    nalez = [d for d in glob.glob(os.path.join(glob.escape(koren_projektu()), "*", glob.escape(sid))) if os.path.isdir(d)]
    return nalez[0] if nalez else ""


def soubor_behu(cwd, run_id):
    koren = koren_projektu()
    jmena = [run_id] if run_id.startswith("wf_") else [run_id, "wf_" + run_id]
    sid = sid_behu(cwd)
    for sezeni in ([sid] if sid else []) + ["*"]:
        for j in jmena:
            nalez = glob.glob(os.path.join(glob.escape(koren), "*", sezeni if sezeni != "*" else "*", "workflows", j + ".json"))
            if nalez:
                return nalez[0]
    return ""


ZALOHA = ("záložní cesta: notifikace bloku PRD odkazuje na plný výsledek („full result in …/tasks/<id>.output“); spusť "
          "args-bloku.py stavba <cwd> <NN> --prd-vysledek <ta cesta>. Jen když notifikace výsledek neusekla (odkaz nemá), "
          "zapiš výsledek heredocem do docs/.prd-vysledek-NN.json a dej tu cestu")


def rozbal(v):
    """Soubor .output Workflow tasku ({summary, agentCount, logs, result, …}) → result; jiný objekt beze změny."""
    if isinstance(v, dict) and isinstance(v.get("result"), dict) and any(k in v for k in ("logs", "agentCount", "workflowProgress", "totalTokens")):
        return v["result"]
    return v


def stavba_z_vysledku(r, NN):
    if not isinstance(r, dict):
        chyba(3, f"výsledek bloku PRD není objekt; {ZALOHA}")
    rr = r.get("rez")
    if rr is None and isinstance(r.get("stavba"), dict):
        rr = r["stavba"].get("rez")
    if rr is not None and nn(rr) != NN:
        chyba(4, f"výsledek bloku PRD patří řezu {nn(rr)}, ne řezu {NN}")
    # Jen schválitelné PRD jde stavbě (code-review 1.6.0, N5): neúspěšný blok by zapsal args jen s prd_path a velký řez by se
    # stavěl jako malý; konec po architektovi s návrhem rozdělit řez ještě nemá autory částí ani kontrolu.
    if r.get("ok") is False:
        chyba(5, f"blok PRD skončil ok: false ({str(r.get('duvod') or '')[:200]}); stavbu nespouštěj, řeš selhání bloku PRD")
    if r.get("faze") == "architekt":
        chyba(5, "výsledek je z konce po architektovi (návrh rozdělit řez); po rozhodnutí pusť blok PRD znovu "
                 "(od_faze autori) a stavbu skládej z runId toho běhu")
    if isinstance(r.get("stavba"), dict):
        if not r["stavba"].get("prd_path"):
            chyba(5, "pole stavba nemá prd_path; výsledek bloku PRD není úplný")
        s = dict(r["stavba"])
        if "profil" not in s and r.get("profil"):
            s["profil"] = r["profil"]
        # Bezpečnostní dosah určil architekt PRD (1.13.0): stavba ho nese dál, i když ho výsledek má jen nahoře.
        if "bezpecnostni_dosah" not in s and isinstance(r.get("bezpecnostni_dosah"), dict):
            s["bezpecnostni_dosah"] = r["bezpecnostni_dosah"]
        return s, ""
    if "prd_path" not in r:
        chyba(3, f"výsledek nemá pole stavba ani prd_path (není to výsledek bloku PRD?); {ZALOHA}")
    s = {k: r[k] for k in ZE_STAVBY if k in r}
    if isinstance(r.get("hypotezy_pro_stavbu"), dict):
        s["hypotezy"] = r["hypotezy_pro_stavbu"]
    return s, " (stavba sestavena z polí výsledku: starší tvar výsledku bloku PRD bez pole stavba)"


ZALOHA_PUVODNI = ("záložní cesta: --puvodni-vysledek <cesta .output z notifikace toho bloku PRD> (soubor s celým výsledkem)")


def nacti_beh(cwd, run_id, NN, co):
    """Výsledek dokončeného běhu Workflow ze souboru wf_*.json (a args běhu); kontrola stavu a řezu."""
    zaloha = ZALOHA if co == "--prd-run" else ZALOHA_PUVODNI
    p = soubor_behu(cwd, run_id)
    if not p:
        chyba(3, f"{co}: soubor běhu Workflow {run_id} nenalezen; {zaloha}")
    beh = nacti_json("@" + p, p)
    if not isinstance(beh, dict):
        chyba(3, f"{co}: soubor běhu {p} nenese objekt; {zaloha}")
    if beh.get("status") != "completed":
        chyba(3, f"{co}: běh {run_id} má stav {beh.get('status')!r}, ne completed; {zaloha}")
    jmeno = str(beh.get("workflowName") or "")
    if jmeno and "blok-prd" not in jmeno:
        chyba(3, f"{co}: běh {run_id} je {jmeno}, ne blok-prd")
    return beh.get("result"), beh.get("args")


def nacti_vysledek(cesta, co):
    v = rozbal(nacti_json("@" + cesta, co))
    if not isinstance(v, dict):
        chyba(2, f"{co}: soubor musí nést JSON objekt")
    return v


def cele_slovo(v):
    """Text, který blok zkrátil uprostřed slova („… tabulce objedn…“), končí posledním celým slovem („… tabulce …“):
    načítací agent useknuté slovo dopisuje. Projde seznamy a slovníky do hloubky; ostatní hodnoty nechá."""
    if isinstance(v, str):
        if len(v) > 1 and v.endswith("…") and (v[-2].isalnum() or v[-2] == "_"):
            telo = v[:-1]
            i = max(telo.rfind(z) for z in " \t\n")
            if i >= 0:
                return telo[:i].rstrip() + " …"
        return v
    if isinstance(v, list):
        return [cele_slovo(x) for x in v]
    if isinstance(v, dict):
        return {k: cele_slovo(x) for k, x in v.items()}
    return v


def zuz_puvodni(r):
    """Předchozí návrat bloku PRD zúžený na pole, která blok čte: tvar návratu zůstává (pole stavby v `stavba`), nahoře
    jen pole, která stavba nenese (blok skládá pu = {…návrat, …návrat.stavba}, stavba má přednost)."""
    st = r.get("stavba") if isinstance(r.get("stavba"), dict) else None
    out = {"rez": r["rez"]} if r.get("rez") is not None else {}
    stavba = {k: st[k] for k in PUVODNI_POLE if k in st} if st is not None else {}
    for k in PUVODNI_POLE:
        if k in r and k not in stavba:
            out[k] = r[k]
    if st is not None:
        out["stavba"] = stavba
    return cele_slovo(out)


def lomitka(v, kde=""):
    """Cesty polí (a.b[2]), jejichž text nese zpětné lomítko."""
    if isinstance(v, str):
        return [kde or "(text)"] if "\\" in v else []
    if isinstance(v, list):
        return [x for i, y in enumerate(v) for x in lomitka(y, f"{kde}[{i}]")]
    if isinstance(v, dict):
        return [x for k, y in v.items() for x in lomitka(y, f"{kde}.{k}" if kde else str(k))]
    return []


def pozor_lomitka(v, odkud):
    kde = lomitka(v)
    if not kde:
        return []
    return [f"{odkud} nese zpětné lomítko v poli {', '.join(kde[:5])}{f' a {len(kde) - 5} dalších' if len(kde) > 5 else ''}: "
            "v souboru args se zdvojuje a načítací agent ho při opisu snadno ztratí nebo zdvojí (blok pak skončí na „opis "
            "nesedí“); přepiš text bez něj (cesty s lomítkem /) a slož soubor znovu"]


def zaklad_volani(cwd, NN, args_behu):
    """Pole volání bloku PRD z minula: docs/.prd-NN.json téhož řezu, jinak args předchozího běhu (přímo, nebo jeho args_file)."""
    zdroje = [os.path.join(cwd, "docs", f".prd-{NN}.json")]
    if isinstance(args_behu, dict):
        if args_behu.get("args_file"):
            af = str(args_behu["args_file"])
            zdroje.append(af if os.path.isabs(af) else os.path.join(cwd, af))
        elif any(k in args_behu for k in VOLANI_PRD):
            zdroje.append(args_behu)
    for z in zdroje:
        if isinstance(z, dict):
            d = z
        else:
            try:
                with open(z, encoding="utf-8") as f:
                    d = json.load(f)
            except (OSError, ValueError):
                continue
        if not isinstance(d, dict) or (d.get("rez") is not None and nn(d["rez"]) != NN):
            continue
        return {k: d[k] for k in VOLANI_PRD if k in d}
    return {}


BLOK = {"stavba": "blok-stavby", "prd": "blok-prd", "kolecko": "blok-kolecko"}


def bezici_blok(cwd, druh, NN):
    """Běžící blok téhož typu a řezu (NN None = kteréhokoli řezu) podle co-dela.sh --bezici, jinak None. Bez session nebo s nečitelným výstupem kontrola
    mlčí: nespuštěný blok nemá co přepsat, a selhaný dotaz nesmí zastavit běh."""
    sess = adresar_session(cwd)
    if not sess:
        return None
    skript = os.path.join(os.path.dirname(os.path.abspath(__file__)), "co-dela.sh")
    try:
        out = subprocess.run(["bash", skript, "--session", sess, "--bezici"], cwd=cwd, capture_output=True, text=True,
                             timeout=60).stdout
        bezici = json.loads(out)
    except (OSError, ValueError, subprocess.SubprocessError):
        return None
    for b in bezici if isinstance(bezici, list) else []:
        if not isinstance(b, dict) or b.get("name") != BLOK[druh]:
            continue
        if druh == "kolecko" or NN is None or (b.get("rez") and nn(b["rez"]) == NN):
            return b
    return None


VYHLED = "docs/.vyhled/"


def konecny(text):
    return text.replace(VYHLED, "docs/")


def srovnej_cesty(cwd, data):
    """Cesty dokumentů řezů, které se ze složky výhledu už přesunuly do docs/, v celých args. Dokument, který ve složce
    ještě leží, si cestu nechá."""
    def cesta(m):
        nova = konecny(m.group(0))
        return m.group(0) if os.path.exists(os.path.join(cwd, m.group(0))) or not os.path.exists(os.path.join(cwd, nova)) else nova
    return json.loads(re.sub(re.escape(VYHLED) + r"(?:prd|e2e)/[\w.-]*\w", cesta, json.dumps(data, ensure_ascii=False)))


def over_bez_stavby(cwd, co, i_kdyz_bezi):
    b = None if i_kdyz_bezi else bezici_blok(cwd, "stavba", None)
    if b:
        chyba(6, f"stavba řezu {b.get('rez') or '?'} v session běží ({b.get('wf')}): přesun {co} do docs/ by jí změnil strom pod "
                 "kontrolou a nasazením. Počkej na její konec; když opravdu neběží (spadlá bez stavového souboru), spusť znovu "
                 "s --i-kdyz-bezi")


def soubory_sporu(cwd):
    """Neprázdné spory ve složce výhledu: zbytky přesunu, který spadl uprostřed (*.presun-<pid>), a za nimi nový soubor."""
    spory = os.path.join(cwd, "docs", ".vyhled", "vize-spory.md")
    return [z for z in sorted(glob.glob(glob.escape(spory) + ".presun-*")) + [spory] if os.path.isfile(z) and os.path.getsize(z) > 0]


def ma_spory(cwd):
    return bool(soubory_sporu(cwd))


def presun_spory(cwd):
    for z in soubory_sporu(cwd):
        stranou = z
        if z.endswith("vize-spory.md"):
            # Přejmenování před čtením: souběžný blok PRD dalšího řezu mezitím připisuje do nového souboru, ne do přečteného.
            stranou = f"{z}.presun-{os.getpid()}"
            os.rename(z, stranou)
        with open(stranou, encoding="utf-8") as f:
            obsah = konecny(f.read()).strip()
        if obsah:
            with open(os.path.join(cwd, "docs", "vize-spory.md"), "a", encoding="utf-8") as f:
                f.write(f"\n{obsah}\n")
        os.remove(stranou)
    return "nové spory do docs/vize-spory.md"


def dokumenty_rezu(slozka, NN):
    """Soubory řezu NN ve složce: rez-05 nesmí vzít rez-05b ani rez-050, za číslem stojí pomlčka nebo přípona."""
    return [z for z in sorted(glob.glob(os.path.join(glob.escape(slozka), f"rez-{NN}*")))
            if re.fullmatch(rf"rez-{re.escape(NN)}([-.].*)", os.path.basename(z)) and os.path.isfile(z)]


def presun_vyhled(cwd, NN, data, i_kdyz_bezi):
    """Dokumenty řezu ze složky výhledu na jejich místo v docs/ a cesty v args → (data, poznámka)."""
    slozka = os.path.join(cwd, "docs", ".vyhled")
    docs = os.path.join(cwd, "docs")
    zdroje = {pod: dokumenty_rezu(os.path.join(slozka, pod), NN) for pod in ("prd", "e2e")}
    prd = str(data.get("prd_path") or "")
    spory = ma_spory(cwd)
    if not any(zdroje.values()) and not spory and VYHLED not in json.dumps(data, ensure_ascii=False):
        return data, ""
    # Dokumenty, které jmenuje výsledek bloku PRD: jen ty jsou platná verze.
    platne = {os.path.basename(prd)} | {
        os.path.basename(str(c.get("prd_path") or f"rez-{NN}-cast-{c.get('id')}.md")) for c in data.get("casti") or [] if isinstance(c, dict)}
    presuny = [(z, os.path.join(docs, "prd", os.path.basename(z))) for z in zdroje["prd"] if os.path.basename(z) in platne]
    archiv = [z for z in zdroje["prd"] if os.path.basename(z) not in platne]
    if archiv and not presuny and prd and os.path.exists(os.path.join(docs, "prd", os.path.basename(prd))):
        # Platné PRD už je v docs/ a ve složce leží jen jiné (z bloku, který neplatí): scénáře vedle něj patří k němu.
        cizi = [z for z in zdroje["e2e"] if os.path.basename(z) == f"rez-{NN}.md"]
        archiv += cizi
        zdroje["e2e"] = [z for z in zdroje["e2e"] if z not in cizi]
    presuny += [(z, os.path.join(docs, "e2e", os.path.basename(z))) for z in zdroje["e2e"]]
    nove = {}
    for z, c in presuny:
        with open(z, "rb") as f:
            nove[c] = f.read()
        try:
            nove[c] = konecny(nove[c].decode("utf-8")).encode("utf-8")
        except UnicodeDecodeError:
            pass   # snímek nebo jiný netextový soubor: přesune se, jak je
        if os.path.exists(c):
            with open(c, "rb") as f:
                stejny = f.read() == nove[c]
            if not stejny and os.path.dirname(c).endswith("e2e") and os.path.basename(c) != f"rez-{NN}.md":
                chyba(2, f"{os.path.relpath(z, cwd)} a {os.path.relpath(c, cwd)} se liší: nevím, která verze dokladu řezu {NN} "
                         "platí; srovnej je (jednu smaž) a spusť znovu")
            if not stejny:
                archiv.append(c)
    if any(os.path.dirname(c).endswith("prd") for c in nove):
        archiv += [c for c in dokumenty_rezu(os.path.join(docs, "prd"), NN) if os.path.basename(c) not in platne]
    if VYHLED in prd or archiv:
        # Cestu psal agent: smí nést dvojité lomítko nebo symlink, proto se porovnávají skutečné cesty.
        cil = os.path.realpath(os.path.join(cwd, konecny(prd)))
        if cil not in {os.path.realpath(c) for c in nove} and not os.path.exists(cil):
            chyba(2, f"PRD řezu {NN} není v {VYHLED}prd/ ani na místě ({os.path.relpath(cil, os.path.realpath(cwd))}); stavbu nespouštěj")
    if presuny or archiv or spory:
        over_bez_stavby(cwd, f"dokumentů řezu {NN}", i_kdyz_bezi)
    co = []
    if archiv:
        n = 1
        while os.path.exists(os.path.join(docs, "reviews", "_archiv", f"rez-{NN}-verze-{n}")):
            n += 1
        kam = os.path.join(docs, "reviews", "_archiv", f"rez-{NN}-verze-{n}")
        for z in archiv:
            # docs/ a složka výhledu zvlášť: táž část smí mít starou verzi v obou
            cil = os.path.join(kam, os.path.relpath(z, docs).lstrip("."))
            os.makedirs(os.path.dirname(cil), exist_ok=True)
            os.rename(z, cil)
        co.append(f"starší verze ({', '.join(os.path.relpath(z, docs) for z in archiv)}) do {os.path.relpath(kam, cwd)}/")
    for z, c in presuny:
        os.makedirs(os.path.dirname(c), exist_ok=True)
        with open(c, "wb") as f:
            f.write(nove[c])
        os.remove(z)
    co = [os.path.relpath(c, cwd) for _, c in presuny] + ([presun_spory(cwd)] if spory else []) + co
    return json.loads(konecny(json.dumps(data, ensure_ascii=False))), f" (z {VYHLED} přesunuto: {', '.join(co)})" if co else ""


VYSLEDEK_STAVBY = re.compile(r"\.vysledek-stavba-([0-9]+[a-z]?)(-zastaveno)?\.json$")


def bez_review_z_vysledku(cwd):
    """[{rez, commit, popis}] z pole bez_review souborů výsledku stavby (docs/.vysledek-stavba-NN.json i -zastaveno.json:
    trvalý zdroj přes všechny sessions běhu) podle řezu, každý commit jednou."""
    soubory = []
    for p in glob.glob(os.path.join(glob.escape(os.path.join(cwd, "docs")), ".vysledek-stavba-*.json")):
        m = VYSLEDEK_STAVBY.search(os.path.basename(p))
        if m:
            soubory.append(((int(re.sub(r"\D", "", m.group(1))), m.group(1), bool(m.group(2))), p))
    zdroje = []
    for (_, nazev, _), p in sorted(soubory):
        try:
            with open(p, encoding="utf-8") as f:
                d = json.load(f)
        except (OSError, ValueError):
            continue
        if isinstance(d, dict) and isinstance(d.get("bez_review"), list):
            zdroje.append((nn(d.get("rez") or nazev), d["bez_review"]))
    out, videne = [], set()
    for rez, xs in zdroje:
        for x in xs:
            c = str(x.get("commit") or "").strip() if isinstance(x, dict) else ""
            if c and c not in videne:
                videne.add(c)
                out.append({"rez": rez, "commit": c, "popis": str(x.get("popis") or "").strip()[:400]})
    return out


def prazdne(v):
    """Hodnota, která se do souboru args nepíše: blok ji čte stejně jako chybějící pole."""
    return v is None or (isinstance(v, (str, list, dict)) and len(v) == 0)


APP_PRISTUP_MAX = 1500
POKYN_MAX = 1500
NASAZENI_MAX = 1500              # hypotezy.nasazeni: pokyny orchestrátora k nasazení, stejná mez jako app_pristup
HYPOTEZY_TEXT_MAX = 2000         # hypotezy.text kolečka: přednostní nálezy orchestrátora do zadání code-review a E2E
FAZE_KOLECKA = ("thermo", "kolo 1", "dluh", "bezpecnost")   # args kolečka `faze`; bez pole běží všechny
DLUH = ("beh", "vse")            # args kolečka `dluh`: položky follow-ups vzniklé v běhu, nebo všech vizí
ROZHODNUTI_STROP = 8000
PLATI = ("vzdy", "pri-zasahu")   # deploy_podminky[].plati; bez pole platí podmínka vždy (výchozí řeší blok stavby)
OBNOVA_KLICE = ("od_faze", "znacka", "pokus", "bez_cache", "app_pristup", "rozhodnuti_majitele", "pokyn_orchestratora", "jen_kriteria")
# Stálé pole `slot`: tabulka slotů projektu a příkaz stavu slotu povinně, vzor dokladů slotu, určený slot a příkazy
# rezervace volitelně. Za příkazy připojuje jméno slotu a větev scripts/dalkove.py.
SLOT_POVINNE = ("tabulka", "stav")
SLOT_REZERVACE = ("rezervuj", "pust")
SLOT_VOLITELNE = ("doklad", "jmeno") + SLOT_REZERVACE
SROVNANI_PRIKAZY = ("precislovani", "obnova_slotu")   # stálé pole `srovnani`: příkazy projektu pro scripts/srovnani.py
SLOZENY_PRIKAZ = re.compile(r"[;&|<>`]|\$\(")


def delka_utf16(s):
    return len(s.encode("utf-16-le", "surrogatepass")) // 2


def bez_celych_float(v):
    """1.0 je v JSON.stringify 1: délka musí sedět s tím, co blok po opisu spočítá."""
    if isinstance(v, float) and v.is_integer():
        return int(v)
    if isinstance(v, list):
        return [bez_celych_float(x) for x in v]
    if isinstance(v, dict):
        return {k: bez_celych_float(x) for k, x in v.items()}
    return v


def delka_json(v):
    """Délka kompaktního JSON v UTF-16 jednotkách: přesně JSON.stringify(v).length v bloku."""
    return delka_utf16(json.dumps(bez_celych_float(v), ensure_ascii=False, separators=(",", ":")))


def delka_merna(v):
    """False, když hodnota nese číslo, které Python a JS zapíší jinak (exponent, nad 2^53, NaN): takové pole se délkou nekontroluje."""
    if isinstance(v, bool):
        return True
    if isinstance(v, int):
        return abs(v) <= 2 ** 53
    if isinstance(v, float):
        if v != v or v in (float("inf"), float("-inf")):
            return False
        return abs(v) <= 2 ** 53 if v.is_integer() else "e" not in repr(v)
    if isinstance(v, list):
        return all(delka_merna(x) for x in v)
    if isinstance(v, dict):
        return all(delka_merna(x) for x in v.values())
    return True


def vypadne_rozhodnuti(seznam):
    """Kolik nejstarších položek blok nedostane: stejný výpočet jako normRozhodnuti v blocích."""
    delka, vybrano = 0, 0
    for x in reversed([str(y).strip() for y in seznam if str(y).strip()]):
        d = delka_utf16(x) + (3 if vybrano else 0)
        if vybrano and delka + d > ROZHODNUTI_STROP:
            break
        delka += d
        vybrano += 1
    return len([y for y in seznam if str(y).strip()]) - vybrano


def over_app_pristup(v, odkud):
    """app_pristup nad strop je chyba, ne tiché useknutí: nasazovací pokyny patří do runbooku projektu."""
    if isinstance(v, str) and len(v) > APP_PRISTUP_MAX:
        chyba(2, f"{odkud}: app_pristup má {len(v)} znaků, strop je {APP_PRISTUP_MAX}; nasazovací pokyny patří do runbooku "
                 "projektu (runbook), args nesou jen odkaz na něj a tajemství prostředí; zkrať a spusť znovu")


def over_kontrola(v, odkud):
    """Stálé pole kontrola: příkaz celé kontroly projektu jako neprázdný jednořádkový řetězec do 300 znaků."""
    if v is None or v == "":
        return
    if not isinstance(v, str) or not v.strip() or "\n" in v or len(v) > 300:
        chyba(2, f"kontrola ({odkud}) musí být jeden příkaz (řetězec do 300 znaků na jednom řádku)")
    if SLOZENY_PRIKAZ.search(v):
        # fronta-tezkych.sh pozná jen jeden příkaz: složený by běžel mimo ni nebo se stropem procesů
        chyba(2, f"kontrola ({odkud}) musí být jediný příkaz bez &&, ;, roury a přesměrování; víc kroků slož do skriptu projektu")


def over_slot(v, odkud):
    """Stálé pole slot: podle něj bloky nasazují na zkušební slot a scripts/dalkove.py slot bere. Jiný tvar je chyba, ne
    tiché vynechání: blok bez čitelného pole by nasazoval jako projekt bez slotu."""
    if v is None:
        return
    klice = SLOT_POVINNE + SLOT_VOLITELNE
    if not isinstance(v, dict):
        chyba(2, f"{odkud}: slot musí být objekt {{{', '.join(klice)}}} (tabulka slotů projektu a příkaz stavu slotu), ne "
                 f"{json.dumps(v, ensure_ascii=False)[:80]}; projekt bez slotu pole nemá")
    cizi = sorted(str(k) for k in v if k not in klice)
    if cizi:
        chyba(2, f"{odkud}: slot nese neznámé klíče {', '.join(cizi)}; povolené: {', '.join(klice)}")
    for k in SLOT_POVINNE:
        if not (isinstance(v.get(k), str) and v[k].strip()):
            chyba(2, f"{odkud}: slot.{k} musí být neprázdný řetězec (tabulka = cesta k JSON tabulce slotů od kořene projektu, "
                     "stav = příkaz stavu slotu, za který se připojí jméno slotu)")
    for k in SLOT_VOLITELNE:
        if k in v and not isinstance(v[k], str):
            chyba(2, f"{odkud}: slot.{k} musí být řetězec (doklad = vzor cesty dokladů slotu se zástupkou <slot>, jmeno = slot "
                     "určený tím, kdo běh spouští, rezervuj a pust = příkazy rezervace slotu); bez hodnoty klíč vynech")
    rezervace = [k for k in SLOT_REZERVACE if (v.get(k) or "").strip()]
    if len(rezervace) == 1:
        chyba(2, f"{odkud}: slot.{rezervace[0]} nejde bez druhého z dvojice {' a '.join(SLOT_REZERVACE)}: rezervace, kterou nemá "
                 "co zrušit, by slot držela napořád")
    for k in rezervace:
        if "<" in v[k] or "--vetev" in v[k]:
            chyba(2, f"{odkud}: slot.{k} je příkaz bez jména slotu a větve (připojí je scripts/dalkove.py), ne „{v[k]}“")


def over_prikazy_srovnani(v):
    """Stálé pole srovnani: vadný tvar se pozná při každém skládání args, ne až uprostřed sloučení."""
    if v is None:
        return
    kde = "docs/.run-args.json: srovnani"
    if not isinstance(v, dict):
        chyba(2, f"{kde} musí být objekt {{{', '.join(SROVNANI_PRIKAZY)}}}, ne {json.dumps(v, ensure_ascii=False)[:80]}")
    cizi = sorted(str(k) for k in v if k not in SROVNANI_PRIKAZY)
    if cizi:
        chyba(2, f"{kde} nese neznámé klíče {', '.join(cizi)}; povolené: {', '.join(SROVNANI_PRIKAZY)}")
    for k, p in v.items():
        if not isinstance(p, str) or not p.strip() or "--zapis" in p or SLOZENY_PRIKAZ.search(p):
            chyba(2, f"{kde}.{k} musí být jediný příkaz bez --zapis a bez jména slotu (doplní je scripts/srovnani.py), ne "
                     f"{json.dumps(p, ensure_ascii=False)[:120]}")


def modul(jmeno):
    cesta = os.path.join(os.path.dirname(os.path.abspath(__file__)), jmeno + ".py")
    spec = importlib.util.spec_from_file_location(jmeno.replace("-", "_") + "_pro_args", cesta)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def over_hlavni_vetev(cwd, druh):
    """Kód 7, když větev běhu na slot není srovnaná s hlavní; jiné projekty nasazují samy z main a kontrola se jich netýká."""
    ra = run_args(cwd)
    if not ra.get("slot") or ra.get("deploy_mode") == "commit-only":
        return
    p = modul("srovnani").prekazka(cwd)
    if p:
        chyba(7, f"{druh}: {p[1]}. Nasazení na slot by neprošlo: postupuj podle skills/orchestrate/SROVNANI.md pluginu a args slož znovu")


def srovnani_z_dokladu(cwd):
    """Pole srovnani kolečka {commit, soubory | skupiny a rozbor, rezy} z posledního commitnutého srovnání téhle větve."""
    s = modul("srovnani")
    try:
        pole = s.k_overeni(cwd)
    except s.Zastaveno as e:
        chyba(2, f"kolecko --srovnani: {e}")
    if not pole:
        chyba(2, f"kolecko --srovnani: {s.STAV} nenese commitnuté srovnání téhle větve; nejdřív srovnani.py zacni a dokonci")
    return pole


def over_obnovu(ob):
    """Tvar pole obnova ve volání bloku: známé klíče, bez_cache jen true/false, app_pristup řetězec pod stropem."""
    cizi = sorted(k for k in ob if k not in OBNOVA_KLICE)
    if cizi:
        chyba(2, f"obnova nese neznámé klíče {', '.join(cizi)}; povolené: {', '.join(OBNOVA_KLICE)}")
    if "bez_cache" in ob and not isinstance(ob["bez_cache"], bool):
        chyba(2, "obnova.bez_cache musí být true nebo false (true jen po aktualizaci pluginu nebo změně args: blok pak "
                 "přeskočí jen fáze nad doloženým nasazením a cache Workflow nevěří)")
    if "app_pristup" in ob and not isinstance(ob["app_pristup"], str):
        chyba(2, "obnova.app_pristup musí být řetězec (nové pokyny k prostředí jen pro fáze od od_faze)")
    rm = ob.get("rozhodnuti_majitele")
    if rm is not None and not (isinstance(rm, list) and all(isinstance(x, str) for x in rm)):
        chyba(2, "obnova.rozhodnuti_majitele musí být seznam řetězců (citace majitele pro fáze od od_faze)")
    jk = ob.get("jen_kriteria")
    if jk is not None and not (isinstance(jk, list) and all(isinstance(x, str) for x in jk)):
        chyba(2, "obnova.jen_kriteria musí být seznam řetězců (značky kritérií, která kolečko přeměří)")
    po = ob.get("pokyn_orchestratora")
    if po is not None and not isinstance(po, str):
        chyba(2, "obnova.pokyn_orchestratora musí být řetězec")
    if isinstance(po, str) and len(po) > POKYN_MAX:
        chyba(2, f"obnova.pokyn_orchestratora má {len(po)} znaků, strop je {POKYN_MAX}; delší pokyn patří do souboru v docs/, pokyn nese odkaz")
    over_app_pristup(ob.get("app_pristup"), "obnova")


def over_podminky(v):
    """deploy_podminky jdou přímo do zadání deploye: bez popisu by je blok tiše zahodil."""
    if v is None:
        return
    if not (isinstance(v, list) and all(isinstance(x, dict) and str(x.get("popis") or "").strip() for x in v)):
        chyba(2, "deploy_podminky musí být seznam objektů {popis, kontrola, pravidlo} s neprázdným popisem")
    for i, x in enumerate(v):
        if "plati" in x and x["plati"] not in PLATI:
            chyba(2, f"deploy_podminky[{i}].plati musí být \"vzdy\" nebo \"pri-zasahu\", ne "
                     f"{json.dumps(x['plati'], ensure_ascii=False)}; bez pole platí podmínka vždy")


def over_hypotezy(v, odkud, kolecko=False):
    """hypotezy.nasazeni jde do zadání deploye doslova: řetězec pod stropem, jinak chyba (ne tiché useknutí). Kolečko zná jen
    {text, nasazeni}, ostatní tvary (ve stavbě a v PRD platné) by jeho blok zahodil; pole vět v text (tvar stavby) spojí do řetězce."""
    if kolecko and not prazdne(v):
        ukazka = 'v kolečku je hypotezy objekt {"text": "<co ověřit přednostně>", "nasazeni": "<pokyn k nasazení>"}, obojí nepovinné'
        if not isinstance(v, dict):
            chyba(2, f"{odkud}: {ukazka}; ne {json.dumps(v, ensure_ascii=False)[:80]}")
        cizi = sorted(k for k in v if k not in ("text", "nasazeni"))
        if cizi:
            chyba(2, f"{odkud}: hypotezy nese neznámé pole {', '.join(cizi)}; {ukazka}")
        t = v.get("text")
        if isinstance(t, list) and all(isinstance(x, str) for x in t):
            t = v["text"] = "; ".join(x.strip().rstrip(";") for x in t if x.strip())
        if t is not None and not isinstance(t, str):
            chyba(2, f"{odkud}: hypotezy.text musí být řetězec nebo pole řetězců; {ukazka}")
        if t and len(t) > HYPOTEZY_TEXT_MAX:
            chyba(2, f"{odkud}: hypotezy.text má {len(t)} znaků, strop je {HYPOTEZY_TEXT_MAX}; delší nález zapiš do "
                     "docs/reviews/ a v textu na něj odkaž")
    if not isinstance(v, dict) or "nasazeni" not in v or v["nasazeni"] is None:
        return
    n = v["nasazeni"]
    if not isinstance(n, str):
        chyba(2, f"{odkud}: hypotezy.nasazeni musí být řetězec (pokyny orchestrátora k nasazení)")
    if len(n) > NASAZENI_MAX:
        chyba(2, f"{odkud}: hypotezy.nasazeni má {len(n)} znaků, strop je {NASAZENI_MAX}; nasazovací pokyny patří do runbooku "
                 "projektu, hypotéza nese jen to, co se liší pro tento běh; zkrať a spusť znovu")


def vize_check():
    """scripts/vize-check.py jako modul: rozbor řádku Velikost běhu (velikost_behu) a stropy várek jsou jen tam."""
    return modul("vize-check")


def varky_udrzby(cwd, marker):
    """{varky_citelnosti, varky_dluhu} z řádku Velikost běhu dokumentu údržby; bez řádku {} (blok bere své stropy)."""
    rel = str(marker.get("vize") or "docs/udrzba.md")
    cesta = rel if os.path.isabs(rel) else os.path.join(cwd, rel)
    try:
        with open(cesta, encoding="utf-8") as f:
            radky = f.read().splitlines()
    except OSError as e:
        chyba(2, f"kolecko: dokument údržbového běhu {rel} nejde přečíst ({e}); marker běhu nese cesta: udrzba")
    k, citelnost, opravy, vada = vize_check().velikost_behu(radky)
    if vada:
        chyba(2, f"kolecko: {rel}:{k}: {vada}; oprav řádek (kontrola: vize-check.py --udrzba {rel})")
    return {} if k is None else {"varky_citelnosti": citelnost, "varky_dluhu": opravy}


def over_kolecko(data, odkud):
    """Pole kolečka `faze`, `dluh`, `rezim` a stropy várek: neznámá hodnota je chyba, blok by ji tiše přešel a pustil všechno."""
    if data.get("rezim") is not None and data["rezim"] != "udrzba":
        chyba(2, f"{odkud}: rezim musí být \"udrzba\" (údržbový běh), jiný režim kolečko nemá; ne "
                 f"{json.dumps(data['rezim'], ensure_ascii=False)[:80]}")
    varky = [k for k in ("varky_citelnosti", "varky_dluhu") if data.get(k) is not None]
    if varky:
        vc = vize_check()
        for k, strop in (("varky_citelnosti", vc.VARKY_CITELNOSTI_MAX), ("varky_dluhu", vc.VARKY_DLUHU_MAX)):
            v = data.get(k)
            if v is not None and not (isinstance(v, int) and not isinstance(v, bool) and 0 <= v <= strop):
                chyba(2, f"{odkud}: {k} musí být celé číslo 0 až {strop} (0 = ten druh várek se nepouští), ne "
                         f"{json.dumps(v, ensure_ascii=False)[:80]}")
    if data.get("faze") is not None:
        f = data["faze"]
        if not (isinstance(f, list) and f and all(isinstance(x, str) for x in f)):
            chyba(2, f"{odkud}: faze musí být neprázdný seznam z hodnot {', '.join(FAZE_KOLECKA)}; bez pole běží všechny fáze")
        cizi = [x for x in f if x not in FAZE_KOLECKA]
        if cizi:
            chyba(2, f"{odkud}: faze nese neznámou hodnotu {', '.join(json.dumps(x, ensure_ascii=False) for x in cizi)}; "
                     f"povolené: {', '.join(FAZE_KOLECKA)}")
    if data.get("dluh") is not None and data["dluh"] not in DLUH:
        chyba(2, f"{odkud}: dluh musí být \"beh\" (položky follow-ups vzniklé v běhu) nebo \"vse\", ne "
                 f"{json.dumps(data['dluh'], ensure_ascii=False)}")
    oc = data.get("od_commitu")
    if oc not in (None, "") and not (isinstance(oc, str) and re.fullmatch(r"[0-9a-fA-F]{7,40}", oc)):
        chyba(2, f"{odkud}: od_commitu musí být hash commitu (7 až 40 šestnáctkových znaků), od kterého se počítají položky "
                 f"běhu, ne {json.dumps(oc, ensure_ascii=False)[:80]}")
    if data.get("srovnani") is not None:
        s = data["srovnani"]
        retezce = lambda v: isinstance(v, list) and all(isinstance(x, str) for x in v)   # noqa: E731
        tvar = isinstance(s, dict) and set(s) <= {"commit", "soubory", "rezy", "skupiny", "rozbor"} \
            and re.fullmatch(r"[0-9a-f]{40}", str(s.get("commit"))) and all(retezce(s.get(k, [])) for k in ("soubory", "rezy")) \
            and isinstance(s.get("rozbor", ""), str) and isinstance(s.get("skupiny", []), list) \
            and all(isinstance(x, dict) and isinstance(x.get("nazev"), str) and retezce(x.get("soubory")) for x in s.get("skupiny", []))
        if not tvar:
            chyba(2, f"{odkud}: srovnani skládá jen kolecko --srovnani ({{commit, soubory, rezy}}), ne --doplnit")
        navic = [k for k in ("faze", "dluh", "od_commitu", "rezim", "bez_review") if data.get(k)]
        if navic:
            chyba(2, f"{odkud}: ověření srovnání (srovnani) má rozsah dané samo; {', '.join(navic)} k němu nepatří")
    if data.get("dluh") == "beh" and not data.get("od_commitu"):
        chyba(2, f"{odkud}: dluh \"beh\" potřebuje od_commitu (start_commit z docs/.orchestrator-run); bez něj dej dluh \"vse\"")


def run_args(cwd):
    try:
        with open(os.path.join(cwd, "docs", ".run-args.json"), encoding="utf-8") as f:
            ra = json.load(f)
    except (OSError, ValueError):
        return {}
    return ra if isinstance(ra, dict) else {}


def zapis_json(cil, data):
    tmp = f"{cil}.{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write("\n")
    os.replace(tmp, cil)


def bez_prazdnych(data):
    """Pole souboru args bez kontrolních polí a bez prázdných hodnot (rez zůstává vždy)."""
    return {k: v for k, v in data.items() if k not in ("_pole", "_delky") and (k == "rez" or not prazdne(v))}


def s_poli_a_delkami(data):
    """Kontrolní pole souboru args: `_pole` (seřazené klíče) a `_delky` (délka kompaktního JSON každého měřitelného pole)."""
    data = dict(data)
    delky = {k: delka_json(v) for k, v in data.items() if delka_merna(v)}
    data["_pole"] = sorted(data)
    data["_delky"] = delky
    return data


def prepocet(argv):
    """args-bloku.py prepocet <soubor>: po ruční úpravě souboru args přepočítá _pole a _delky."""
    if len(argv) != 1:
        chyba(2, "použití: args-bloku.py prepocet <soubor args bloku, např. docs/.stavba-05.json>")
    cil = argv[0]
    if not os.path.isfile(cil):
        chyba(2, f"prepocet: {cil} neexistuje")
    data = nacti_json("@" + cil, cil)
    if not isinstance(data, dict):
        chyba(2, f"prepocet: {cil} nenese JSON objekt; nic nezapsáno")
    if "obnova" in data:
        chyba(2, f"prepocet: {cil} nese obnova; obnova patří do volání bloku, ne do souboru args. Pole ze souboru smaž "
                 "a přepočet pusť znovu")
    over_app_pristup(data.get("app_pristup"), cil)
    over_slot(data.get("slot"), cil)
    over_kontrola(data.get("kontrola"), cil)
    over_podminky(data.get("deploy_podminky"))
    kolecko = data.get("rez") == "kolecko" or os.path.basename(cil) == ".kolecko.json"
    over_hypotezy(data.get("hypotezy"), cil, kolecko)
    if kolecko:
        over_kolecko(data, cil)
    puvodni = sorted(k for k in data if k not in ("_pole", "_delky"))
    data = bez_prazdnych(data)
    vypustene = [k for k in puvodni if k not in data]
    data = s_poli_a_delkami(data)
    zapis_json(cil, data)
    print(f"{cil}: {os.path.getsize(cil)} B; pole: {', '.join(k for k in sorted(data) if k not in ('_pole', '_delky'))}; "
          "_pole a _delky přepočteny" + (f" (prázdná pole vypuštěna: {', '.join(vypustene)})" if vypustene else ""))
    for r in pozor_lomitka({k: v for k, v in data.items() if k not in ("_pole", "_delky")}, cil):
        print(f"pozor: {r}")


def rozhodnuti(argv):
    """args-bloku.py rozhodnuti <cwd> --text '<citace>': připíše rozhodnutí majitele do docs/.run-args.json."""
    if len(argv) != 3 or argv[1] != "--text":
        chyba(2, "použití: args-bloku.py rozhodnuti <cwd> --text '<doslovná citace majitele>'")
    cwd, text = os.path.abspath(argv[0]), " ".join(argv[2].split())
    if not text:
        chyba(2, "rozhodnuti: prázdný --text")
    if not os.path.isdir(os.path.join(cwd, "docs")):
        chyba(2, f"{cwd}/docs neexistuje")
    cil = os.path.join(cwd, "docs", ".run-args.json")
    ra, pozn = {}, ""
    if os.path.exists(cil):
        ra = nacti_json("@" + cil, cil)
        if not isinstance(ra, dict):
            chyba(2, f"{cil} nenese JSON objekt; nic nezapsáno")
    else:
        pozn = " (docs/.run-args.json neexistoval, založen jen s rozhodnutím; stálé args běhu v něm chybí)"
    seznam = ra.get("rozhodnuti_majitele")
    if seznam is None:
        seznam = []
    elif isinstance(seznam, str):
        seznam = [seznam]
    elif not isinstance(seznam, list):
        chyba(2, "rozhodnuti_majitele v docs/.run-args.json není seznam; nic nezapsáno")
    seznam.append(f"{datetime.now().strftime('%Y-%m-%d %H:%M')} {text}")
    ra["rozhodnuti_majitele"] = seznam
    zapis_json(cil, ra)
    pryc = vypadne_rozhodnuti(seznam)
    if pryc:
        pozn += f" (POZOR: nad strop {ROZHODNUTI_STROP} znaků bloky nedostanou {pryc} nejstarších položek, jen odkaz na docs/.run-args.json)"
    print(f"docs/.run-args.json: rozhodnuti_majitele {len(seznam)} položek{pozn}")


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0
    if argv[0] == "rozhodnuti":
        return rozhodnuti(argv[1:])
    if argv[0] == "prepocet":
        return prepocet(argv[1:])
    if len(argv) < 2 or argv[0] not in ("stavba", "prd", "kolecko"):
        chyba(2, "použití: args-bloku.py stavba|prd <cwd> <NN> … | kolecko <cwd> … | rozhodnuti <cwd> --text … | "
                 "prepocet <soubor> (viz hlavička skriptu)")
    druh, cwd = argv[0], os.path.abspath(argv[1])
    rest = argv[2:]
    NN = ""
    if druh != "kolecko":
        if not rest or rest[0].startswith("--"):
            chyba(2, f"{druh}: chybí číslo řezu")
        NN = nn(rest[0])
        rest = rest[1:]
    opt = {}
    i_kdyz_bezi = "--i-kdyz-bezi" in rest
    srovnani = "--srovnani" in rest
    rest = [x for x in rest if x not in ("--i-kdyz-bezi", "--srovnani")]
    if srovnani and druh != "kolecko":
        chyba(2, f"{druh}: --srovnani patří jen ke kolečku")
    while rest:
        k = rest[0]
        if k not in ("--prd-run", "--prd-vysledek", "--puvodni-run", "--puvodni-vysledek", "--doplnit") or len(rest) < 2:
            chyba(2, f"neznámý nebo neúplný argument {k}")
        opt[k] = rest[1]
        rest = rest[2:]
    if not os.path.isdir(os.path.join(cwd, "docs")):
        chyba(2, f"{cwd}/docs neexistuje")
    if not i_kdyz_bezi:
        b = bezici_blok(cwd, druh, NN)
        if b:
            kde = "kolečko" if druh == "kolecko" else f"{BLOK[druh]} řezu {NN}"
            if b.get("zombie"):
                chyba(6, f"{kde} nemá stavový soubor a mlčí přes 2 h ({b.get('wf')}): buď čeká na usage limit a po resetu "
                         "sám pokračuje, nebo je mrtvý. Args nesložím, druhý běh téhož řezu by přepisoval tentýž strom. Ověř "
                         "co-dela.sh --kratce a stav usage limitu; teprve když blok opravdu neběží, spusť znovu s --i-kdyz-bezi")
            chyba(6, f"{kde} v session právě běží ({b.get('wf')}); args nesložím, druhý běh téhož řezu by přepisoval tentýž "
                     "strom. Zkontroluj stav běhu v docs/handoff.md a co-dela.sh --kratce: když blok běží, doplň do handoffu "
                     "jeho task id a počkej na jeho konec; jen když opravdu neběží (zastavený nebo spadlý bez stavového "
                     "souboru), spusť znovu s --i-kdyz-bezi")

    data, pozn = {}, ""
    if druh == "stavba":
        if "--prd-run" in opt:
            data, pozn = stavba_z_vysledku(nacti_beh(cwd, opt["--prd-run"], NN, "--prd-run")[0], NN)
        elif "--prd-vysledek" in opt:
            v = nacti_vysledek(opt["--prd-vysledek"], "--prd-vysledek")
            # Celý výsledek bloku PRD (má ok, souhrn, stavba nebo hypotezy_pro_stavbu), nebo jen jeho pole stavba.
            celek = any(k in v for k in ("stavba", "souhrn", "hypotezy_pro_stavbu", "ok"))
            data, pozn = stavba_z_vysledku(v if celek else {"stavba": v, "rez": v.get("rez")}, NN)
        else:
            chyba(2, "stavba: chybí --prd-run <runId> (nebo záložní --prd-vysledek <soubor>)")
        data.pop("mapa_kostry", None)  # agenti si mapu kostry dělají sami
        for k in STALA:
            data.pop(k, None)
    elif "--prd-run" in opt or "--prd-vysledek" in opt:
        chyba(2, f"{druh}: --prd-run/--prd-vysledek patří jen ke stavbě")
    d = {}
    if "--doplnit" in opt:
        d = nacti_json(opt["--doplnit"], "--doplnit")
        if not isinstance(d, dict):
            chyba(2, "--doplnit musí být JSON objekt")
        if "obnova" in d:
            ob = d["obnova"]
            pokus = ob.get("pokus") if isinstance(ob, dict) else None
            try:
                pokus_ok = pokus is not None and not isinstance(pokus, bool) and int(pokus) >= 1 and float(pokus) == int(pokus)
            except (TypeError, ValueError):
                pokus_ok = False
            if not pokus_ok:
                chyba(2, "obnova bez pokus ≥ 1: do volání bloku dej obnova: {od_faze, znacka, pokus: N}, kde N je číslo "
                         "přerušeného pokusu (pokusy z návratu zastaveného bloku, bez návratu číslo z labelu posledního "
                         "agenta; nikdy +1); blok ten pokus dokončí a od N čísluje pokusy, labely a reporty. Obnova patří "
                         "do volání bloku, ne do souboru args.")
            over_obnovu(ob)
            chyba(2, "obnova patří do volání bloku, ne do souboru (Workflow args: {cwd, plugin_root, rez, args_file, obnova: "
                     + json.dumps(ob, ensure_ascii=False) + "})")
        over_app_pristup(d.get("app_pristup"), "--doplnit")
        over_slot(d.get("slot"), "--doplnit")
        over_kontrola(d.get("kontrola"), "--doplnit")
        over_podminky(d.get("deploy_podminky"))
        over_hypotezy(d.get("hypotezy"), "--doplnit", druh == "kolecko")
        dr = d.get("rez")
        if dr is not None and druh != "kolecko" and nn(dr) != NN:
            chyba(4, f"--doplnit nese rez {nn(dr)}, ne {NN}")
    over_app_pristup(run_args(cwd).get("app_pristup"), "docs/.run-args.json")
    over_slot(run_args(cwd).get("slot"), "docs/.run-args.json")
    over_kontrola(run_args(cwd).get("kontrola"), "docs/.run-args.json")
    over_prikazy_srovnani(run_args(cwd).get("srovnani"))
    if druh != "prd":
        over_hlavni_vetev(cwd, druh)
    args_behu = None
    if "--puvodni-run" in opt or "--puvodni-vysledek" in opt:
        if druh != "prd":
            chyba(2, f"{druh}: --puvodni-run/--puvodni-vysledek patří jen k bloku PRD")
        if "--puvodni-run" in opt:
            r, args_behu = nacti_beh(cwd, opt["--puvodni-run"], NN, "--puvodni-run")
            odkud = "běhu " + opt["--puvodni-run"]
        else:
            r, odkud = nacti_vysledek(opt["--puvodni-vysledek"], "--puvodni-vysledek"), opt["--puvodni-vysledek"]
        if not isinstance(r, dict):
            chyba(3, f"--puvodni-run: běh {opt['--puvodni-run']} nemá výsledek jako objekt")
        if r.get("rez") is not None and nn(r["rez"]) != NN:
            chyba(4, f"puvodni: výsledek patří řezu {nn(r['rez'])}, ne řezu {NN}")
        data["puvodni"] = zuz_puvodni(r)
        pozn = " (puvodni = výsledek " + odkud + ", jen pole, která blok čte)"
    # Pokračování bloku PRD téhož řezu: pole volání z minula jako základ (N2), přes ně --doplnit a puvodni.
    if druh == "prd" and ("puvodni" in data or "rezim" in d or "od_faze" in d):
        zaklad = zaklad_volani(cwd, NN, args_behu)
        if zaklad:
            data = sloucit(zaklad, data)
            pozn += f" (z minulého volání: {', '.join(sorted(zaklad))})"
        elif "plan_row" not in d:
            pozn += " (POZOR: plan_row z minulého volání nenalezen; dej ho do --doplnit, jinak blok skončí „chybí args“)"
    if "plan_row" in d:
        data.pop("plan_row", None)  # nový řádek plánu nahrazuje starý celý, neslučuje se s ním
    pozor = []
    if srovnani:
        data["srovnani"] = srovnani_z_dokladu(cwd)
        s = data["srovnani"]
        skupiny = s.get("skupiny") or []
        pozn += f" (srovnani {s['commit'][:12]}: souborů {len(s.get('soubory') or [c for x in skupiny for c in x['soubory']])}" \
                + (f" ve skupinách {len(skupiny)}" if skupiny else "") + f", řezy {', '.join(s['rezy']) or 'žádné'})"
    elif druh == "kolecko":
        br = bez_review_z_vysledku(cwd)
        if br:
            data["bez_review"] = br
            pozn += f" (bez_review: {len(br)} commitů z výsledků stavby)"
        # Dluh jen z běhu (spec 1.13.0, B1): start_commit z markeru; --doplnit smí obě pole přepsat.
        marker = marker_behu(cwd)
        sc = str(marker.get("start_commit") or "").strip()
        if marker.get("cesta") == "udrzba":
            # Údržbový běh (spec 1.13.0, B2): jen dluh a bezpečnost, dluh všech vizí, stropy várek z dokumentu údržby.
            data.update({"faze": ["dluh", "bezpecnost"], "dluh": "vse", "rezim": "udrzba"})
            data.update(varky_udrzby(cwd, marker))
        elif sc:
            data["dluh"], data["od_commitu"] = "beh", sc
    data = sloucit(data, d)
    if druh == "stavba":
        data, presunuto = presun_vyhled(cwd, NN, data, i_kdyz_bezi)
        pozn += presunuto
    if druh == "prd":
        data = srovnej_cesty(cwd, data)
    # PRD řezu, na kterém tenhle závisí, se mezitím přesunulo ze složky výhledu na místo (staví se).
    k_prd = str(data.get("kontrakt_prd") or "") if druh == "prd" else ""
    if VYHLED in k_prd and not os.path.exists(os.path.join(cwd, k_prd)):
        data["kontrakt_prd"] = k_prd.replace(VYHLED, "docs/")
    if druh == "kolecko":
        over_kolecko(data, "kolecko")
        # Spory řezu, který se už nepostaví, by do závěrečné zprávy jinak nedošly.
        if ma_spory(cwd):
            over_bez_stavby(cwd, "sporů", i_kdyz_bezi)
            pozn += f" (z {VYHLED} přesunuto: {presun_spory(cwd)})"
        if data.get("rezim") == "udrzba":
            pozn += (f" (údržbový běh: faze {', '.join(data.get('faze') or ['všechny'])}; dluh {data.get('dluh') or 'vse'}; várky "
                     f"čitelnosti {data.get('varky_citelnosti', 'výchozí')}, várky oprav {data.get('varky_dluhu', 'výchozí')})")
        if not data.get("dluh") and not srovnani:
            pozor.append("docs/.orchestrator-run nenese start_commit (starší setup nebo spuštění mimo běh): soubor kolečka je bez "
                         "dluh a od_commitu a blok vezme dluh všech vizí; pro položky běhu dej --doplnit "
                         "'{\"dluh\": \"beh\", \"od_commitu\": \"<hash>\"}'")
        # Lehká cesta pouští z kolečka jen bezpečnostní čtení (faze: ["bezpecnost"]); bez pole by blok pustil všechny fáze.
        # Cestu drží handoff (přechod na plnou zapisuje orchestrátor tam), marker nese cestu ze setupu.
        cesta = "" if srovnani else cesta_handoffu(cwd)[0] or str(marker.get("cesta") or "")
        if cesta == "lehka" and not data.get("faze"):
            pozor.append("běh je na lehké cestě a soubor kolečka nemá faze: blok pustí všechny fáze (thermo, kolo 1, dluh, "
                         "bezpecnost); lehké finále pouští jen --doplnit '{\"faze\": [\"bezpecnost\"]}'")
    pozor += pozor_lomitka(d, "--doplnit")

    data["cwd"] = cwd
    data["rez"] = NN if druh != "kolecko" else "kolecko"
    # vize patří do docs/.run-args.json (setup); soubor řezu ji nepřepisuje. Jen když ji .run-args.json nemá (starší setup),
    # doplní se z docs/.orchestrator-run, aby blok neskončil na „chybí vize“.
    if "vize" not in data:
        try:
            with open(os.path.join(cwd, "docs", ".run-args.json"), encoding="utf-8") as f:
                ma_vizi = bool(json.load(f).get("vize"))
        except (OSError, ValueError, AttributeError):
            ma_vizi = False
        if not ma_vizi:
            try:
                with open(os.path.join(cwd, "docs", ".orchestrator-run"), encoding="utf-8") as f:
                    v = json.load(f).get("vize")
                if v:
                    data["vize"] = v if os.path.isabs(v) else os.path.join(cwd, v)
            except (OSError, ValueError, AttributeError):
                pass

    # obnova z výsledku nebo základu volání se do souboru nedostane nikdy (jen volání bloku); prázdné hodnoty blok čte
    # jako chybějící pole, načítací agent by je stejně vynechal a kontrola _pole by hlásila rozdíl
    data.pop("obnova", None)
    data = bez_prazdnych(data)
    # Stálá pole běhu do souboru bloku (spec H1): pole souboru mají přednost, .run-args.json doplní chybějící.
    for k, v in run_args(cwd).items():
        if k not in ("_pole", "_delky", "obnova", "srovnani") and k not in data and not prazdne(v):
            data[k] = v
    data = s_poli_a_delkami(data)

    jmeno = {"stavba": f".stavba-{NN}.json", "prd": f".prd-{NN}.json", "kolecko": ".kolecko.json"}[druh]
    cil = os.path.join(cwd, "docs", jmeno)
    zapis_json(cil, data)
    print(f"docs/{jmeno}: {os.path.getsize(cil)} B; pole: {', '.join(k for k in sorted(data) if k not in ('_pole', '_delky'))}{pozn}")
    for r in pozor:
        print(f"pozor: {r}")


if __name__ == "__main__":
    main(sys.argv[1:])
