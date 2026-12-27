#!/usr/bin/env python3
"""Srovnání větve běhu s hlavní větví, když se mezitím povýšil jiný běh.

Použití (mimo sandbox: git fetch, commit a zápis do adresáře gitu):
  srovnani.py stav <cwd> [--json]
  srovnani.py zacni <cwd>
  srovnani.py rozhodni <cwd> <soubor> <vetev|main|strom>
  srovnani.py hotovo <cwd> <skupina>
  srovnani.py dokonci <cwd> [--bez-commitu]
  srovnani.py zahod <cwd>
  srovnani.py start <cwd>

Proč skript: každý běh píše dokumenty stejných jmen (handoff, journal, docs/prd, docs/e2e) a předchozí běh při startu
archivuje. Prosté `git merge` dvou takových větví to bere jako přejmenování a úpravu téhož souboru: dokumenty jedné vize
tiše smaže nebo je smíchá s dokumenty druhé. Celé docs/ proto skládá skript z obou commitů a výsledek gitu pro ně nepoužije.

stav     jen čte (a `git fetch origin main`): co je v main navíc, kde bude konflikt v kódu, kolize migrací, dotčené řezy;
         u rozdělaného srovnání, co zbývá a kdo je na řadě (řádek „postup: …“), a u commitnutého, jestli je dokončené a ověřené.
zacni    rozpracované docs/ commitne, sloučí main bez commitu a složí docs/:
         · živé dokumenty běhu (docs/handoff.md, journal.md, vize-spory.md, zaverecna-zprava.md, docs/prd/, docs/e2e/ mimo
           trvalé soubory projektu) zůstanou celé z větve; tytéž z main, pokud se liší od společného předka, jdou do
           docs/archive/<slug běhu na main>/, kam by je dal setup další vize;
         · docs/follow-ups.md po položkách: uzavřená kdekoli je uzavřená, nové otevřené z main se připojí pod nadpis se
           slugem jejich běhu, nové uzavřené jdou do archivu toho běhu;
         · ostatní dokumenty třícestně po souborech; stejné místo změněné oběma stranami dostane obě znění a výpis ho jmenuje.
           Nepushnutý commit s dokumenty, který větev převzala a main ho mezitím přepsal nebo zahodil (commit --amend, reset na
           origin): dokument, který z něj main nese dál v jiném znění, platí podle main, zbytek, i pouhý přesun řádku, zůstane
           z větve k posouzení;
         · odkazy z kódu a follow-ups, které přišly z main a míří na jeho živé dokumenty, přepíše na archiv.
         Z větve nezmizí nic beze slova: co ustoupilo znění main nebo jeho smazání, výpis jmenuje. Pojistka: dokument, který by
         ve výsledku celý nebyl a výpis ho nejmenoval, znamená kód 2 a návrat před sloučení. Zapíše-li mezitím
         někdo do docs/, sloučení se nezačne nebo vrátí, zápis zůstane a zacni se pustí znovu.
rozhodni konflikt bez značek (smazaný na jedné straně, binární): vezme znění větve, main, nebo to, co je ve stromě; smaže ho jen
         volba strany, která ho nemá ani pod původním jménem (git vede konflikt přejmenovaného souboru na novém). Jediná cesta,
         kterou agent sahá na index: souběžné zápisy drží zámek a na index obsazený jiným gitem se počká.
hotovo   agent skupiny z rozboru ohlásí, že je hotová; odmítne ji, dokud v jejích souborech stojí konflikt.
dokonci  po vyřešení konfliktů v kódu: ověří, že nezbyl konflikt, značka ani skupina rozboru, vyřešené soubory přidá do indexu, při kolizi
         migrací pustí příkaz projektu srovnani.precislovani s --zapis, přidá zbytek stromu a commitne. S --bez-commitu před
         commitem skončí (celá kontrola projektu smí běžet nad necommitnutým stromem a její doklad pak platí i pro commit).
         Po commitu a kolizi migrací pustí srovnani.obnova_slotu <slot>, když běh slot drží. Opakované volání dodělá, co
         minule selhalo nebo se přerušilo, i když HEAD mezitím poskočil. Podle předmětu commitu pozná follow-ups.py --beh,
         které položky přinesla hlavní větev.
zahod    vrátí strom před sloučení; živé dokumenty běhu zapsané v době sloučení zachová. Přerušené zahod dokončí další zahod.
start    jen čte (a případně `git fetch origin main`), pouští ho setup před založením větve běhu: smí z HEAD vzniknout? ceka,
         když HEAD nese nepushnutý kód z main; jen v projektu se slotem (podle stálých args kterékoli pracovní složky), jinde
         se main po nepovedeném povýšení nevrací.

Srovnává se s origin/main. Nepushnutý kód, který nese jen místní main, se nebere: povýšení pushuje až po nasazení a sloučení,
které neprošlo, nástroj projektu vrací, takže větev by si odnesla kód, který na produkci nedošel. Stav je pak ceka, řádek commity
jmenuje a po CEKA_MIN minutách od posledního z nich řekne, co má udělat majitel. Nepushnuté commity, které mění jen docs/ (vize,
follow-ups), nikdo nevrací a brána projektu chce ve větvi místní main: s nimi se srovnává s místním main, stejně jako bez origin
a se sloučením, které na main nechal git pull. Vlastní nedokončené povýšení téže větve se nebere, dokončí nebo vrátí ho nástroj
projektu; pustil-li někdo git pull nad ním, neumí nástroj ani jedno a stav je zastaveno: main musí srovnat člověk.
Stálé pole běhu `srovnani` (docs/.run-args.json, nepovinné) nese příkazy projektu {precislovani, obnova_slotu}: nástroj
migrace přečísluje, změny přidá do indexu a skončí řádkem „precislovani: hotovo|nic|zastaveno · …“ (0, 0, 1). Kolize migrací =
obě strany přidaly soubory do složky s meta/_journal.json; čísla sám nepřepisuje. Databáze slotu má migrace větve použité před
těmi z main, proto se po kolizi obnovuje vždy, i když přečíslování neměnilo jména.
Do PRAH_ROZBORU konfliktů v kódu (bez generovaných souborů) je vyřeší jeden agent. Nad ním nejdřív vznikne rozbor
docs/.dalkove/srovnani-rozbor-<main>.json: {"skupiny": [{"id": "kontrakt" | "S1"…, "nazev", "soubory", "zamer_vetve",
"zamer_main", "vysledek"}], "beze_zmeny": [soubory změněné oběma stranami, u kterých sloučení od gitu sedí], "generovane":
[{"soubor", "prikaz"}], "strety": [{"soubory", "zamer_vetve", "zamer_main", "otazka"}]}. Skript ohlídá, že každý konflikt a každý
soubor změněný oběma stranami má právě jedno místo, a z rozboru řídí pořadí: střet s vizí zastaví všechno, kontrakt jde první a
sám, pak skupiny souběžně a nakonec spojeni (přidává skript: generované soubory, dokumenty k posouzení, typecheck a testy).
Hotové skupiny nese záznam srovnání. Rozbor z pokusu, který vrátilo zahod, neplatí, dokud ho někdo po novém zacni nepřepíše.
Rozdělané srovnání popisuje docs/.dalkove/srovnani.json (vzniká před sloučením), takže navázat smí i session po compactu nebo
pádu; commit sloučení se hledá v historii podle rodičů ze záznamu. Srovnání, po kterém už nepřijde celé finále (závěrečná
zpráva nebo výsledek kolečka existuje), je neovereno, dokud ho neověří kolečko (docs/.dalkove/vysledek-srovnani.json).

Poslední řádek: „srovnani: nic|nutne|konflikty|pripraveno|skupina|hotovo|neovereno|ceka|zahozeno|zastaveno · …“.
Návratovky: 0 nic, pripraveno, skupina, hotovo, zahozeno · 1 nutne, konflikty, neovereno · 2 zastaveno (nic se nezměnilo, nebo řádek
říká co) · 3 ceka.
"""
import fcntl
import filecmp
import importlib.util
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import time
from collections import Counter
from contextlib import contextmanager

HLAVNI = "main"
STAV = os.path.join("docs", ".dalkove", "srovnani.json")
VYSLEDEK = os.path.join("docs", ".dalkove", "vysledek-srovnani.json")   # píše závěr kolečka, pole overeno nese commit sloučení
ODLOZENE = os.path.join("docs", ".dalkove", "srovnani-odlozene")
SLOT = os.path.join("docs", ".dalkove", "slot.json")
SLOT_OBNOVEN = "docs/.dalkove/slot-obnoven"   # čas poslední obnovy databáze slotu, čte ho blok stavby
RUN_ARGS = os.path.join("docs", ".run-args.json")
FOLLOW_UPS = "docs/follow-ups.md"
UZAVRENE = "follow-ups-uzavrene.md"
ZIVE = ("docs/handoff.md", "docs/journal.md", "docs/vize-spory.md", "docs/zaverecna-zprava.md")
MIMO_ADD = ":(exclude).claude/settings.local.json"   # Claude Code do něj píše oprávnění i během práce
FETCH_S = 60
PRIKAZ_S = 1800
MAX_VYPIS = 15
VRATIT = os.path.join(ODLOZENE, "vratit")   # soubory běhu po dobu, co zahod vrací strom
KOD = (".", ":(exclude)docs")   # všechno mimo dokumenty
CEKA_MIN = 60   # jak dlouho po posledním nepushnutém commitu main se čeká mlčky; povýšení trvá desítky minut
PRAH_ROZBORU = 6   # tolik konfliktů unese jeden agent; stejný strop má dávka nálezů na agenta opravy (DAVKA_NALEZU v blocích)
SOUBEH_SKUPIN = 6
KONTRAKT, SPOJENI = "kontrakt", "spojeni"
ROZBOR = os.path.join("docs", ".dalkove", "srovnani-rozbor-{}.json")
PREDANI = "docs/reviews/srovnani-{}-<id>.md"   # co skupina nechává na spojení; návrat agenta by compact orchestrátora nepřežil
ZAMEK = os.path.join("docs", ".dalkove", "srovnani.zamek")
INDEX_S = 30   # jak dlouho se čeká na index, který drží jiný git
# Soubory, které vyrobí nástroj: rukou se neslučují, vzniknou znovu z výsledku.
GENEROVANE = re.compile(r"(^|/)(package-lock\.json|npm-shrinkwrap\.json|pnpm-lock\.yaml|yarn\.lock|bun\.lockb?|deno\.lock|Cargo\.lock|Gemfile\.lock"
                        r"|composer\.lock|poetry\.lock|uv\.lock|Pipfile\.lock|go\.sum)$|(^|/)__snapshots__/|\.snap$")
ZNACKA_KONFLIKTU = re.compile(r"^(<{7}|>{7})( |$)", re.M)
SKRIPTY = os.path.dirname(os.path.abspath(__file__))
NULA = "0" * 40


class Zastaveno(Exception):
    pass


class Ceka(Exception):
    """Hlavní větev nese nepushnutý kód, o kterém ještě není rozhodnuto."""

    def __init__(self, veta, pozory):
        super().__init__(veta)
        self.pozory = pozory


class MainRucne(Zastaveno):
    """Hlavní větev je ve stavu, se kterým větev neprojde branou projektu a srovnání to nespraví."""


def modul(jmeno):
    spec = importlib.util.spec_from_file_location(jmeno.replace("-", "_") + "_pro_srovnani", os.path.join(SKRIPTY, jmeno + ".py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def trvale_soubory():
    """Trvalé soubory projektu ze seznamu TRVALE_SOUBORY v orchestrate-setup.sh (jediné místo, které je jmenuje)."""
    with open(os.path.join(SKRIPTY, "orchestrate-setup.sh"), encoding="utf-8") as f:
        m = re.search(r"^TRVALE_SOUBORY=\(([^)]*)\)", f.read(), re.M)
    if not m:
        raise Zastaveno("v orchestrate-setup.sh chybí seznam TRVALE_SOUBORY")
    return set(shlex.split(m.group(1)))


class Repo:
    def __init__(self, cwd):
        self.cwd = os.path.abspath(cwd)
        koren = self.git("rev-parse", "--show-toplevel", ok=None)
        if koren.returncode or os.path.realpath(koren.stdout.decode().strip()) != os.path.realpath(self.cwd):
            raise Zastaveno(f"{cwd} není kořen git repozitáře")

    def git(self, *args, vstup=None, ok=(0,), strop=300):
        try:
            p = subprocess.run(["git", "-c", "core.quotepath=off", *args], cwd=self.cwd, input=vstup, capture_output=True, timeout=strop)
        except (OSError, subprocess.SubprocessError) as e:
            raise Zastaveno(f"git {args[0]}: {e}")
        if ok is not None and p.returncode not in ok:
            raise Zastaveno(f"git {args[0]} skončil {p.returncode}: {text(p.stderr).strip()[:300]}")
        return p

    def radek(self, *args):
        p = self.git(*args, ok=None)
        return text(p.stdout).strip() if p.returncode == 0 else ""

    def predek(self, a, b):
        return self.git("merge-base", "--is-ancestor", a, b, ok=(0, 1)).returncode == 0

    def strom(self, commit, *cesty):
        """{cesta: (mód, blob)} souborů commitu."""
        out = {}
        for z in text(self.git("ls-tree", "-r", "-z", "--full-tree", commit, "--", *cesty).stdout).split("\0"):
            if z:
                popis, cesta = z.split("\t", 1)
                mod, _, blob = popis.split()
                out[cesta] = (mod, blob)
        return out

    def obsah(self, blob):
        return self.git("cat-file", "blob", blob).stdout

    def uloz(self, bajty):
        return text(self.git("hash-object", "-w", "--stdin", vstup=bajty).stdout).strip()

    def soubory(self, *args):
        return [x for x in text(self.git(*args).stdout).split("\0") if x]

    def v_konfliktu(self, *cesty):
        """{cesta: {stupeň: [mód, blob]}} souborů, které jsou v indexu v konfliktu; stupeň 2 je znění větve, 3 znění main."""
        ven = {}
        for x in self.soubory("ls-files", "-u", "-z", "--", *cesty):
            popis, cesta = x.split("\t", 1)
            mod, blob, stupen = popis.split()
            ven.setdefault(cesta, {})[stupen] = [mod, blob]
        return ven

    def vetev(self):
        return self.radek("symbolic-ref", "-q", "--short", "HEAD")

    def otevrene(self):
        """Commit hlavní větve z otevřeného sloučení, jinak prázdno."""
        return self.radek("rev-parse", "-q", "--verify", "MERGE_HEAD")


def text(b):
    return b.decode("utf-8", "replace")


def zkr(commit):
    return commit[:8]


def nacti(cesta):
    try:
        with open(cesta, encoding="utf-8") as f:
            v = json.load(f)
        return v if isinstance(v, dict) else {}
    except (OSError, ValueError):
        return {}


def zapis(cesta, data):
    os.makedirs(os.path.dirname(cesta), exist_ok=True)
    fd, docasny = tempfile.mkstemp(prefix=".srovnani-", dir=os.path.dirname(cesta))
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write("\n")
    os.replace(docasny, cesta)


# ---------- co se srovnává ----------

def stahni(r, pozory, strop):
    if r.radek("remote", "get-url", "origin"):
        try:
            p = r.git("fetch", "-q", "origin", HLAVNI, ok=None, strop=strop)
            duvod = text(p.stderr).strip().splitlines()[-1:] if p.returncode else None
        except Zastaveno as e:
            duvod = [str(e)]
        if duvod is not None:
            pozory.append(f"git fetch origin {HLAVNI} selhal ({''.join(duvod)[:160]}); srovnávám s tím, co je tady")


def hlavni_vetve(r):
    """(místní main, origin/main); prázdno, kde větev není."""
    return tuple(r.radek("rev-parse", "-q", "--verify", f"refs/{x}/{HLAVNI}^{{commit}}") for x in ("heads", "remotes/origin"))


def nese_kod(r, commit, *bez):
    """Nese commit v historii změnu mimo docs/, kterou nemá žádný z commitů bez? Ptá se jednotlivých commitů, ne celkového rozdílu:
    sloučení běhu a jeho revert se v rozdílu vyruší, a větev by si přesto odnesla cizí historii."""
    return bool(r.radek("rev-list", "--no-merges", "--full-history", "-n", "1", commit, *(f"^{x}" for x in bez), "--", *KOD))


def slouceni_navic(r, mistni, vzdalena):
    """([z git pull], [z povýšení]): sloučení, o která je místní main napřed a větev je nemá. Git pull slučuje commit z origin/main,
    nedokončené povýšení větev běhu, tedy commit, který origin nemá."""
    pull, povyseni = [], []
    for radek in r.radek("rev-list", "--merges", "--parents", mistni, f"^{vzdalena}", "^HEAD").splitlines():
        commit, _, *dalsi = radek.split()
        (pull if all(r.predek(p, vzdalena) for p in dalsi) else povyseni).append(commit)
    return pull, povyseni


def cil(r, pozory, strop=FETCH_S):
    """Commit hlavní větve, se kterou se srovnává: origin/main; místní main, když vzdálená není nebo je místní napřed jen
    o dokumenty nebo o git pull. Ceka, když místní main nese nepushnutý kód, který větev nemá. Vlastní nedokončené povýšení téže
    větve se nepočítá, dokončí nebo vrátí ho nástroj projektu; s git pull nad ním už to neumí (MainRucne)."""
    stahni(r, pozory, strop)
    mistni, vzdalena = hlavni_vetve(r)
    if not mistni and not vzdalena:
        raise Zastaveno(f"větev {HLAVNI} v repozitáři není")
    if not mistni or not vzdalena or mistni == vzdalena:
        return vzdalena or mistni
    if r.predek(vzdalena, mistni):
        if nese_kod(r, mistni, vzdalena, "HEAD"):
            raise Ceka(popis_nepushnutych(r, mistni, vzdalena, "HEAD"), pozory)
        if r.radek("rev-list", "--no-merges", "-n", "1", mistni, f"^{vzdalena}", "^HEAD"):
            return mistni
        pull, povyseni = slouceni_navic(r, mistni, vzdalena)
        if pull and povyseni:
            raise MainRucne(f"{HLAVNI} nese nedokončené povýšení téhle větve ({zkr(povyseni[0])}) a nad ním sloučení z git pull "
                            f"({zkr(pull[0])}), které nástroj projektu nedokončí ani nevrátí; {HLAVNI} musí srovnat člověk: nenese-li produkce "
                            f"z povýšení nic, ani migrace, vrátit ho na origin/{HLAVNI} (jeho commity má větev), jinak ho pushnout")
        return mistni if pull else vzdalena
    if not r.predek(mistni, vzdalena):
        raise Zastaveno(f"{HLAVNI} ({zkr(mistni)}) a origin/{HLAVNI} ({zkr(vzdalena)}) se rozešly; srovnat je musí člověk")
    pozory.append(f"místní {HLAVNI} je za origin/{HLAVNI}; před povýšením: {posun_hlavni(r)}")
    return vzdalena


def commity_s_kodem(r, commit, *bez):
    """(výčet „(N): hash předmět; …“, stáří nejnovějšího v minutách). Commity jen s dokumenty v něm nejsou: čekání nezpůsobily."""
    def vypis(*cesty):
        return text(r.git("log", "--first-parent", "--format=%ct %h %s", commit, *(f"^{x}" for x in bez), "--", *cesty).stdout).splitlines()
    commity = [c.split(" ", 1) for c in vypis(*KOD) or vypis()]
    return (f"({len(commity)}): " + "; ".join(c[:90] for _, c in commity[:5]) + (f"; a dalších {len(commity) - 5}" if len(commity) > 5 else ""),
            max(0, int(time.time() - int(commity[0][0])) // 60))


def popis_nepushnutych(r, commit, *bez, hned=False):
    """Které commity main drží a jak dlouho; po CEKA_MIN (nebo hned) i co s nimi má udělat majitel."""
    vycet, minut = commity_s_kodem(r, commit, *bez)
    veta = f"{HLAVNI} nese nepushnuté commity {vycet} · poslední před {minut} min"
    if minut < CEKA_MIN and not hned:
        return veta + ", nejspíš se ještě nasazují"
    return veta + (f" · majitel: co se nasazuje, dokonči; co se nenasazuje, jen pushni (git push origin {HLAVNI}); sloučení, které na "
                   "produkci nepůjde, vrať nástrojem projektu")


def posun_hlavni(r):
    """Příkaz, který místní hlavní větev posune na vzdálenou, ať je rozbalená kdekoli."""
    slozka = slozka_hlavni(r)
    return f"git -C {shlex.quote(slozka)} merge --ff-only origin/{HLAVNI}" if slozka else f"git fetch . origin/{HLAVNI}:{HLAVNI}"


def slozky(r):
    """{pracovní složka repozitáře: její větev, nebo prázdno}"""
    ven, slozka = {}, None
    for radek in text(r.git("worktree", "list", "--porcelain").stdout).splitlines():
        if radek.startswith("worktree "):
            slozka = radek[len("worktree "):]
            ven[slozka] = ""
        elif radek.startswith("branch refs/heads/"):
            ven[slozka] = radek[len("branch refs/heads/"):]
    return ven


def slozka_hlavni(r):
    """Pracovní složka s rozbalenou hlavní větví, jinak None."""
    return next((s for s, vetev in slozky(r).items() if vetev == HLAVNI), None)


def prekazka(cwd, strop=20, i_neoverene=False):
    """(druh, věta), proč větev zatím nesmí na slot ani na produkci, jinak None. Druhy: nutne (chybí jí commit hlavní větve), ceka
    (hlavní větev nese nepushnutý kód), zastaveno (hlavní větev musí srovnat člověk), nedokonceno (sloučení nebo jeho vrácení se
    přerušilo), s i_neoverene i neovereno. Bez gitu nebo hlavní větve None: kontrola nesmí zastavit běh jen proto, že nejde provést.
    Brána projektu chce ve větvi celý main, proto je nutne i jediné chybějící sloučení. Chybět smí jen vlastní nepushnuté
    (nedokončené povýšení téže větve): to do srovnání nedává už cil(), bez origin se pozná podle toho, že nic jiného nechybí."""
    try:
        r = Repo(cwd)
        if prerusene_vraceni(r):
            return "nedokonceno", PRERUSENE_VRACENI
        z = zaznam(r)
        if z and not z.get("dokonceno"):
            return "nedokonceno", f"srovnání s hlavní větví není dokončené: {co_zbyva(r, z)}"
        c = cil(r, [], strop)
        commity = r.radek("rev-list", "--no-merges", "-n", "1", f"HEAD..{c}")
        if commity or (hlavni_vetve(r)[1] and not r.predek(c, "HEAD")):
            return "nutne", f"větev nemá commit {c[:12]} hlavní větve, mezitím " + (
                "se povýšil jiný běh" if nese_kod(r, c, "HEAD") else "v ní přibyly dokumenty" if commity else "v ní přibylo jen sloučení")
        if i_neoverene and not overene(r, z):
            return "neovereno", f"sloučení {zkr(z['commit'])} s hlavní větví ještě neověřilo kolečko"
    except Ceka as e:
        return "ceka", str(e)
    except MainRucne as e:
        return "zastaveno", str(e)
    except Zastaveno:
        pass
    return None


def opusteny_main(r, predek, c):
    """Podoba main, kterou větev převzala a main ji mezitím opustil: nepushnutý commit s dokumenty přepsal (--amend) nebo zahodil
    (reset na origin). Podle reflogu, jinak None. Podoba, kterou větev převzala dřív než společného předka, už srovnaná je. Podoba
    s kódem, který v main není, se nebere: může jít o vlastní práci větve, kterou main přijal a vrátil."""
    mimo = [x for x in (predek, hlavni_vetve(r)[0]) if x]
    for radek in r.radek("rev-list", "--first-parent", "--merges", "--parents", f"{predek}..HEAD").splitlines():
        prvni = radek.split()[1]
        if not r.predek(predek, prvni):   # tímhle sloučením se společný předek do větve dostal
            mimo.append(prvni)
            break
    ve_vetvi = set(r.radek("rev-list", "HEAD", *(f"^{x}" for x in mimo)).split())
    podoba = next((x for x in r.radek("log", "-g", "--format=%H", f"refs/heads/{HLAVNI}").split() if x in ve_vetvi), None)
    return podoba if podoba and not nese_kod(r, podoba, c) else None


def slug_behu(r, commit, strom):
    """Slug běhu, jehož dokumenty hlavní větev nese živé: z nadpisu handoffu, jinak z pole vize prvního PRD."""
    if "docs/handoff.md" in strom:
        m = re.search(r"^# (?:Běh vize|Údržbový běh)\s+(\S+)", text(r.obsah(strom["docs/handoff.md"][1])), re.M)
        if m:
            return m.group(1)
    for cesta in sorted(strom):
        if cesta.startswith("docs/prd/"):
            m = re.search(r"^vize:\s*(\S+)", text(r.obsah(strom[cesta][1])), re.M)
            if m:
                return re.sub(r"\.md$", "", os.path.basename(m.group(1)))
    return f"{HLAVNI}-{zkr(commit)}"


def slozky_migraci(strom):
    return {os.path.dirname(os.path.dirname(c)) for c in strom if c.endswith("/meta/_journal.json")}


def kolize_migraci(r, za, zb, a, b):
    """[{slozka, vetev: [tag…], hlavni: [tag…]}]: složky migrací, do kterých obě strany přidaly soubor."""
    ven = []
    for d in sorted(slozky_migraci(r.strom(a)) & slozky_migraci(r.strom(b))):
        nove = [sorted(os.path.splitext(os.path.basename(c))[0] for c, stav in z.items() if stav == "A" and os.path.dirname(c) == d)
                for z in (za, zb)]
        if nove[0] and nove[1]:
            ven.append({"slozka": d, "vetev": nove[0], "hlavni": nove[1]})
    return ven


def zmeny(r, od, do):
    """{cesta: stav} souborů mimo docs/ změněných mezi commity; přejmenování jako smazání a přidání."""
    kusy = r.soubory("diff", "--name-status", "--no-renames", "-z", od, do, "--", ".", ":(exclude)docs")
    return dict(zip(kusy[1::2], kusy[::2]))


def rezy_behu(r, zaklad):
    """{číslo řezu | „kolecko“: {soubory}} z commitů větve „rez NN: …“ a „kolecko: …“."""
    ven, akt = {}, None
    for z in text(r.git("log", "--first-parent", "--no-merges", "--no-renames", "--name-only", "--format=%x01%s", f"{zaklad}..HEAD", "--", ".", ":(exclude)docs").stdout).splitlines():
        if z.startswith("\x01"):
            m = re.match(r"[rř]ez (\d+)([a-z]?)\b", z[1:])
            akt = f"{int(m.group(1)):02d}{m.group(2)}" if m else "kolecko" if z.startswith("\x01kolecko") else None
        elif z and akt:
            ven.setdefault(akt, set()).add(z)
    return ven


def rozbor(r, c):
    """Co srovnání potká, bez zásahu do stromu."""
    zaklad = r.radek("merge-base", "HEAD", c)
    if not zaklad:
        raise Zastaveno(f"větev a {HLAVNI} nemají společného předka")
    za, zb = zmeny(r, zaklad, "HEAD"), zmeny(r, zaklad, c)
    p = r.git("merge-tree", "--write-tree", "--name-only", "--no-messages", "-z", "HEAD", c, ok=(0, 1))
    kolize = kolize_migraci(r, za, zb, "HEAD", c)
    vse = [x for x in text(p.stdout).split("\0")[1:] if x]
    return {"main": c, "predek": zaklad, "commitu": int(r.radek("rev-list", "--count", f"HEAD..{c}") or 0),
            "slug": slug_behu(r, c, r.strom(c, "docs/")), "konflikty": sorted(set(kodove(vse, kolize))), "kolize": kolize,
            "spolecne": sorted(set(za) & set(zb)), "rezy": sorted(k for k, v in rezy_behu(r, zaklad).items() if v & set(zb)),
            "zmeneno_v_main": len(zb)}


def kodove(cesty, kolize):
    """Konflikty, které řeší člověk nebo agent: bez docs/ (skládá je skript) a bez journalu a snímků migrací v kolizi (nástroj projektu)."""
    meta = tuple(k["slozka"] + "/meta/" for k in kolize)
    return [c for c in cesty if not c.startswith("docs/") and not (meta and c.startswith(meta))]


# ---------- skládání dokumentů ----------

def neprazdne(obsah):
    return [x for x in text(obsah).split("\n") if x.strip()]


def je_zivy(cesta, trvale):
    return cesta in ZIVE or (cesta.startswith(("docs/prd/", "docs/e2e/")) and cesta not in trvale)


class Dokumenty:
    """docs/ výsledku z obou commitů; nic nezapisuje do indexu ani do stromu. opusteny = podoba main, kterou větev nese a main ne."""

    def __init__(self, r, zaklad, opusteny, a, b, slug):
        self.r, self.slug, self.zaklad, self.opusteny = r, slug, zaklad, opusteny
        self.fu, self.odkazy = modul("follow-ups"), modul("odkazy-archivu")
        self.spolecny, self.a, self.b = (r.strom(x, "docs/") for x in (zaklad, a, b))
        self.trvale = trvale_soubory()
        self.ven = {}
        self.do_archivu, self.slozene, self.k_posouzeni, self.zprava_fu = [], [], [], ""
        self.prepsane = []   # soubory kódu, ve kterých odkazy_v_kodu() přepsal odkaz
        self.obsahove = {}   # cesta výsledku → (obsah z main, obsah předka) pro pojistku po řádcích
        self.smazane, self.ustoupilo = [], []   # co z větve odešlo podle main: soubory, řádky výpisu
        self.jine_zneni = set()   # dokumenty z opuštěného commitu, které main nese dál v jiném znění
        self.z = self.predek_dokumentu(r.strom(opusteny, "docs/")) if opusteny else self.spolecny

    def radky(self, v):
        return neprazdne(self.r.obsah(v[1])) if v else []

    def pod_nadpisy(self, v):
        """[(nadpis, řádek)…]: řádek přesunutý pod jiný nadpis je jiný."""
        ven, nadpis = [], ""
        for x in self.radky(v):
            nadpis = x if re.match(r"#{1,6}\s", x) else nadpis
            ven.append((nadpis, x))
        return ven

    def nese(self, vb, vp, vq):
        """Má znění vb změnu vp → vq? Ano, když by v něm její sloučení nic nezměnilo; tak se pozná i přesun řádku. Kde se se změnami
        main kříží, rozhodnou řádky pod svým nadpisem: přidané v něm jsou a odebrané ne."""
        if vb is None or vq is None:
            return vb == vq
        s = self.slij(*(self.r.obsah(v[1]) for v in (vb, vp, vq)))
        if s.returncode == 0:
            return neprazdne(s.stdout) == self.radky(vb)
        b, p, q = (set(self.pod_nadpisy(v)) for v in (vb, vp, vq))
        return p != q and q - p <= b and not (p - q) & b

    def predek_dokumentu(self, opusteny):
        """Předek po souborech. Změna z opuštěného commitu, kterou main nese, je předek, a stejně první znění dokumentu, který main
        založil znovu: od společného předku by ho založily obě strany a výsledek by nesl obě znění. Co main nenese, zůstává změnou
        větve: jestli ji zahodil schválně (--amend), nebo jen cestou (reset na origin), skript nerozhoduje."""
        ven = dict(self.spolecny)
        for c in sorted({*ven, *opusteny}):
            vp, vq, va, vb = (s.get(c) for s in (self.spolecny, opusteny, self.a, self.b))
            if vp == vq:
                continue
            if vb == vq or (vb and (vp is None or self.nese(vb, vp, vq))):
                ven.pop(c, None)
                ven.update({c: vq} if vq else {})
                self.jine_zneni |= {c} if vp is None and vb != vq else set()
            elif va and not self.zivy(c) and not c.startswith("docs/archive/"):
                mam = {*self.pod_nadpisy(vp), *self.pod_nadpisy(vb)}
                nove = [x[1] for x in self.pod_nadpisy(vq) if x not in mam]
                self.k_posouzeni.append(f"{c}: větev ho převzala z {HLAVNI}, který tuhle změnu mezitím nemá ("
                                        + (f"„{nove[0].strip()[:80]}“" if nove else f"git diff {zkr(self.zaklad)} {zkr(self.opusteny)} -- {c}") + ")"
                                        + f"; zůstalo znění větve, změnu odeber, jen když ji {HLAVNI} zahodil schválně")
        return ven

    def zivy(self, cesta):
        return je_zivy(cesta, self.trvale)

    def archiv(self, cesta):
        return self.odkazy.archivni_cesta(self.slug, cesta)

    def slozit(self):
        for c, v in self.a.items():
            if c != FOLLOW_UPS:
                self.ven[c] = v
        for c, v in sorted(self.b.items()):
            if self.zivy(c) or c == FOLLOW_UPS:
                continue
            self.trojcestne(c, self.a.get(c), v, self.z.get(c))
        for c in self.z:   # smazané v main a ve větvi beze změny
            if c in self.a and c not in self.b and not self.zivy(c) and c != FOLLOW_UPS:
                if self.a[c] == self.z[c]:
                    self.ven.pop(c, None)
                    self.smazane.append(c)
                else:
                    self.k_posouzeni.append(f"{c}: smazaný v {HLAVNI}, změněný ve větvi (zůstal)")
        for c, v in sorted(self.b.items()):
            if self.zivy(c) and self.z.get(c) != v:
                kam = self.archiv(c)
                self.trojcestne(kam, self.ven.get(kam), v, self.z.get(c))
                self.do_archivu.append(c)
        self.follow_ups()
        self.pojistka()

    def trojcestne(self, cesta, va, vb, vz):
        if va == vb or vb == vz:
            if vb == vz and va is None:
                return   # smazaný ve větvi, v main beze změny
            self.ven[cesta] = va or vb
            return
        if va is None or va == vz:
            if va is None and vz is not None and not cesta.startswith("docs/archive/"):
                self.k_posouzeni.append(f"{cesta}: smazaný ve větvi, změněný v {HLAVNI} (zůstal)")
            self.ven[cesta] = vb
            return
        obsahy = [self.r.obsah(v[1]) if v else b"" for v in (va, vz, vb)]
        if not cesta.endswith((".md", ".txt")) or b"\0" in obsahy[0] + obsahy[2]:
            vedle = self.archiv(cesta)
            self.ven[cesta], self.ven[vedle] = va, vb
            self.k_posouzeni.append(f"{cesta}: změněný na obou stranách, zůstal z větve; verze z {HLAVNI} je {vedle}")
            return
        vysledek, mista = self.sloucit_radky(*obsahy)
        self.ven[cesta] = (va[0], self.r.uloz(vysledek))
        self.slozene.append(cesta)
        self.obsahove[cesta] = (obsahy[2], obsahy[1])
        if cesta.startswith("docs/archive/"):   # archiv je záznam, nikdo ho nedolaďuje
            return
        self.k_posouzeni += [f"{cesta}:{m}" for m in mista] if vz else [
            f"{cesta}: založily ho obě strany různě, jsou v něm obě znění; nech platné (u vize jiného běhu to z {HLAVNI}), nebo je spoj"]

    def slij(self, a, z, b, *volby):
        """git merge-file nad obsahy: změna z → b sloučená do a (návratovka 0 = bez konfliktu)."""
        with tempfile.TemporaryDirectory(prefix="srovnani-") as d:
            cesty = [os.path.join(d, n) for n in ("vetev", "predek", "main")]
            for c, o in zip(cesty, (a, z, b)):
                with open(c, "wb") as f:
                    f.write(o)
            return self.r.git("merge-file", "-p", *volby, *cesty, ok=None)

    @staticmethod
    def oddel(slozene, *zdroje):
        """Prázdný řádek mezi bloky, které vedle sebe postavilo až sloučení (nadpis pod odstavcem druhé strany, odstavec pod tabulkou):
        jinak je formátovač projektu odmítne. Sousedství, které měla už některá strana, a bloky kódu zůstanou, jak jsou."""
        def druh(x):
            m = re.match(r"(#{1,6}\s)|(\s*(?:[-*+]|\d+[.)])\s)|(\s*\|)|(\s*>)|(\s*```)|(\s+\S)", x)
            return m.lastindex if m else 0
        mam = {p for o in zdroje for r in [text(o).splitlines()] for p in zip(r, r[1:])}
        ven, kod = [], False
        for x in text(slozene).splitlines(keepends=True):
            ted = x.rstrip("\r\n")
            pred = ven[-1].rstrip("\r\n") if ven else ""
            if not kod and pred.strip() and ted.strip() and (pred, ted) not in mam and druh(ted) != 6 \
                    and (druh(pred) != druh(ted) or druh(ted) in (1, 5)):
                ven.append("\n")
            kod ^= ted.lstrip().startswith("```")
            ven.append(x)
        return "".join(ven).encode()

    def sloucit_radky(self, a, z, b):
        """(obsah sloučený po řádcích, místa k posouzení). Kde obě strany změnily tytéž řádky, zůstanou obě znění pod sebou."""
        union, hunky = self.slij(a, z, b, "--union"), self.slij(a, z, b, "--diff3")
        if union.returncode or hunky.returncode < 0 or hunky.returncode > 127:
            raise Zastaveno(f"git merge-file: {text(union.stderr + hunky.stderr).strip()[:200]}")
        slozene = self.oddel(union.stdout, a, b)
        vysledek = text(slozene).splitlines()
        mista = []
        for m in re.finditer(r"^<{7}[^\n]*\n(.*?)^\|{7}[^\n]*\n(.*?)^={7}\n(.*?)^>{7}[^\n]*\n", text(hunky.stdout), re.M | re.S):
            if m.group(2).strip():
                prvni = (m.group(1) or m.group(3)).split("\n")[0]
                kde = vysledek.index(prvni) + 1 if prvni in vysledek else "?"
                mista.append(f"{kde}: tytéž řádky změnily obě strany, zůstala obě znění: {prvni.strip()[:100]}")
        # číslované položky (R12, U3 …) přidané oběma stranami pod týmž číslem
        def cisla(o):
            return set(re.findall(r"^\s*(?:[-*]\s+|#+\s+)?(?:\*\*)?([A-Z]{1,3}\d+)\b", text(o), re.M))
        spolecna = (cisla(a) & cisla(b)) - cisla(z)
        mista += [f" číslo {c} přidaly obě strany, přečísluj to z větve" for c in sorted(spolecna)]
        return slozene, mista

    # follow-ups po položkách

    def klic(self, t):
        t = self.fu.bez_znacek(t)
        m = re.match(r"~~(.*?)~~", t)
        t = self.fu.bez_znacek(m.group(1)) if m else t
        return " ".join(self.odkazy.ziva_cesta(t.replace("~~", "")).split())

    def seznam(self, blob):
        """(řádky, [(od, do, uzavřená, klíč)…])"""
        radky = text(self.r.obsah(blob[1])).split("\n") if blob else []
        return radky, [(od, do, u, self.klic(t)) for od, do, u, t in self.fu.bloky(radky)]

    def uzavrene_v_archivu(self, strom):
        """Klíče položek, které strana při startu svého běhu odložila do archivu a předek je tam neměl."""
        ven = set()
        for c, v in strom.items():
            if c.startswith("docs/archive/") and c.endswith("/" + UZAVRENE) and self.z.get(c) != v:
                ven |= {k for _, _, u, k in self.seznam(v)[1] if u}
        return ven

    def follow_ups(self):
        va, vb, vz = (s.get(FOLLOW_UPS) for s in (self.a, self.b, self.z))
        if vb is None or va is None or vb == vz:
            if va or vb:
                self.ven[FOLLOW_UPS] = va or vb
            return
        (ra, pa), (rb, pb), (rz, pz) = (self.seznam(v) for v in (va, vb, vz))
        presunute = {c for c in self.b if self.zivy(c) and self.z.get(c) != self.b[c]}

        def z_main(od, do):
            return [self.na_archiv(x, presunute) for x in rb[od:do]]

        def ziva(kus):
            return [self.odkazy.ziva_cesta(x) for x in kus]
        uz_b = {k: (od, do) for od, do, u, k in pb if u}
        arch_b = self.uzavrene_v_archivu(self.b)
        otevrene_b = {k: (od, do) for od, do, u, k in pb if not u}
        otevrene_z = {k: ziva(rz[od:do]) for od, do, u, k in pz if not u}
        radky, posun = list(ra), 0
        uzavreno = zmeneno = 0
        for od, do, u, k in pa:
            if u:
                continue
            nove = None
            if k in uz_b and k not in otevrene_b:
                nove, uzavreno = z_main(*uz_b[k]), uzavreno + 1
            elif k in arch_b and k not in otevrene_b:
                nove, uzavreno = [], uzavreno + 1
            elif k in otevrene_b and ziva(ra[od:do]) == otevrene_z.get(k) != ziva(rb[slice(*otevrene_b[k])]):
                nove, zmeneno = z_main(*otevrene_b[k]), zmeneno + 1
            if nove is not None:
                radky[od + posun:do + posun] = nove
                posun += len(nove) - (do - od)
        # přírůstky z main: otevřené položky a próza pod vlastní nadpisy, uzavřené do archivu běhu z main
        zname = {k for _, _, _, k in pa} | self.uzavrene_v_archivu(self.a)
        zbyva = Counter(k for _, _, _, k in pz)
        proza_z = Counter(x.strip() for x in rz)
        zacatky = {od: (do, u, k) for od, do, u, k in pb}
        pridat, uzavrene, nadpis, otevrenych, i = [], [], None, 0, 0

        def pripoj(kus):
            nonlocal nadpis
            if nadpis:
                pridat.extend([nadpis, ""] if pridat and not pridat[-1].strip() else ["", nadpis, ""])
                nadpis = None
            pridat.extend(kus)
        while i < len(rb):
            if i in zacatky:
                do, u, k = zacatky[i]
                stara = zbyva[k] > 0
                zbyva[k] -= 1
                if u and k not in zname:
                    uzavrene += z_main(i, do)
                elif not u and not stara and k not in zname:
                    pripoj(z_main(i, do))
                    otevrenych += 1
                i = do
                continue
            if re.match(r"#{1,6}\s", rb[i]):
                nadpis = re.sub(r"^#\s", "## ", rb[i].rstrip()) + ("" if self.slug in rb[i] else f" ({self.slug})")
            elif not rb[i].strip():
                if pridat and pridat[-1].strip() and not nadpis:
                    pridat.append("")
            elif proza_z[rb[i].strip()] > 0:
                proza_z[rb[i].strip()] -= 1
            else:
                pripoj([self.na_archiv(rb[i], presunute)])
            i += 1
        for seznam in (radky, pridat):
            while seznam and not seznam[-1].strip():
                seznam.pop()
        self.ven[FOLLOW_UPS] = (va[0], self.r.uloz(("\n".join(radky + pridat) + "\n").encode()))
        if uzavrene:
            kam = f"docs/archive/{self.slug}/{UZAVRENE}"
            dosud = self.r.obsah(self.ven[kam][1]) if kam in self.ven else b""
            chybi = [x for x in uzavrene if x.strip() and x not in text(dosud).split("\n")]
            if chybi:
                self.ven[kam] = (va[0], self.r.uloz(dosud + ("\n".join(chybi) + "\n").encode()))
        self.zprava_fu = f"follow-ups: z {HLAVNI} přibylo otevřených {otevrenych}, uzavřených {uzavreno}, změněných {zmeneno}"
        # pojistka po položkách: každá položka obou stran je ve výsledku nebo v archivu
        mam = {k for _, _, _, k in self.seznam(self.ven[FOLLOW_UPS])[1]}
        for c, v in self.ven.items():
            if c.startswith("docs/archive/") and c.endswith("/" + UZAVRENE):
                mam |= {k for _, _, _, k in self.seznam(v)[1]}
        chybi = [k for _, _, _, k in pa + [x for x in pb if x[3] not in {y[3] for y in pz}] if k not in mam]
        if chybi:
            raise Zastaveno(f"follow-ups: {len(chybi)} položek by se ztratilo (první: {chybi[0][:100]})")
        zmizele = [k for k in otevrene_z if k not in otevrene_b and k not in uz_b and k not in arch_b and k in {x[3] for x in pa if not x[2]}]
        if zmizele:
            self.k_posouzeni.append(f"{FOLLOW_UPS}: {len(zmizele)} položek, které {HLAVNI} přepsal nebo smazal, je z větve dál otevřených: "
                                    + "; ".join(z[:70] for z in zmizele[:5]))

    def na_archiv(self, radek, presunute):
        return self.odkazy.VZOR.sub(lambda m: self.archiv(m.group(0)) if m.group(0) in presunute else m.group(0), radek)

    def pojistka(self):
        """Každý dokument obou stran je ve výsledku: celý, nebo sloučený po řádcích, nebo ho druhá strana vědomě nahradila. Větev se
        měří proti společnému předku: co má navíc, smí ustoupit jen jinému znění z main, a výpis to řekne."""
        bloby = {v[1] for v in self.ven.values()}
        spolecne = {v[1] for v in self.spolecny.values()}
        stare = spolecne | {v[1] for v in self.z.values()}
        ztracene = []
        for c, v in sorted(self.a.items()):
            if v[1] in bloby or v[1] in spolecne or c == FOLLOW_UPS:
                continue
            mam = {*self.radky(self.ven.get(c)), *self.radky(self.spolecny.get(c))}
            chybi = [x for x in self.radky(v) if x not in mam]
            if chybi and c in self.jine_zneni:
                self.ustoupilo.append(f"{c} (řádků pryč {len(chybi)}; dřívější: git show {zkr(self.opusteny)}:{c})")
            elif chybi or c not in self.ven:
                ztracene.append(f"{c} (větve)" + (f": řádek „{chybi[0].strip()[:80]}“" if chybi else ""))
        for c, v in self.b.items():
            kam = self.archiv(c) if self.zivy(c) else c
            if not (v[1] in bloby or v[1] in stare or c == FOLLOW_UPS or kam in self.obsahove or c.endswith("/" + UZAVRENE)):
                ztracene.append(f"{c} ({HLAVNI})")
        for c, (obsah, predek) in self.obsahove.items():
            mam = {*self.radky(self.ven[c]), *text(predek).split("\n")}
            chybi = [x for x in text(obsah).split("\n") if x.strip() and x not in mam]
            if chybi:
                ztracene.append(f"{c}: řádek „{chybi[0].strip()[:80]}“")
        if ztracene:
            raise Zastaveno("dokumenty by se ztratily: " + "; ".join(ztracene[:5]))

    def do_stromu(self):
        """Index i pracovní strom docs/ podle výsledku."""
        r = self.r
        v_indexu = {x.split("\t", 1)[1] for x in r.soubory("ls-files", "-s", "-z", "--", "docs/")}
        # Mazat dřív než psát index: soubor jiného běhu, který by po pádu zůstal ve stromě a v indexu už ne, by zahod měl za zápisek
        # běhu a nechal ho. Soubor, který nepřinesl git, tu zůstane.
        for c in (v_indexu | set(self.a) | set(self.b)) - set(self.ven):
            smaz(r, c)
        vstup = "".join(f"0 {NULA}\t{c}\0" for c in v_indexu) + "".join(f"{m} {h}\t{c}\0" for c, (m, h) in self.ven.items())
        r.git("update-index", "-z", "--index-info", vstup=vstup.encode())
        r.git("checkout-index", "-u", "-f", "-z", "--stdin", vstup="".join(c + "\0" for c in self.ven).encode())

    def odkazy_v_kodu(self, a, b):
        """Odkazy z kódu, které přinesl main a míří na dokumenty přesunuté do archivu; vrátí řádky výpisu."""
        r = self.r
        presunute = {c for c in self.do_archivu if self.odkazy.VZOR.fullmatch(c)}
        if not presunute:
            return []
        p = r.git("grep", "-z", "-l", "-I", "-E", self.odkazy.VZOR.pattern, b, "--", ".", ":(exclude)docs", ok=(0, 1))
        ven = []
        strom_a = r.strom(a)
        for zaznam in [x for x in text(p.stdout).split("\0") if x]:
            c = zaznam.split(":", 1)[1]
            plna = os.path.join(r.cwd, c)
            z_vetve = set(text(r.obsah(strom_a[c][1])).split("\n")) if c in strom_a else set()
            z_main = set(text(r.git("show", f"{b}:{c}").stdout).split("\n")) - z_vetve
            if not os.path.isfile(plna) or os.path.islink(plna):
                continue
            with open(plna, encoding="utf-8", errors="surrogateescape", newline="") as f:
                radky = f.read().split("\n")
            nove = [self.na_archiv(x, presunute) if x in z_main else x for x in radky]
            pocet = sum(1 for x, y in zip(radky, nove) if x != y)
            if not pocet:
                continue
            if self.odkazy.je_migrace(c) or self.odkazy.je_test_nebo_fixtura(c):
                ven.append(f"nepřepsáno (migrace nebo test): {c} (odkazů: {pocet})")
                continue
            with open(plna, "w", encoding="utf-8", errors="surrogateescape", newline="") as f:
                f.write("\n".join(nove))
            self.prepsane.append(c)
            ven.append(f"přepsáno na archiv: {c} (odkazů: {pocet})")
        return ven


def smaz(r, cesta):
    plna = os.path.join(r.cwd, cesta)
    try:
        os.remove(plna)
    except FileNotFoundError:
        return
    slozka = os.path.dirname(plna)
    while slozka.startswith(os.path.join(r.cwd, "docs") + os.sep):
        try:
            os.rmdir(slozka)
        except OSError:
            break
        slozka = os.path.dirname(slozka)


# ---------- stav rozdělaného srovnání ----------

def cesta_stavu(r):
    return os.path.join(r.cwd, STAV)


def rozdelane(r):
    """Záznam srovnání, jehož sloučení je v tomhle stromě otevřené; jinak None."""
    hlava = r.otevrene()
    z = nacti(cesta_stavu(r))
    if not hlava:
        return None
    if z.get("main") != hlava:
        raise Zastaveno(f"ve stromě je rozdělané sloučení {zkr(hlava)}, které nezačal srovnani.py; dokonči ho nebo zruš ručně")
    return z


PRERUSENE_VRACENI = "vracení sloučení s hlavní větví se přerušilo, zápisky běhu jsou stranou; dokonči ho příkazem zahod"


def prerusene_vraceni(r):
    """Záznam srovnání, které zahod nedovrátil: strom už je před sloučením, odložené soubory běhu v něm ještě nejsou. Jinak None."""
    z = nacti(cesta_stavu(r))
    return z if z.get("vraci") and not r.otevrene() else None


def slozene(r):
    """Jako rozdelane(), jen se složenými dokumenty: zacni přerušené dřív nechalo v docs/ směs od gitu, tu nejde dokončit."""
    z = rozdelane(r)
    if (z or {}).get("vraci") or prerusene_vraceni(r):
        raise Zastaveno(PRERUSENE_VRACENI)
    if z and z.get("stav") == "zacato":
        raise Zastaveno(f"sloučení {zkr(z['main'])} se přerušilo dřív, než skript složil dokumenty; vrať strom příkazem zahod a začni znovu")
    return z


def zaznam(r):
    """Záznam commitnutého srovnání téhle větve, jinak {}. Commit hledá v historii podle rodičů: dokonci mohlo skončit dřív, než ho
    zapsalo, a HEAD mohl od té doby poskočit."""
    z = nacti(cesta_stavu(r))
    if not z.get("pred") or z.get("vetev") != r.vetev() or r.otevrene():
        return {}
    for radek in text(r.git("rev-list", "--first-parent", "--merges", "--parents", f"{z['pred']}..HEAD", ok=None).stdout).splitlines():
        commit, *rodice = radek.split()
        if rodice == [z["pred"], z.get("main")]:
            return dict(z, stav="commitnuto", commit=commit)
    return {}


def drzeny_slot(r):
    return nacti(os.path.join(r.cwd, SLOT)).get("slot")


def co_zbyva(r, z):
    slot = drzeny_slot(r) if z.get("kolize") else None
    return f"sloučení {zkr(z['commit'])} je commitnuté, " + (f"slot {slot} čeká na obnovu databáze" if slot else "dokonci se přerušilo") + "; pusť dokonci"


def ma_se_overit(r, z):
    """Celé finále, které by sloučení změřilo, už nepřijde: běh má závěrečnou zprávu nebo výsledek kolečka. Kolečko zastavené před
    nasazením změří všechno kromě review souborů, které mají obě strany."""
    je = lambda *cesta: os.path.exists(os.path.join(r.cwd, "docs", *cesta))   # noqa: E731
    return bool(z.get("predchozi")) or je("zaverecna-zprava.md") or je(".vysledek-kolecko.json") or (
        je(".kolecko.json") and bool(z.get("konflikty") or z.get("spolecne")))


def overene(r, z):
    """Commitnuté srovnání ověření nepotřebuje, nebo ho kolečko změřilo (začátek hashe v souboru výsledku píše závěr bloku)."""
    overeno = str(nacti(os.path.join(r.cwd, VYSLEDEK)).get("overeno") or "")
    return not z.get("overit") or (len(overeno) >= 8 and z["commit"].startswith(overeno))


def k_overeni(cwd):
    """{commit, soubory, rezy} commitnutého srovnání pro kolečko, nebo None; se srovnáními před ním, která nikdo neověřil. Po kolizi
    migrací je databáze slotu nová: všechny řezy běhu se scénáři. Srovnání s rozborem nese místo soubory jejich rozdělení pro
    review, skupiny [{nazev, soubory}], a cestu k rozboru."""
    r = Repo(cwd)
    z = zaznam(r)
    if not z:
        return None
    ven = {"commit": z["commit"], "soubory": set(), "rezy": set()}
    skupiny, rozbory = [], []
    while z:
        ven["soubory"] |= {*(z.get("konflikty") or []), *(z.get("spolecne") or []), *zasahy(r, z)}
        skupiny += z.get("skupiny") or []
        rozbory += [z["rozbor"]] if z.get("rozbor") else []
        ven["rezy"] |= set(z.get("rezy") or [])
        if z.get("kolize"):
            jmena = os.listdir(os.path.join(r.cwd, "docs", "e2e")) if os.path.isdir(os.path.join(r.cwd, "docs", "e2e")) else []
            ven["rezy"] |= {m.group(1) or "kolecko" for m in (re.fullmatch(r"rez-(\d+[a-z]?)\.md|kolecko\.md", j) for j in jmena) if m}
        z = z.get("predchozi")
    zbytek, casti = ven["soubory"], []
    for s in skupiny:
        casti.append({"nazev": s["nazev"], "soubory": sorted(zbytek & set(s["soubory"]))})
        zbytek = zbytek - set(s["soubory"])
    casti = [s for s in [*casti, {"nazev": "mimo skupiny rozboru", "soubory": sorted(zbytek)}] if s["soubory"]]
    ven = {k: v if k == "commit" else sorted(v) for k, v in ven.items()}
    if len(casti) > 1 and skupiny:
        del ven["soubory"]
        ven.update(skupiny=casti, rozbor=" a ".join(rozbory))
    return ven


def zasahy(r, z):
    """Soubory, které ve sloučení nemají znění ani jedné strany: změnily je obě, nebo do nich sáhl agent při řešení konfliktů.
    Soubor, ve kterém jen skript přepsal odkaz na archiv, mezi ně nepatří."""
    cesty = kodove(r.soubory("diff-tree", "-c", "-r", "--no-commit-id", "--name-only", "-z", z["commit"]), z.get("kolize") or [])
    odkazy = z.get("odkazy") or {}
    return [c for c in cesty if c not in odkazy or r.radek("rev-parse", f"{z['commit']}:{c}") != odkazy[c]]


def nevyresene(r, zaznam):
    """{soubor: řádek výpisu} konfliktů v kódu, které ještě stojí: soubor se značkou, nebo konflikt bez značek (smazaný na jedné
    straně, binární), o kterém nikdo nerozhodl."""
    v_indexu = set(r.v_konfliktu())
    zbyva = {}
    for c in sorted(set(zaznam.get("konflikty") or []) | set(kodove(v_indexu, zaznam.get("kolize") or []))):
        plna = os.path.join(r.cwd, c)
        try:
            with open(plna, "rb") as f:
                obsah = f.read()
        except OSError:
            if c in v_indexu:
                zbyva[c] = f"{c} (chybí ve stromě: srovnani.py rozhodni)"
            continue
        if ZNACKA_KONFLIKTU.search(text(obsah)):
            zbyva[c] = c
        elif c in v_indexu and c in (zaznam.get("bez_znacek") or []):
            zbyva[c] = f"{c} (konflikt bez značek: srovnani.py rozhodni)"
    return zbyva


# ---------- rozdělení konfliktů mezi agenty ----------

def cesta_rozboru(z):
    return ROZBOR.format(zkr(z["main"]))


def seznam_cest(v):
    return isinstance(v, list) and all(isinstance(x, str) and x.strip() for x in v)


def vady_rozboru(z, v):
    """Čím rozbor neplatí: tvar, a soubor bez místa nebo na dvou místech (dva agenti by si ho přepsali)."""
    objekty = {k: v.get(k) or [] for k in ("skupiny", "generovane", "strety")}
    for k, x in objekty.items():
        if not isinstance(x, list) or not all(isinstance(y, dict) for y in x):
            return [f"{k}: čekám seznam objektů"]
    beze_zmeny = v.get("beze_zmeny") or []
    vady = [] if seznam_cest(beze_zmeny) else ["beze_zmeny: čekám seznam cest"]
    for i, s in enumerate(objekty["strety"], 1):
        chybi = [k for k in ("zamer_vetve", "zamer_main", "otazka") if not str(s.get(k) or "").strip()]
        vady += [f"střet {i}: chybí {', '.join(chybi)}"] if chybi else []
        vady += [] if seznam_cest(s.get("soubory")) else [f"střet {i}: soubory musí být seznam cest"]
    mista = {}
    for s in objekty["skupiny"]:
        jmeno = str(s.get("id") or "")
        if not re.fullmatch(KONTRAKT + r"|S[1-9]\d*", jmeno):
            vady.append(f"id skupiny „{jmeno}“: čekám {KONTRAKT}, S1, S2, …")
        chybi = [k for k in ("nazev", "zamer_vetve", "zamer_main", "vysledek") if not str(s.get(k) or "").strip()]
        vady += [f"{jmeno}: chybí {', '.join(chybi)}"] if chybi else []
        if not s.get("soubory") or not seznam_cest(s["soubory"]):
            vady.append(f"{jmeno}: soubory musí být neprázdný seznam cest")
            continue
        for c in set(s["soubory"]):
            mista.setdefault(c, []).append(jmeno)
    vady += [f"id {k} má víc skupin" for k, n in Counter(str(s.get("id")) for s in objekty["skupiny"]).items() if n > 1]
    if vady or objekty["strety"]:
        return vady   # se střetem se nic nerozděluje: po odpovědi majitele vznikne rozbor znovu
    for c in beze_zmeny:
        mista.setdefault(c, []).append("beze_zmeny")
    for c in vyrabene(z, v):
        mista.setdefault(c, []).append("generovane")
    konflikty = set(z.get("konflikty") or [])
    for c in sorted(konflikty | set(kodove(z.get("spolecne") or [], z.get("kolize") or []))):
        if c not in mista:
            vady.append(f"{c} ({'konflikt' if c in konflikty else 'změnily ho obě strany'}) nemá v rozboru místo")
    for c, kde in sorted(mista.items()):
        if len(kde) > 1:
            vady.append(f"{c} je na víc místech: {', '.join(kde)}")
        elif kde == ["beze_zmeny"] and c in konflikty:
            vady.append(f"{c} je v konfliktu, mezi beze_zmeny nepatří")
        elif not kodove([c], z.get("kolize") or []):
            vady.append(f"{c} skládá skript nebo nástroj migrací, do rozboru nepatří")
    return vady


def vyrabene(z, v):
    """{soubor: příkaz} generovaných souborů: známé lockfile a snímky z konfliktů a co přidal rozbor."""
    ven = {c: "" for c in z.get("konflikty") or [] if GENEROVANE.search(c)}
    ven.update({str(x.get("soubor")): str(x.get("prikaz") or "") for x in v.get("generovane") or [] if x.get("soubor")})
    return ven


def plan(r, z):
    """Kdo je při řešení konfliktů na řadě: {krok: jeden|rozbor|vady|stret|skupiny, konfliktu, prah, rozbor, predani, vady, strety,
    skupiny, hotove, na_rade}. Rozbor platí i pod prahem, když ho někdo udělal."""
    cesta = os.path.join(r.cwd, cesta_rozboru(z))
    p = {"konfliktu": sum(1 for c in z.get("konflikty") or [] if not GENEROVANE.search(c)), "prah": PRAH_ROZBORU, "rozbor": cesta_rozboru(z),
         "predani": PREDANI.format(zkr(z["main"])), "minuly": os.path.isfile(cesta) and os.path.getmtime(cesta) < (z.get("od") or 0), "vady": [], "strety": [], "skupiny": [],
         "hotove": [], "na_rade": []}
    if p["minuly"] or not os.path.isfile(cesta):
        return dict(p, krok="rozbor" if p["konfliktu"] > PRAH_ROZBORU else "jeden")
    v = nacti(cesta)
    p["vady"] = vady_rozboru(z, v) if v else ["soubor není platný JSON objekt"]
    if p["vady"]:
        return dict(p, krok="vady")
    p["strety"] = v.get("strety") or []
    if p["strety"]:
        return dict(p, krok="stret")
    poradi = sorted(v.get("skupiny") or [], key=lambda s: (s["id"] != KONTRAKT, int(s["id"][1:]) if s["id"] != KONTRAKT else 0))
    p["skupiny"] = [{"id": s["id"], "nazev": s["nazev"], "soubory": sorted(set(s["soubory"]))} for s in poradi]
    p["skupiny"].append({"id": SPOJENI, "nazev": "generované soubory, dokumenty k posouzení, typecheck a testy", "soubory": sorted(vyrabene(z, v))})
    # Skupina, které rozbor mezitím změnil soubory, hotová není.
    p["hotove"] = [s["id"] for s in p["skupiny"] if (z.get("hotove") or {}).get(s["id"]) == s["soubory"]]
    zbyva = [s["id"] for s in p["skupiny"] if s["id"] not in p["hotove"]]
    p["na_rade"] = zbyva[:1] if zbyva[:1] in ([KONTRAKT], [SPOJENI]) else [x for x in zbyva if x != SPOJENI][:SOUBEH_SKUPIN]
    return dict(p, krok="skupiny")


def ceka_na(p):
    """Co z rozboru brání dokončení, i když konflikt nikde nestojí; jinak prázdno."""
    if p["krok"] == "skupiny":
        zbyva = [s["id"] for s in p["skupiny"] if s["id"] not in p["hotove"]]
        return f"nehotové skupiny: {', '.join(zbyva)}" if zbyva else ""
    return {"vady": "rozbor má vady", "stret": "střet s vizí čeká na rozhodnutí"}.get(p["krok"], "")


def vypis_postup(p):
    co = {"jeden": "jeden agent",
          "rozbor": f"rozbor do {p['rozbor']}" + (" (leží tam rozbor z vráceného pokusu)" if p["minuly"] else ""),
          "vady": f"rozbor {p['rozbor']} má vady ({len(p['vady'])})",
          "stret": f"střet s vizí ({len(p['strety'])}), nikdo neopravuje",
          "skupiny": f"skupiny hotové {len(p['hotove'])} z {len(p['skupiny'])}" + (f", na řadě {', '.join(p['na_rade'])}" if p["na_rade"] else "")}
    print(f"postup: konfliktů {p['konfliktu']}, práh {p['prah']} · {co[p['krok']]}")
    for x in p["vady"][:2 * MAX_VYPIS]:
        print(f"  vada: {x}")
    for s in p["strety"]:
        print(f"  střet: {', '.join(map(str, s.get('soubory') or []))} · větev: {s['zamer_vetve']} · {HLAVNI}: {s['zamer_main']} · rozhodnout: {s['otazka']}")
    for s in p["skupiny"]:
        print(f"  {s['id']} {s['nazev']} (souborů {len(s['soubory'])}{', hotová' if s['id'] in p['hotove'] else ''})")


@contextmanager
def zamek(r):
    """Souběžní agenti skupin píšou do indexu a do záznamu srovnání jeden po druhém."""
    with open(os.path.join(r.cwd, ZAMEK), "w") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        yield


def do_indexu(r, *args, vstup=None):
    """Zápis do indexu; drží-li ho zrovna jiný git (obnova indexu v git status jiného agenta), počká."""
    do = time.time() + INDEX_S
    while True:
        p = r.git(*args, vstup=vstup, ok=None)
        if p.returncode == 0:
            return
        if b"index.lock" not in p.stderr or time.time() > do:
            raise Zastaveno(f"git {args[0]} skončil {p.returncode}: {text(p.stderr).strip()[:300]}")
        time.sleep(0.2)


def rozdelane_nutne(r):
    z = slozene(r)
    if not z:
        raise Zastaveno("žádné rozdělané srovnání tu není; začni příkazem zacni")
    return z


def cmd_rozhodni(r, volby):
    cesta, zneni = volby
    z = rozdelane_nutne(r)
    if zneni not in ("vetev", HLAVNI, "strom"):
        raise Zastaveno(f"znění je vetev, {HLAVNI} nebo strom, ne „{zneni}“")
    if cesta not in (z.get("konflikty") or []):
        raise Zastaveno(f"{cesta} mezi konflikty srovnání není (cesta od kořene repa)")
    if zneni == "strom" and ma_znacku(r, cesta):
        raise Zastaveno(f"{cesta} nese značku konfliktu, ve stromě ještě vyřešený není")
    # Znění podle indexu, jak ho nechalo sloučení, ne podle cesty v commitu: strana, která soubor nepřejmenovala, ho má pod jiným jménem.
    strana = z["zneni"].get(cesta, {}).get({"vetev": "2", HLAVNI: "3"}.get(zneni))
    with zamek(r):
        if strana:
            do_indexu(r, "update-index", "-z", "--index-info", vstup=f"0 {NULA}\t{cesta}\0{' '.join(strana)}\t{cesta}\0".encode())
            do_indexu(r, "checkout-index", "-u", "-f", "-z", "--stdin", vstup=f"{cesta}\0".encode())
        else:
            if zneni != "strom" and os.path.lexists(os.path.join(r.cwd, cesta)):
                os.remove(os.path.join(r.cwd, cesta))
            do_indexu(r, "add", "-A", "--", f":(literal){cesta}")
    je = os.path.lexists(os.path.join(r.cwd, cesta))
    return konec("skupina", f"{cesta}: platí znění {zneni}" + ("" if je else ", soubor je smazaný"))


def cmd_hotovo(r, volby):
    z = rozdelane_nutne(r)
    p = plan(r, z)
    if p["krok"] != "skupiny":
        raise Zastaveno(f"skupiny určuje platný rozbor {p['rozbor']}, ten tu není; co je na řadě, řekne stav")
    s = next((x for x in p["skupiny"] if x["id"] == volby[0]), None)
    if not s:
        raise Zastaveno(f"skupina {volby[0]} v rozboru není: {', '.join(x['id'] for x in p['skupiny'])}")
    zbyva = [v for c, v in nevyresene(r, z).items() if s["id"] == SPOJENI or c in s["soubory"]]
    if zbyva:
        for x in zbyva:
            print(f"  {x}")
        return konec("konflikty", f"skupina {s['id']}: zbývá konfliktů {len(zbyva)}")
    jine = [x["id"] for x in p["skupiny"] if x["id"] not in (*p["hotove"], SPOJENI)]
    if s["id"] == SPOJENI and jine:
        raise Zastaveno(f"spojeni je poslední, nehotové skupiny: {', '.join(jine)}")
    with zamek(r):
        z = nacti(cesta_stavu(r))
        z.setdefault("hotove", {})[s["id"]] = s["soubory"]
        zapis(cesta_stavu(r), z)
    p = plan(r, z)
    return konec("skupina", f"{s['id']} hotová · hotové {len(p['hotove'])} z {len(p['skupiny'])}")


def prikazy_projektu(r):
    v = nacti(os.path.join(r.cwd, RUN_ARGS)).get("srovnani")
    return v if isinstance(v, dict) else {}


def popis_kolize(kolize):
    return "; ".join(f"{k['slozka']}: větev {', '.join(k['vetev'][:4])} × {HLAVNI} {', '.join(k['hlavni'][:4])}" for k in kolize)


def vypis_rozbor(o):
    print(f"{HLAVNI}: {zkr(o['main'])}, commitů navíc {o['commitu']}, běh {o['slug']}, společný předek {zkr(o['predek'])}")
    if o["kolize"]:
        print("kolize migrací: " + popis_kolize(o["kolize"]))
    for jmeno, klic in (("konflikty v kódu", "konflikty"), ("změněné na obou stranách", "spolecne")):
        if o[klic]:
            print(f"{jmeno} ({len(o[klic])}): " + ", ".join(o[klic][:MAX_VYPIS]) + (" …" if len(o[klic]) > MAX_VYPIS else ""))
    print("řezy, jejichž soubory změnil " + HLAVNI + ": " + (", ".join(o["rezy"]) or "žádné"))


def vypis_k_posouzeni(mista):
    if mista:
        print("k posouzení v dokumentech:")
        for x in mista[:2 * MAX_VYPIS]:
            print(f"  {x}")
        if len(mista) > 2 * MAX_VYPIS:
            print(f"  a dalších {len(mista) - 2 * MAX_VYPIS} (stav --json, pole k_posouzeni)")


def konec(stav, zbytek, pozory=()):
    for p in pozory:
        print(f"pozor: {p}")
    print(f"srovnani: {stav} · {zbytek}")
    return {"nutne": 1, "konflikty": 1, "neovereno": 1, "zastaveno": 2, "ceka": 3}.get(stav, 0)


def srovnano(r, c, pozory):
    """Závěr nad větví, která hlavní větev obsahuje."""
    z = zaznam(r)
    if z and not overene(r, z):
        return konec("neovereno", f"sloučení {zkr(z['commit'])} ještě neověřilo kolečko (args-bloku.py kolecko --srovnani)", pozory)
    return konec("nic", f"větev obsahuje {HLAVNI} {zkr(c)}", pozory)


# ---------- příkazy ----------

def cmd_stav(r, volby):
    z = slozene(r)
    if z:
        zbyva, p = list(nevyresene(r, z).values()), plan(r, z)
        ceka = ceka_na(p)
        if "--json" in volby:
            print(json.dumps({k: v for k, v in dict(z, zbyva=zbyva, postup=p).items() if k != "zneni"}, ensure_ascii=False))
        for x in zbyva:
            print(f"  {x}")
        vypis_k_posouzeni(z.get("k_posouzeni"))
        if zbyva or ceka:
            vypis_postup(p)
        return konec("konflikty" if zbyva or ceka else "pripraveno", f"rozdělané sloučení {zkr(z['main'])}, " + (
            f"zbývá konfliktů {len(zbyva)}" + (f", {ceka}" if ceka else "") if zbyva or ceka else "bez konfliktů, čeká na dokonci"))
    z = zaznam(r)
    if z and not z.get("dokonceno"):
        return konec("pripraveno", co_zbyva(r, z))
    pozory = []
    c = cil(r, pozory)
    if r.predek(c, "HEAD"):
        return srovnano(r, c, pozory)
    o = rozbor(r, c)
    if "--json" in volby:
        print(json.dumps(o, ensure_ascii=False))
    else:
        vypis_rozbor(o)
    return konec("nutne", f"{HLAVNI} {zkr(c)} · konfliktů v kódu {len(o['konflikty'])} · kolizí migrací {len(o['kolize'])}", pozory)


def over_klid(r):
    vetev = r.vetev()
    if not vetev or vetev == HLAVNI:
        raise Zastaveno(f"srovnává se větev běhu, tady je {vetev or 'odpojená hlava'}")
    try:
        with open(os.path.join(r.cwd, "docs", "handoff.md"), encoding="utf-8") as f:
            m = re.search(r"^[*_\s]*stav běhu[*_\s]*:[*_\s]*(.*)$", f.read(), re.M | re.I)
    except OSError:
        m = None
    # Vlastní stav srovnání („běží srovnání s hlavní větví“) smí tah skončit, zatímco skript běží na pozadí; jiný blok nebo agent ne.
    if m and m.group(1).lower().startswith("běží") and not re.match(r"běží (?:agent )?srovnání\b", m.group(1), re.I):
        raise Zastaveno(f"handoff říká „{m.group(1).strip()[:80]}“: srovnává se, jen když žádný blok neběží")
    ab = modul("args-bloku")
    for druh in ("stavba", "kolecko"):
        b = ab.bezici_blok(r.cwd, druh, None)
        if b:
            raise Zastaveno(f"v session běží {ab.BLOK[druh]} ({b.get('wf')}); počkej na jeho konec")


def zapsane_docs(r):
    """Soubory v docs/, které se liší od indexu nebo v něm nejsou: zapsal je někdo jiný než git a tenhle skript."""
    v_konfliktu = r.v_konfliktu("docs/")
    prepsane = {c for c, stupne in v_konfliktu.items() if {"2", "3"} <= set(stupne) and c.endswith(".md") and not ma_znacku(r, c)}
    return sorted(set(r.soubory("diff", "--name-only", "-z", "--", "docs/")) - set(v_konfliktu) | prepsane | set(nezname_docs(r)))


def nezname_docs(r):
    return r.soubory("ls-files", "-z", "--others", "--exclude-standard", "--", "docs/")


def cmd_zacni(r, volby):
    if slozene(r):
        raise Zastaveno("srovnání už je rozdělané; pokračuj dokonci, nebo ho vrať zahod")
    over_klid(r)
    minule = zaznam(r)
    if minule and not minule.get("dokonceno"):
        raise Zastaveno(f"minulé srovnání není dokončené: {co_zbyva(r, minule)}")
    pozory = []
    c = cil(r, pozory)
    if r.predek(c, "HEAD"):
        return srovnano(r, c, pozory)
    o = dict(rozbor(r, c), vetev=r.vetev(), od=time.time(), predchozi=minule if minule and not overene(r, minule) else None)
    if o["kolize"] and not prikazy_projektu(r).get("precislovani"):
        vypis_rozbor(o)
        raise Zastaveno("kolize migrací a projekt nemá příkaz srovnani.precislovani ve stálých args: " + popis_kolize(o["kolize"]))
    if o["kolize"] and r.radek("rev-parse", "-q", "--verify", f"refs/heads/{HLAVNI}") != c:
        raise Zastaveno(f"kolize migrací a místní {HLAVNI}, podle kterého nástroj projektu čísluje, je za origin/{HLAVNI}; nejdřív: {posun_hlavni(r)}")
    spina = [x for x in r.soubory("status", "--porcelain", "-z", "--untracked-files=all", "--no-renames") if x[3:] != ".claude/settings.local.json"]
    mimo = [x[3:] for x in spina if not x[3:].startswith("docs/")]
    if mimo:
        raise Zastaveno(f"pracovní strom není čistý: {', '.join(mimo[:8])}")
    if spina:
        r.git("add", "-A", "--", "docs")
        commitni(r, f"docs: stav běhu před srovnáním s {HLAVNI}")
        o["predek"] = r.radek("merge-base", "HEAD", c)
    pred = r.radek("rev-parse", "HEAD")
    d = Dokumenty(r, o["predek"], opusteny_main(r, o["predek"], c), pred, c, o["slug"])
    d.slozit()   # čte jen commity: když by se něco ztratilo, skončí dřív, než sloučení začne
    zapsane = zapsane_docs(r)
    if zapsane:
        raise Zastaveno(f"do docs/ mezitím někdo zapsal ({', '.join(zapsane[:5])}); nic se nesloučilo, spusť zacni znovu")
    # Kopie po zahod, které spadlo před resetem a strom potom vrátil někdo ručně: na místo už nepatří, jdou stranou.
    vrat_odlozene(r, {})
    # Záznam před sloučením: po pádu uprostřed z něj zahod strom vrátí.
    zapis(cesta_stavu(r), dict(o, stav="zacato", pred=pred))
    p = r.git("merge", "--no-commit", "--no-ff", "-q", c, ok=None, strop=PRIKAZ_S)
    if not r.otevrene():
        zahod_zaznam(r, o)
        raise Zastaveno(f"git merge nezačal: {text(p.stderr + p.stdout).strip()[:400]}")
    zapsane = []
    try:
        zapsane = zapsane_docs(r)
        if zapsane:
            raise Zastaveno(f"do docs/ během sloučení někdo zapsal ({', '.join(zapsane[:5])}); sloučení je vrácené, zápis zůstal, "
                            "spusť zacni znovu")
        d.do_stromu()
        odkazy = d.odkazy_v_kodu(pred, c)
        o["zneni"] = r.v_konfliktu()
        o["konflikty"] = sorted(kodove(o["zneni"], o["kolize"]))
        o["bez_znacek"] = [x for x in o["konflikty"] if not ma_znacku(r, x)]
        o["odkazy"] = {x: r.radek("hash-object", "--", x) for x in d.prepsane}
        zapis(cesta_stavu(r), dict(o, stav="rozdelano", pred=pred, k_posouzeni=d.k_posouzeni))
    except (Zastaveno, OSError):
        vrat_strom(r, dict(o, stav="zacato", pred=pred), zapsane)
        zahod_zaznam(r, o)
        raise
    vypis_rozbor(o)
    print(f"dokumenty: {len(d.do_archivu)} z běhu {o['slug']} do docs/archive/{o['slug']}/, po řádcích sloučeno {len(d.slozene)}"
          + (f" ({', '.join(d.slozene)})" if d.slozene else ""))
    if d.zprava_fu:
        print(d.zprava_fu)
    if d.smazane:
        print(f"smazané podle {HLAVNI}: {', '.join(d.smazane)}")
    for x in d.ustoupilo:
        print(f"přepsané v {HLAVNI}, platí jeho znění: {x}")
    for x in odkazy[:MAX_VYPIS]:
        print(f"odkazy: {x}")
    vypis_k_posouzeni(d.k_posouzeni)
    if o["konflikty"]:
        vypis_postup(plan(r, o))
        return konec("konflikty", f"{HLAVNI} {zkr(c)} · {', '.join(o['konflikty'][:8])}" + (" …" if len(o["konflikty"]) > 8 else ""), pozory)
    return konec("pripraveno", f"{HLAVNI} {zkr(c)} bez konfliktů v kódu; dokonči ho dokonci", pozory)


def ma_znacku(r, cesta):
    try:
        with open(os.path.join(r.cwd, cesta), "rb") as f:
            return bool(ZNACKA_KONFLIKTU.search(text(f.read())))
    except OSError:
        return False


def commitni(r, zprava):
    p = r.git("commit", "-q", "-F", "-", vstup=zprava.encode(), ok=None, strop=PRIKAZ_S)
    if p.returncode:
        konec_vystupu = "\n".join(text(p.stdout + p.stderr).strip().splitlines()[-15:])
        raise Zastaveno(f"commit „{zprava.splitlines()[0]}“ neprošel:\n{konec_vystupu}\n(oprav a spusť příkaz znovu)")


def pust_prikaz(r, prikaz, *navic, predpona=""):
    """(kód, řádek) příkazu projektu: poslední řádek stdout s předponou, jinak poslední řádek; při chybě bez takového řádku
    i konec stderr, protože nástroj tam píše důvod a na stdout nechává postup."""
    try:
        p = subprocess.run([*shlex.split(prikaz), *navic], cwd=r.cwd, capture_output=True, timeout=PRIKAZ_S)
    except (OSError, ValueError, subprocess.SubprocessError) as e:
        return 2, str(e)[:200]
    out, err = ([x.strip() for x in text(b).splitlines() if x.strip()] for b in (p.stdout, p.stderr))
    vysledek = [x for x in out if x.startswith(predpona)] if predpona else [] if p.returncode else out
    return p.returncode, " | ".join(x[:300] for x in (vysledek[-1:] or err[-1:] + out[-1:] or ["bez výstupu"]))


def cmd_dokonci(r, volby):
    z = slozene(r)
    if not z:
        z = zaznam(r)
        if z and (not z.get("dokonceno") or z["commit"] == r.radek("rev-parse", "HEAD")):
            return po_commitu(r, z)
        raise Zastaveno("žádné rozdělané srovnání tu není; začni příkazem zacni")
    zbyva, p = nevyresene(r, z), plan(r, z)
    if zbyva or ceka_na(p):
        for x in zbyva.values():
            print(f"  {x}")
        return konec("konflikty", f"zbývá {len(zbyva)}" + (f", {ceka_na(p)}" if ceka_na(p) else ""))
    if p["krok"] == "skupiny":
        z.update(rozbor=p["rozbor"], skupiny=[{"nazev": s["nazev"], "soubory": s["soubory"]} for s in p["skupiny"] if s["id"] != SPOJENI])
        zapis(cesta_stavu(r), z)
    # Vyřešené soubory do indexu dřív, než se pustí nástroj projektu: konflikt pozná podle indexu, ne podle značek.
    vyresene = kodove(r.v_konfliktu(), z.get("kolize") or [])
    if vyresene:
        r.git("add", "-A", "--", *(f":(literal){c}" for c in vyresene))
    if z.get("kolize") and not z.get("precislovano"):
        kod, radek = pust_prikaz(r, prikazy_projektu(r).get("precislovani") or "false", "--zapis", predpona="precislovani:")
        if kod or not re.match(r"precislovani: (hotovo|nic)\b", radek):
            raise Zastaveno(f"přečíslování migrací skončilo {kod}: {radek}")
        print(radek)
        z["precislovano"] = radek
        zapis(cesta_stavu(r), z)
    r.git("add", "-A", "--", ".", MIMO_ADD)
    v_konfliktu = r.v_konfliktu()
    if v_konfliktu:
        raise Zastaveno("v indexu zůstal konflikt: " + ", ".join(sorted(v_konfliktu)[:5]))
    if "--bez-commitu" in volby:
        return konec("pripraveno", "konflikty vyřešené, strom je v indexu; po zelené kontrole dokonci bez --bez-commitu")
    # Co z hlavní větve přišlo, říká předmět jejího posledního commitu s kódem; slug je běh, jehož dokumenty nese, a ten bývá starší.
    prislo = (r.radek("log", "-1", "--first-parent", "--format=%s", f"{z['predek']}..{z['main']}", "--", ".", ":(exclude)docs") or "").strip()
    casti = [f"merge: srovnání s {HLAVNI} {zkr(z['main'])}" + (f" ({prislo[:100]})" if prislo else "")]
    if z.get("konflikty"):
        casti.append("Konflikty: " + ", ".join(z["konflikty"]))
    if z.get("precislovano"):
        casti.append(z["precislovano"])
    commitni(r, "\n\n".join(casti) + "\n")
    z.update(stav="commitnuto", commit=r.radek("rev-parse", "HEAD"))
    zapis(cesta_stavu(r), z)
    return po_commitu(r, z)


def po_commitu(r, z):
    if "overit" not in z:
        z["overit"] = ma_se_overit(r, z)
        zapis(cesta_stavu(r), z)
    if z.get("kolize") and not z.get("dokonceno"):
        # Bez ohledu na výsledek přečíslování: databáze má migrace větve použité bez těch z main, i když jméno zůstalo.
        slot = drzeny_slot(r)
        prikaz = prikazy_projektu(r).get("obnova_slotu")
        if slot and not prikaz:
            raise Zastaveno(f"sloučení je commitnuté ({zkr(z['commit'])}), ale slot {slot} má migrace větve použité před migracemi z "
                            f"{HLAVNI} a projekt nemá příkaz srovnani.obnova_slotu; doplň ho do stálých args a zopakuj dokonci")
        if slot:
            kod, radek = pust_prikaz(r, prikaz, slot)
            if kod:
                raise Zastaveno(f"sloučení je commitnuté ({zkr(z['commit'])}), obnova slotu {slot} skončila {kod}: {radek}; zopakuj dokonci")
            print(f"slot {slot} obnoven: {radek}")
            # Doklad před migrací z přerušeného bloku patří ke staré databázi: blok stavby ho podle tohoto času nepřevezme.
            with open(os.path.join(r.cwd, SLOT_OBNOVEN), "w", encoding="utf-8") as f:
                f.write(f"{time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())} {slot}\n")
    if not z.get("dokonceno"):
        z["dokonceno"] = True
        zapis(cesta_stavu(r), z)
    return konec("hotovo", f"{zkr(z['commit'])} · konfliktů {len(z.get('konflikty') or [])} · společných souborů {len(z.get('spolecne') or [])}"
                 f" · řezy k ověření: {', '.join(z.get('rezy') or []) or 'žádné'}")


def vrat_strom(r, z, zachovat=()):
    """Strom před sloučením. Soubory zachovat a neznámé v docs/ zůstanou, jak jsou: sloučení je nepřineslo. Do archivu cizího
    běhu píše jen tenhle skript, ten se uklidí i po přerušeném skládání. Po dobu resetu leží soubory v kopii na disku a záznam nese
    vraci: po pádu je na místo dá další zahod, který starší kopie doplní o to, co ve stromě ještě stojí."""
    for c in {*zachovat, *(x for x in nezname_docs(r) if not x.startswith(f"docs/archive/{z['slug']}/"))}:
        if os.path.isfile(os.path.join(r.cwd, c)):
            odloz(r, c, os.path.join(VRATIT, c))
    zapis(cesta_stavu(r), dict(z, vraci=True))
    r.git("add", "-A", "--", ".", MIMO_ADD)   # reset --merge odmítne soubor, který se liší od indexu
    r.git("reset", "-q", "--merge", "HEAD")
    return vrat_odlozene(r, z)


def odloz(r, cesta, kam):
    kam = os.path.join(r.cwd, kam)
    os.makedirs(os.path.dirname(kam), exist_ok=True)
    shutil.copyfile(os.path.join(r.cwd, cesta), kam)


def stranou(r, cesta):
    """Volné místo v ODLOZENE: dřív odložený soubor téhož jména zůstane."""
    zaklad, pripona = os.path.splitext(os.path.join(ODLOZENE, os.path.basename(cesta)))
    return next(x for x in (f"{zaklad}{n}{pripona}" for n in ("", *(f"-{i}" for i in range(2, 10000))))
                if not os.path.lexists(os.path.join(r.cwd, x)))


def vrat_odlozene(r, z):
    """Odložené soubory zpátky na místo, vrátí jejich počet. Soubor, který po resetu někdo přepsal, zůstane a kopie jde do ODLOZENE;
    stejně všechno, když je ve složce mezitím jiná větev."""
    koren, vraceno = os.path.join(r.cwd, VRATIT), 0
    for slozka, _, jmena in list(os.walk(koren)):
        for kopie in (os.path.join(slozka, j) for j in sorted(jmena)):
            c = os.path.relpath(kopie, koren)
            plna = os.path.join(r.cwd, c)
            if z.get("vetev") != r.vetev() or (os.path.isfile(plna) and not shodny(r, c, z["pred"]) and not filecmp.cmp(kopie, plna, False)):
                kam = stranou(r, c)
                os.replace(kopie, os.path.join(r.cwd, kam))
                print(f"pozor: {c} se mezitím změnil, zápisky z doby srovnání jsou v {kam}")
                continue
            os.makedirs(os.path.dirname(plna), exist_ok=True)
            os.replace(kopie, plna)
            vraceno += 1
    shutil.rmtree(koren, ignore_errors=True)
    return vraceno


def zahod_zaznam(r, z):
    """Po vráceném sloučení platí zase záznam srovnání před ním, pokud ho nikdo neověřil."""
    if z.get("predchozi"):
        zapis(cesta_stavu(r), z["predchozi"])
    elif os.path.exists(cesta_stavu(r)):
        os.remove(cesta_stavu(r))


def cmd_zahod(r, volby):
    z = prerusene_vraceni(r)
    if z:
        vraceno = vrat_odlozene(r, z)
        zahod_zaznam(r, z)
        return konec("zahozeno", f"větev je zpět na {zkr(z['pred'])}, přerušené vracení je dokončené, zápisky běhu zůstaly ({vraceno})")
    z = rozdelane(r)
    if not z:
        raise Zastaveno("žádné rozdělané srovnání tu není; commitnuté sloučení tenhle příkaz nevrací")
    # Co do živých dokumentů běhu někdo zapsal v době sloučení, by reset smazal se zbytkem: odložit a vrátit. Dokud je skript neskládal,
    # je v docs/prd a docs/e2e směs od gitu, ne zápis.
    zive = ZIVE if z.get("stav") == "zacato" else [
        c for c in r.soubory("diff", "--name-only", "--no-renames", "-z", "HEAD", "--", "docs/") if je_zivy(c, trvale_soubory())]
    zapisky = [c for c in zive if os.path.isfile(os.path.join(r.cwd, c)) and not shodny(r, c)]
    dovetek = f", zápisky běhu zůstaly ({len(zapisky)})" if zapisky else ""
    if z.get("stav") == "zacato" and zapisky:
        # Dokumenty ještě neskládal skript: je v nich směs od gitu. Na místo se vrátí znění větve, směs jde stranou.
        for c in zapisky:
            odloz(r, c, stranou(r, c))
        zapisky, dovetek = [], f", dokumenty z přerušeného sloučení jsou stranou v {ODLOZENE}"
    vrat_strom(r, z, zapisky)
    zahod_zaznam(r, z)
    return konec("zahozeno", f"větev je zpět na {zkr(r.radek('rev-parse', 'HEAD'))}{dovetek}")


def shodny(r, cesta, commit="HEAD"):
    puvodni = r.git("show", f"{commit}:{cesta}", ok=None)
    with open(os.path.join(r.cwd, cesta), "rb") as f:
        return puvodni.returncode == 0 and f.read() == puvodni.stdout


def cmd_start(r, volby):
    """Větev založená z main uprostřed povýšení by si odnesla jeho sloučení, i kdyby ho nástroj projektu potom vrátil. Kód, který v main
    není (HEAD stojí na jiné větvi), se jen ohlásí: navázat na ni smí být záměr."""
    pozory = []
    vzdalena = hlavni_vetve(r)[1]
    if vzdalena and nese_kod(r, "HEAD", vzdalena) and any(nacti(os.path.join(s, RUN_ARGS)).get("slot") for s in slozky(r)):
        stahni(r, pozory, FETCH_S)
        mistni, vzdalena = hlavni_vetve(r)
        zaklad = r.radek("merge-base", "HEAD", mistni) if mistni else ""
        if zaklad and nese_kod(r, zaklad, vzdalena):
            return konec("ceka", popis_nepushnutych(r, zaklad, vzdalena, hned=True), pozory)
        if nese_kod(r, "HEAD", vzdalena):
            pozory.append(f"nová větev ponese kód, který není v {HLAVNI}, a její povýšení ho dostane na produkci: "
                          f"commity {commity_s_kodem(r, 'HEAD', vzdalena)[0]}")
    return konec("nic", "nová větev smí vzniknout", pozory)


# {příkaz: (funkce, povolené přepínače, počet povinných argumentů za <cwd>)}
PRIKAZY = {"stav": (cmd_stav, {"--json"}, 0), "zacni": (cmd_zacni, set(), 0), "rozhodni": (cmd_rozhodni, set(), 2), "hotovo": (cmd_hotovo, set(), 1),
           "dokonci": (cmd_dokonci, {"--bez-commitu"}, 0), "zahod": (cmd_zahod, set(), 0), "start": (cmd_start, set(), 0)}


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0
    if argv[0] not in PRIKAZY or len(argv) < 2 or argv[1].startswith("--"):
        return konec("zastaveno", f"použití: srovnani.py {'|'.join(PRIKAZY)} <cwd>")
    prikaz, volby, povinnych = PRIKAZY[argv[0]]
    nezname = [x for x in argv[2 + povinnych:] if x not in volby]
    if nezname or len(argv) < 2 + povinnych:
        return konec("zastaveno", f"neznámá volba {nezname[0]}" if nezname else f"{argv[0]} chce argumentů za <cwd>: {povinnych}")
    try:
        return prikaz(Repo(argv[1]), argv[2:])
    except Ceka as e:
        return konec("ceka", str(e), e.pozory)
    except (Zastaveno, OSError) as e:
        hlava, _, zbytek = str(e).partition("\n")
        if zbytek:
            print(zbytek)
        return konec("zastaveno", hlava)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
