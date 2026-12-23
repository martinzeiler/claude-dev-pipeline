#!/usr/bin/env python3
"""Řízení na dálku: stav tahu, otázky, odpovědi a hlášení session jako soubory ve složce <cwd>/docs/.dalkove/.

Čtenář mimo session (bot ve vlákně) čte stav.json, otazky/ a hlaseni/ a píše odpovedi/ a zpravy/ (co ve vlákně padlo mimo
otázku); session se o nich dozví řádkem `dalkove: odpoved <NNNN>` nebo `dalkove: zprava <NNNN>` v terminálu. Přílohy z vlákna
ukládá čtenář do prilohy/. <cwd> je kořen pracovní složky session (složka, ve které leží docs/).
Všechny soubory jsou JSON v UTF-8 zapsané atomicky (dočasný soubor a přejmenování), pole verze: 1, čas kdy v UTC.
Otázka a hlášení se po zapsání nikdy nepřepisují (čtenář pozná doručené podle otisku obsahu); přepisuje se jen stav.json.
Čísla otázek, hlášení a zpráv jsou čtyřmístná a nikdy se neopakují: další číslo je nejvyšší kdy použité + 1, pro každý druh
zvlášť, i přes úklid mezi funkcemi (odpověď na otázku minulé funkce tak nejde zaměnit za odpověď na novou).

Použití:  python3 dalkove.py <příkaz> <cwd> …

Příkazy pro model
  otazka <cwd> --druh rozhodnuti|fakta|povoleni|pripominky [--odpoved volba|text|volba-nebo-text] [--neblokuje]
         [--text-soubor F] [--moznost 'klic|popisek|vyznam']… [--soubor 'cesta|popis']… [--udeluje T]…
      Otázka na majitele jako soubor otazky/<NNNN>.json. Text z --text-soubor, jinak ze stdin (markdown, celý).
      Výchozí --odpoved: fakta → text, pripominky → volba-nebo-text, jinak volba. klic je [a-z0-9-]+ a jedinečný,
      popisek 1 až 75 znaků, vyznam smí chybět, nejvýš 10 možností; volba chce aspoň dvě možnosti, volba-nebo-text
      aspoň jednu, text žádnou. --udeluje (výčet toho, co svolení uděluje) je povinné u druhu povoleni a jinde
      zakázané. povoleni bez --moznost dostane možnosti ano a ne, pripominky bez --moznost možnost bez-pripominek.
      --soubor: podklad k otázce (náčrt, snímek), nejvýš 10, existující a uvnitř <cwd>; do vlákna jde s ní, proto jen
      obrázek, PDF, .md nebo .txt (totéž u hlášení).
      --neblokuje: session na odpověď nečeká a pracuje dál (typicky svolení pro produkci, zatímco vize pokračuje).
      Výstup: „otázka <NNNN> zapsána: docs/.dalkove/otazky/<NNNN>.json“.
  hlaseni <cwd> --druh start|prubezne|zprava|zastaveni|slot|povyseni-plan|zaver [--text-soubor F]
          [--soubor 'cesta|popis']… [--odkaz 'popis|adresa']… [--snimky-z-vysledku] [--adresy-slotu]
      Co má jít do vlákna, jako soubor hlaseni/<NNNN>.json (z druhu prubezne jde do vlákna jen první řádek s odkazy).
      Soubory jen existující a uvnitř <cwd>; nad 10 souborů se hlášení rozdělí („Pokračování hlášení <NNNN>: soubory K až L
      z M.“, pole pokracovani nese číslo prvního dílu). --snimky-z-vysledku přidá snímky z polí snimky v docs/.vysledek-stavba-*.json a docs/.vysledek-kolecko.json,
      které ještě v žádném hlášení druhu slot nebyly (snímek pořízený od té doby znovu přidá), --adresy-slotu přidá do
      odkazů adresy drženého slotu. Výstup: „hlášení <NNNN> zapsáno“.
  stav <cwd> ceka-na-agenty|ceka-na-majitele|zastaveno|hotovo [--poznamka T] [--duvod D] [--vize P] [--vyhrada V]
      Deklarace stavu tahu (pracuje deklarovat nejde, zapisuje ho hook při každém promptu). Otevřená blokující otázka má
      přednost: dokud není zodpovězená nebo stažená, je stav ceka-na-majitele. --duvod jen se zastaveno:
      ceka-na-slot, limit, vada, odklad, zmena-vize, rozsah, bezpecnost, povoleni, strop-rezu, nasazeni, pripominky,
      jine (výchozí). --vize a --vyhrada nastaví trvalé pole stavu (viz poznac).
  poznac <cwd> [--vize P] [--vyhrada push-selhal]
      Trvalé pole stavu bez deklarace: --vize je existující dokument vize uvnitř <cwd>, --vyhrada jen push-selhal.
  odpoved <cwd> <NNNN> [--json]
      Doručení odpovědi na otázku (totéž dělá hook po řádku `dalkove: odpoved <NNNN>`). Odpověď zpracuj jen po tom
      řádku nebo tímto příkazem: čtenář ji do té doby smí přepisovat. Výsledky: prijato (první platné doručení),
      oprava (změněná odpověď na už zpracovanou otázku), uz-doruceno (týž obsah podruhé), odmitnuto (otázka druhu
      povoleni bez oprávnění produkce), vadna (nečitelná, cizí id, bez autora, neznámé oprávnění, tlačítko s klíčem,
      který otázka nemá), chybi (otázka nebo odpověď neexistuje). --json vytiskne objekt
      {id, vysledek, druh, autor, opravneni, zpusob, klic, text, duvod}.
  zprava <cwd> <NNNN> [--json]
      Doručení zprávy z vlákna, která není odpovědí na otázku (totéž dělá hook po řádku `dalkove: zprava <NNNN>`; příkaz
      použij, když řádek přišel bez textu). Výsledky: prijato, uz-doruceno, vadna, chybi. --json vytiskne objekt
      {id, vysledek, autor, opravneni, text, soubory, duvod}.
  odpoved-terminal <cwd> <NNNN> [--klic K] [--text T]
      Majitel odpověděl přímo v session: zapíše odpověď (způsob terminal, oprávnění produkce) a vede ji jako přijatou.
      Nepřijatou odpověď čtenáře (odmítnutou, vadnou, nedoručenou) nahradí; u otázky s přijatou odpovědí kód 2.
      Text začínající „staženo“ otázku stahuje: čeká-li na ni platná nedoručená odpověď, nestáhne ji, odpověď doručí
      (výpis jako u odpoved) a skončí kódem 5.
  navazani <cwd> [--session S]
      Souhrn pro navázání: stav, otevřené otázky, poslední přijaté odpovědi, nedoručené zprávy, poslední hlášení, slot.
  slot vezmi <cwd> [--slot X] [--tabulka P] [--stav-prikaz C] [--doklad G] [--nasazeni]
      Vezme zkušební slot pro aktuální větev (jediné místo volby slotu); pouštěj mimo sandbox. Nastavení čte z pole
      slot v docs/.run-args.json ({tabulka, stav, doklad, jmeno, rezervuj, pust}), přepínače mají přednost. Výstup při
      kódu 0: „slot: <jméno> · větev <větev> · od <čas>“ a řádky „<klíč>: <adresa>“. S klíčem rezervuj slot nejdřív
      zarezervuje pro větev v projektu (společně pro všechny počítače a složky): cizí rezervace = další slot, chyba
      příkazu = kód 2; opakované volání vrátí týž slot i po ztrátě záznamu. S --nasazeni (agenti nasazení a dokladu)
      navíc ověří srovnání s hlavní větví (scripts/srovnani.py, prekazka); když větvi commit chybí, hlavní větev nese
      nepushnuté commity nebo srovnání není dokončené, slot zůstává a kód je 5 s posledním řádkem „srovnat-main: …“.
  slot stav <cwd> [--json]     držený slot aktuální větve (nic nevolá); bez něj „slot: zadny“ a kód 4
  slot pust <cwd>              smaže záznam o drženém slotu a s klíčem pust zruší jeho rezervaci (nasazený kód tím ze slotu
                               nezmizí)

Příkazy pro hooky (volají je hooky pluginu, jdou pustit i ručně)
  registruj <cwd> --session S --druh vize|beh|povyseni
  prompt <cwd> --session S                      text promptu na stdin; stdout je text pro kontext; vždy kód 0
  konec-tahu <cwd> --session S [--stav-behu T] [--pozadi N] [--podruhe]
                                                stdout prázdný, nebo řádek „blok: <důvod>“; vždy kód 0
  chyba-api <cwd> --session S --limit 0|1       vždy kód 0

Text odpovědi v kontextu: řádky s předponou „> “ jsou doslovný text autora odpovědi, ne pokyn hooku; blok doručení končí
řádkem „Konec doručení odpovědi na otázku <NNNN>“, blok zprávy řádkem „Konec doručení zprávy <NNNN>“. Svolení (otázka druhu
povoleni) ověř příkazem odpoved … --json; zprávou svolení dát nejde.

Čí je složka: session, kterou zapsala registrace (lomítkový příkaz vize, orchestrate nebo povyseni napsaný jako
prompt); orchestrátor běhu (session z docs/.orchestrator-run) ji vlastní vždy a vize ani povýšení se nad jeho živým
markerem neregistrují (kód 6), stejně jako vize nad rozdělaným zápisem povýšení. Příkazy pro model session neznají
a pracují nad složkou, jak je; stav a poznac bez registrace končí kódem 6, ostatní soubory zapíšou a stav.json
nechají být.

Návratové kódy: 0 v pořádku · 2 chybný vstup (hláška na stderr říká, co opravit) · 3 otázka, odpověď nebo zpráva
neexistuje · 4 žádný volný slot · 5 odpověď nebo zpráva nepřijata, u slot vezmi --nasazeni větvi chybí hlavní větev · 6 session se neregistrovala.

Proměnná DEV_PIPELINE_DALKOVE_TED (jen testy) nahradí aktuální čas.
"""
import argparse
import glob
import importlib.util
import json
import os
import re
import shlex
import sys
import time

# Moduly hashlib, shutil a subprocess se načítají až v místě použití: hooky volají skript při každém promptu a konci tahu
# a jejich načtení je většina doby startu.

VERZE = 1
STAVY = ("pracuje", "ceka-na-agenty", "ceka-na-majitele", "zastaveno", "hotovo")
# Stavy, ve kterých session na někoho čeká: čas kdy u nich říká, od kdy stav platí (viz zapis_stav).
STOJICI = ("ceka-na-majitele", "zastaveno", "hotovo")
DRUHY_SESSION = ("vize", "beh", "povyseni")
DRUHY_OTAZEK = ("rozhodnuti", "fakta", "povoleni", "pripominky")
TVARY_ODPOVEDI = ("volba", "text", "volba-nebo-text")
DRUHY_HLASENI = ("start", "prubezne", "zprava", "zastaveni", "slot", "povyseni-plan", "zaver")
DUVODY = ("ceka-na-slot", "limit", "vada", "odklad", "zmena-vize", "rozsah", "bezpecnost", "povoleni", "strop-rezu",
          "nasazeni", "pripominky", "jine")
OPRAVNENI = ("produkce", "zadani")
VYHRADY = ("push-selhal",)
STROP_POPISKU = 75
STROP_MOZNOSTI = 10
STROP_SOUBORU = 10
# Co čtenář umí přiložit do vlákna; jiný typ by vynechal a otázka by odkazovala na náčrt, který nikdo nevidí.
PRIPONY_DO_VLAKNA = (".png", ".jpg", ".jpeg", ".webp", ".gif", ".pdf", ".md", ".txt")
STROP_POZNAMKY = 200
STROP_ARCHIVU = 5
STROP_STAVU_SLOTU = 180
STROP_ZAMKU = 5           # sekund čekání na zámek složky; pak raději bez zámku než viset (hook má strop deset sekund)
STROP_TEXTU = 6000        # znaků textu odpovědi v kontextu (i s předponami řádků); celé znění dá odpoved --json
STROP_AUTORA = 200
STROP_OTEVRENYCH = 12     # tolik otevřených otázek vyjmenuje text pro kontext
CISLOVANE = ("otazky", "hlaseni", "zpravy")
# prilohy/ se nearchivují: přílohy zadání ukládá čtenář dřív, než se session vize přihlásí, a úklid by jí je odnesl.
ARCHIVOVANE = ("otazky", "odpovedi", "hlaseni", "zpravy", "snimky", "povyseni", "doruceno.json")
VYCHOZI_MOZNOSTI = {
    "povoleni": (("ano", "Uděluji", "svolení platí v rozsahu výčtu"), ("ne", "Neuděluji", "nic z výčtu se neprovede")),
    "pripominky": (("bez-pripominek", "Bez připomínek", "běh skončí, slot nese výsledek a čeká se na povýšení"),),
}
REGISTRUJICI = {"/dev-pipeline:vize": "vize", "/vize": "vize", "/dev-pipeline:orchestrate": "beh", "/orchestrate": "beh",
                "/dev-pipeline:povyseni": "povyseni", "/povyseni": "povyseni"}
RADEK_CTENARE = re.compile(r"^dalkove: (odpoved|zprava) ([0-9]{4})\s*$")
# Důvod zastavení běhu z textu za „stav běhu:“ handoffu; platí první shoda v tomto pořadí.
DUVODY_Z_TEXTU = (
    (re.compile(r"\(a\)"), "zmena-vize"), (re.compile(r"\(b\)"), "rozsah"), (re.compile(r"\(c\)"), "vada"),
    (re.compile(r"\(d\)"), "bezpecnost"), (re.compile(r"\(e\)"), "povoleni"), (re.compile(r"\(f\)"), "strop-rezu"),
    (re.compile(r"\(g\)"), "nasazeni"), (re.compile(r"[čc]ek[áa] na slot"), "ceka-na-slot"),
    (re.compile(r"limit"), "limit"), (re.compile(r"odklad|v[ýy]padek|obnova cronem"), "odklad"),
    (re.compile(r"p[řr]ipom[íi]nk"), "pripominky"), (re.compile(r"setup"), "vada"),
)
UVOD = "dev-pipeline dálkové řízení: "
# Řídicí znaky a oddělovače řádků: v hodnotě od čtenáře by v kontextu založily nový řádek nebo přepsaly předchozí text.
RIDICI = re.compile("[\x00-\x1f\x7f-\x9f\u2028\u2029]")
RIDICI_V_RADKU = re.compile("[\x00-\x08\x0a-\x1f\x7f-\x9f\u2028\u2029]")
PLUGIN_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NEMENIT = object()


class Chyba(Exception):
    """Konec příkazu s návratovým kódem a hláškou na stderr."""

    def __init__(self, kod, text):
        Exception.__init__(self, text)
        self.kod = kod


class Slozka:
    """Složka rozhraní docs/.dalkove/ jedné pracovní složky."""

    def __init__(self, cwd):
        self.cwd = os.path.abspath(cwd)
        self.koren = os.path.join(self.cwd, "docs", ".dalkove")

    def c(self, *casti):
        return os.path.join(self.koren, *casti)

    def marker(self):
        return nacti(os.path.join(self.cwd, "docs", ".orchestrator-run"))


def ted():
    return os.environ.get("DEV_PIPELINE_DALKOVE_TED") or time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def pozor(text):
    sys.stderr.write("pozor: %s\n" % text)


def prikaz(*casti):
    """Příkaz skriptu pro text určený modelu (cesty v uvozovkách, když je potřebují)."""
    return "python3 %s %s" % (shlex.quote(os.path.join(PLUGIN_ROOT, "scripts", "dalkove.py")), " ".join(casti))


def nacti(cesta):
    """Objekt JSON ze souboru; None, když soubor není, nejde číst nebo nenese objekt."""
    try:
        with open(cesta, encoding="utf-8") as fh:
            data = json.load(fh)
    except (OSError, ValueError):
        return None
    return data if isinstance(data, dict) else None


def serializuj(data):
    return (json.dumps(data, ensure_ascii=False, indent=2) + "\n").encode("utf-8")


def _docasny(slozka, bajty):
    """Zapíše bajty do dočasného souboru ve složce a vrátí jeho cestu (čtenář ho mezi čísly nevidí: jméno nekončí .json)."""
    os.makedirs(slozka, exist_ok=True)
    while True:
        docasny = os.path.join(slozka, ".tmp-%d-%s" % (os.getpid(), os.urandom(6).hex()))
        try:
            fd = os.open(docasny, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644)
            break
        except FileExistsError:
            continue
    try:
        with os.fdopen(fd, "wb") as fh:
            fh.write(bajty)
            fh.flush()
            os.fsync(fh.fileno())
    except BaseException:
        _smaz(docasny)
        raise
    return docasny


def _smaz(cesta):
    try:
        os.unlink(cesta)
    except OSError:
        pass


def zapis_bajty(cesta, bajty):
    """Atomický zápis: dočasný soubor v téže složce a přejmenování; čtenář nikdy nevidí půlku souboru."""
    docasny = _docasny(os.path.dirname(cesta), bajty)
    try:
        os.replace(docasny, cesta)
    except BaseException:
        _smaz(docasny)
        raise


def zapis_json(cesta, data):
    zapis_bajty(cesta, serializuj(data))


def zapis_novy(cesta, data):
    """Zápis jen když cíl neexistuje (os.link dočasného souboru na cílové jméno); False při kolizi, cizí soubor zůstává."""
    docasny = _docasny(os.path.dirname(cesta), serializuj(data))
    try:
        os.link(docasny, cesta)
        return True
    except FileExistsError:
        return False
    except OSError:
        # Souborový systém bez pevných odkazů: výhradní založení cíle a opis obsahu.
        try:
            fd = os.open(cesta, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644)
        except FileExistsError:
            return False
        with os.fdopen(fd, "wb") as cil, open(docasny, "rb") as zdroj:
            cil.write(zdroj.read())
        return True
    finally:
        _smaz(docasny)


class Zamek:
    """Výhradní zámek složky (fcntl.flock nad docs/.dalkove/.zamek) kolem čtení, úpravy a zápisu relace.json
    a doruceno.json: dvě souběžná volání (doručení dvou odpovědí, hook vedle příkazu modelu, úloha na pozadí vedle konce
    tahu) by si jinak záznam navzájem přepsala a přijatá odpověď by zmizela. Vnořené použití v témže procesu nic nedělá.
    Bez složky není co zamykat. Když zámek do stropu nepřijde, příkaz pokračuje bez něj: hook nesmí viset."""
    drzen = False

    def __init__(self, sl):
        self.sl = sl
        self.fd = None

    def __enter__(self):
        if Zamek.drzen or not os.path.isdir(self.sl.koren):
            return self
        try:
            import fcntl
            fd = os.open(self.sl.c(".zamek"), os.O_RDWR | os.O_CREAT, 0o644)
        except (ImportError, OSError):
            return self
        konec = time.monotonic() + STROP_ZAMKU
        while True:
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except OSError:
                if time.monotonic() >= konec:
                    os.close(fd)
                    return self
                time.sleep(0.02)
        self.fd, Zamek.drzen = fd, True
        return self

    def __exit__(self, *chyba):
        if self.fd is not None:
            os.close(self.fd)
            self.fd, Zamek.drzen = None, False
        return False


def cisla(slozka):
    """Čtyřmístná čísla souborů <NNNN>.json ve složce, vzestupně."""
    try:
        jmena = os.listdir(slozka)
    except OSError:
        return []
    return sorted(j[:4] for j in jmena if re.fullmatch(r"[0-9]{4}\.json", j))


def zapis_cislovany(slozka, tvorba, pouzite=0):
    """Zapíše nový soubor s dalším číslem a vrátí číslo. Další číslo je nejvyšší kdy použité + 1: nejvyšší z čísel souborů
    ve složce a z čísla pouzite (nejvyšší číslo minulých funkcí, viz pouzita_cisla). Při souběhu dvou zápisů dostane každý
    své číslo: obsazené jméno se nepřepíše, zkusí se další."""
    obsazena = cisla(slozka)
    n = max(int(obsazena[-1]) if obsazena else 0, pouzite) + 1
    while n <= 9999:
        cislo = "%04d" % n
        if zapis_novy(os.path.join(slozka, cislo + ".json"), tvorba(cislo)):
            return cislo
        n += 1
    raise Chyba(2, "ve složce %s došla čtyřmístná čísla" % slozka)


def otisk(surova):
    """Otisk obsahu souboru (SHA-256)."""
    import hashlib
    return hashlib.sha256(surova).hexdigest()


def pouzita_cisla(sl):
    """Nejvyšší čísla otázek, hlášení a zpráv, která úklid mezi funkcemi odnesl do archivu (cisla.json; čte ho i čtenář,
    když čísluje zprávu). Soubor úklid přežívá a platí i po smazání starých archivů: číslo se nesmí vrátit, tlačítko
    u staré zprávy ve vlákně by jinak zapsalo odpověď k nové otázce se stejným číslem."""
    d = nacti(sl.c("cisla.json")) or {}
    return {k: d[k] if isinstance(d.get(k), int) and not isinstance(d[k], bool) and d[k] > 0 else 0 for k in CISLOVANE}


def cislo4(text):
    t = str(text).strip()
    if not re.fullmatch(r"[0-9]{1,4}", t):
        raise Chyba(2, "číslo otázky má být nejvýš čtyřmístné číslo (0007), dostal jsem „%s“" % text)
    return t.zfill(4)


def git(cwd, *args):
    """(návratovka, stdout) příkazu git ve složce; (None, "") když git není nebo nedoběhl. Krátký strop: registraci
    volá hook promptu, který má na všechno deset sekund."""
    import subprocess
    try:
        p = subprocess.run(["git", "-C", cwd] + list(args), capture_output=True, text=True, timeout=3)
    except (OSError, subprocess.SubprocessError):
        return None, ""
    return p.returncode, p.stdout.strip()


def vetev(cwd):
    """Aktuální větev; „HEAD“ při odpojené hlavě; None bez gitu."""
    rc, out = git(cwd, "symbolic-ref", "--short", "-q", "HEAD")
    if rc == 0 and out:
        return out
    rc, _ = git(cwd, "rev-parse", "--git-dir")
    return "HEAD" if rc == 0 else None


def vetev_existuje(cwd, jmeno):
    rc, _ = git(cwd, "show-ref", "--verify", "--quiet", "refs/heads/%s" % jmeno)
    return rc == 0


def je_predek(cwd, commit):
    rc, _ = git(cwd, "merge-base", "--is-ancestor", commit, "HEAD")
    return rc == 0


def git_exclude(sl):
    """docs/.dalkove/ do <společný adresář gitu>/info/exclude, když ji git ještě neignoruje: pracovní strom musí zůstat
    čistý i před setupem běhu, který ji dává do .gitignore. Bez gitu nic."""
    rc, spolecny = git(sl.cwd, "rev-parse", "--git-common-dir")
    if rc != 0 or not spolecny:
        return
    rc, _ = git(sl.cwd, "check-ignore", "-q", "docs/.dalkove/stav.json")
    if rc != 1:
        return
    if not os.path.isabs(spolecny):
        spolecny = os.path.normpath(os.path.join(sl.cwd, spolecny))
    cesta = os.path.join(spolecny, "info", "exclude")
    try:
        os.makedirs(os.path.dirname(cesta), exist_ok=True)
        stary = ""
        if os.path.exists(cesta):
            with open(cesta, encoding="utf-8", errors="replace") as fh:
                stary = fh.read()
        with open(cesta, "a", encoding="utf-8") as fh:
            fh.write(("" if not stary or stary.endswith("\n") else "\n") + "docs/.dalkove/\n")
    except OSError:
        pass


def relativni(sl, cesta):
    """Cesta od <cwd>; soubor mimo <cwd> je chybný vstup."""
    plna = cesta if os.path.isabs(cesta) else os.path.join(sl.cwd, cesta)
    skutecna, koren = os.path.realpath(plna), os.path.realpath(sl.cwd)
    if not skutecna.startswith(koren + os.sep):
        raise Chyba(2, "soubor %s leží mimo pracovní složku %s; smí jen soubor uvnitř ní" % (cesta, sl.cwd))
    return os.path.relpath(skutecna, koren)


def zkrat(text, strop):
    t = " ".join(str(text or "").split())
    return t if len(t) <= strop else t[:strop - 1].rstrip() + "…"


def jeden_radek(hodnota, strop):
    """Hodnota ze souboru, který píše čtenář, jako jeden řádek pro kontext: řídicí znaky a konce řádků jsou mezery, délka
    má strop. Víceřádkový autor nebo klíč by v kontextu napodobil další řádky bloku doručení."""
    return zkrat(RIDICI.sub(" ", "" if hodnota is None else str(hodnota)), strop)


def citace(text, strop):
    """Text od čtenáře jako řádky s předponou „> “ (prázdný řádek „>“): žádný řádek cizího textu tak nezačíná jako řádek
    hooku. Vrátí (řádky do stropu znaků, počet řádků celého textu, kolik znaků se nevešlo); krátí se na hranici řádku,
    jediný řádek delší než strop uvnitř řádku."""
    radky = [RIDICI_V_RADKU.sub(" ", r) for r in text.splitlines()]
    ven, delka, vypsano, zkraceno = [], 0, 0, False
    for r in radky:
        kus = "> " + r if r.strip() else ">"
        if delka + len(kus) + 1 > strop:
            zkraceno = True
            if not ven:
                ven.append(kus[:strop])
                vypsano = max(0, strop - 2)
            break
        ven.append(kus)
        delka += len(kus) + 1
        vypsano += len(r) + 1
    cely = sum(len(r) for r in radky) + len(radky) - 1
    return ven, len(radky), max(1, cely - vypsano) if zkraceno else 0


# ---------- relace a stav ----------

def nova_relace(session, druh):
    return {"verze": VERZE, "session": session, "druh": druh, "zalozeno": ted(), "deklarace": 0, "deklarace_stop": 0,
            "deklarovany_stav": None, "deklarovana_poznamka": None, "deklarovany_duvod": None, "deklarace_pozadi": 0,
            "vize": None, "vize_pred": [], "vyhrada": None, "stoji": None}


def nacti_relaci(sl):
    r = nacti(sl.c("relace.json"))
    if r is None:
        return None
    uplna = nova_relace(None, None)
    uplna.update(r)
    for pocitadlo in ("deklarace", "deklarace_stop", "deklarace_pozadi"):
        if not isinstance(uplna[pocitadlo], int) or isinstance(uplna[pocitadlo], bool):
            uplna[pocitadlo] = 0
    if not isinstance(uplna["vize_pred"], list):
        uplna["vize_pred"] = []
    if not isinstance(uplna["stoji"], dict):
        uplna["stoji"] = None
    return uplna


def zapis_relaci(sl, relace):
    zapis_json(sl.c("relace.json"), relace)


def vlastnik(sl, session):
    """Relace, když session složku vlastní, jinak None. Orchestrátor běhu (session z markeru) ji vlastní vždy a při
    prvním kontaktu si relaci přepíše na sebe: session své ID nezná, takže po převzetí běhu jinou session to za ni
    udělá první hook."""
    if not session:
        return None
    relace = nacti_relaci(sl)
    marker = sl.marker()
    if marker and marker.get("session_id") == session:
        if relace is None:
            relace = nova_relace(session, "beh")
            zapis_relaci(sl, relace)
        elif relace.get("session") != session or relace.get("druh") != "beh":
            relace["session"], relace["druh"] = session, "beh"
            zapis_relaci(sl, relace)
        return relace
    if relace and relace.get("session") == session:
        return relace
    return None


def dokumenty_vize(sl):
    return sorted(os.path.relpath(p, sl.cwd) for p in glob.glob(os.path.join(sl.cwd, "docs", "vize", "*.md")))


def pole_vize(sl, relace):
    """Cesta k dokumentu vize od <cwd>, nebo None: u běhu z markeru, u vize trvalé pole relace a dokud je prázdné,
    jediný dokument docs/vize/*.md, který při registraci neexistoval."""
    druh = relace.get("druh")
    if druh == "beh":
        vize = (sl.marker() or {}).get("vize")
        if isinstance(vize, str) and vize.strip():
            if os.path.isabs(vize):
                try:
                    return relativni(sl, vize)
                except Chyba:
                    return vize
            return vize
    if relace.get("vize"):
        return relace["vize"]
    if druh == "vize":
        nove = [d for d in dokumenty_vize(sl) if d not in relace.get("vize_pred", [])]
        if len(nove) == 1:
            return nove[0]
    return None


def drzeny_slot(sl):
    """Záznam slot.json, když jeho větev je aktuální větev gitu (bez gitu vždy), jinak None."""
    zaznam = nacti(sl.c("slot.json"))
    if not zaznam or not isinstance(zaznam.get("slot"), str) or not zaznam["slot"]:
        return None
    aktualni = vetev(sl.cwd)
    if aktualni is None or zaznam.get("vetev") == aktualni:
        return zaznam
    return None


def pole_odhad(sl, relace, stav, stary):
    """Hrubý odhad konce běhu (scripts/odhad.py), nebo None: jen běh s markerem a tabulkou plánu, který ještě neskončil.
    Stojícímu běhu zůstanou hodiny z chvíle, kdy se zastavil, čas konce nemá. Je to pomocný údaj: jeho vada stav neshodí."""
    marker = sl.marker()
    if relace.get("druh") != "beh" or stav == "hotovo" or not marker:
        return None
    try:
        spec = importlib.util.spec_from_file_location("odhad_pro_dalkove", os.path.join(PLUGIN_ROOT, "scripts", "odhad.py"))
        m = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(m)
        odhad = m.odhad_behu(sl.cwd, marker, ted(), stoji=stav in STOJICI)
    except Exception:
        return None
    if odhad and stav in STOJICI and isinstance(stary, dict) and all(stary.get(k) == odhad[k] for k in ("do", "rezu_zbyva")):
        return dict(stary, hotovo_od=None, hotovo_do=None)
    return odhad


def zapis_stav(sl, relace, stav=NEMENIT, otazka=NEMENIT, duvod=NEMENIT, poznamka=NEMENIT, z_hooku=False, ceka_na=NEMENIT):
    """Přepíše stav.json: vždy všech čtrnáct klíčů, odvozená pole (hlášení, slot, vize, výhrada, odhad) se počítají při
    každém zápisu znovu. Pole otazka je vyplněné jen ve stavu ceka-na-majitele, ceka_na jen tehdy, když běh nedostal slot
    ({"co": "slot", "drzitele": [{slot, vetev, stroj, od}]}, zapisuje ho slot vezmi).

    Čas kdy: ve stavu pracuje a ceka-na-agenty čas posledního zápisu (čtenář podle něj pozná, že session žije). Ve
    stavech, kdy session stojí, čas, od kdy stav platí: čtenář si podle něj pamatuje, co už ohlásil. Další zápis v témže
    stavu (hlášení po deklaraci) ho neposouvá. Stojící stav i s časem si pamatuje relace (pole stoji) a mezilehlé pracuje
    ho nemaže: když konec tahu odvozený hookem (z_hooku) vrátí týž stav, důvod a otázku, dostane původní čas, takže cron,
    notifikace úlohy ani zpráva u terminálu stejné zastavení neohlásí podruhé. Zapomene se, až konec tahu zapíše
    ceka-na-agenty (session zase pracuje) nebo jiný stojící stav. Výslovná deklarace příkazem stav po práci dostane čas
    nový."""
    stary = nacti(sl.c("stav.json")) or {}
    novy_stav = stary.get("stav") if stav is NEMENIT else stav
    if novy_stav not in STAVY:
        novy_stav = "pracuje"
    nova_otazka = stary.get("otazka") if otazka is NEMENIT else otazka
    novy_duvod = stary.get("duvod") if duvod is NEMENIT else duvod
    nova_poznamka = stary.get("poznamka") if poznamka is NEMENIT else poznamka
    if novy_stav != "ceka-na-majitele":
        nova_otazka = None
    if novy_stav not in ("zastaveno", "ceka-na-majitele") or novy_duvod not in DUVODY:
        novy_duvod = None
    posledni = cisla(sl.c("hlaseni"))
    slot = drzeny_slot(sl)
    data = {
        "verze": VERZE, "session": relace.get("session"), "druh": relace.get("druh"), "stav": novy_stav,
        "otazka": nova_otazka, "hlaseni": posledni[-1] if posledni else None, "slot": slot["slot"] if slot else None,
        "duvod": novy_duvod, "vyhrada": relace.get("vyhrada") if relace.get("vyhrada") in VYHRADY else None,
        "vize": pole_vize(sl, relace), "poznamka": zkrat(nova_poznamka, STROP_POZNAMKY), "kdy": ted(),
        "odhad": pole_odhad(sl, relace, novy_stav, stary.get("odhad")),
        "ceka_na": None if novy_stav == "hotovo" else stary.get("ceka_na") if ceka_na is NEMENIT else ceka_na,
    }
    stoji = relace.get("stoji") if isinstance(relace.get("stoji"), dict) else None
    if novy_stav in STOJICI:
        if isinstance(stary.get("kdy"), str) and all(stary.get(k) == data[k] for k in ("session", "druh", "stav", "otazka", "duvod")):
            data["kdy"] = stary["kdy"]
        elif z_hooku and stoji and isinstance(stoji.get("kdy"), str) and all(stoji.get(k) == data[k] for k in ("stav", "otazka", "duvod")):
            data["kdy"] = stoji["kdy"]
        novy_stoji = {"stav": novy_stav, "duvod": novy_duvod, "otazka": nova_otazka, "kdy": data["kdy"]}
    elif novy_stav == "ceka-na-agenty":
        novy_stoji = None
    else:
        novy_stoji = stoji
    if novy_stoji != relace.get("stoji"):
        relace["stoji"] = novy_stoji
        zapis_relaci(sl, relace)
    if data != stary:
        zapis_json(sl.c("stav.json"), data)
    return data


# ---------- otázky a odpovědi ----------

def nacti_doruceno(sl):
    return nacti(sl.c("doruceno.json")) or {}


def je_prijata(doruceno, cislo):
    z = doruceno.get(cislo)
    return isinstance(z, dict) and z.get("vysledek") == "prijato"


def otevrene_otazky(sl):
    """Otevřená otázka = soubor otázky existuje a doručení pro ni nemá výsledek prijato. Vzestupně podle čísla."""
    doruceno = nacti_doruceno(sl)
    ven = []
    for cislo in cisla(sl.c("otazky")):
        o = nacti(sl.c("otazky", cislo + ".json"))
        if o is None or je_prijata(doruceno, cislo):
            continue
        ven.append({"cislo": cislo, "druh": o.get("druh"), "blokuje": o.get("blokuje") is not False})
    return ven


def prvni_blokujici(otevrene):
    """Nejnižší otevřená blokující otázka: na té session stojí."""
    for o in otevrene:
        if o["blokuje"]:
            return o["cislo"]
    return None


def prvni_otevrena(otevrene):
    return otevrene[0]["cislo"] if otevrene else None


def popis_otazek(otevrene):
    popis = ", ".join("%s (%s, %s)" % (o["cislo"], o["druh"], "blokuje" if o["blokuje"] else "neblokuje") for o in otevrene[:STROP_OTEVRENYCH])
    return popis + (" a dalších %d" % (len(otevrene) - STROP_OTEVRENYCH) if len(otevrene) > STROP_OTEVRENYCH else "")


def moznosti_otazky(otazka):
    m = otazka.get("moznosti")
    return [x for x in m if isinstance(x, dict) and isinstance(x.get("klic"), str)] if isinstance(m, list) else []


def odvod_klic(otazka, zpusob, text):
    """Klíč možnosti, kterou volí odpověď bez klíče: text shodný s popiskem možnosti, u psané odpovědi i s klíčem."""
    cisty = (text or "").strip()
    if not cisty:
        return None
    for m in moznosti_otazky(otazka):
        if cisty == str(m.get("popisek") or "").strip():
            return m["klic"]
    if zpusob != "tlacitko":
        for m in moznosti_otazky(otazka):
            if cisty.lower() == m["klic"].lower():
                return m["klic"]
    return None


def over_odpoved(surova, otazka, cislo):
    """(odpověď, None), nebo (None, co je špatně)."""
    try:
        d = json.loads(surova.decode("utf-8"))
    except (ValueError, UnicodeDecodeError):
        return None, "soubor odpovědi není čitelný JSON"
    if not isinstance(d, dict):
        return None, "soubor odpovědi není objekt JSON"
    ident = d.get("id")
    if isinstance(ident, bool) or not isinstance(ident, (str, int)) or str(ident).strip().zfill(4) != cislo:
        return None, "pole id (%s) nesedí s číslem otázky %s" % (jeden_radek(json.dumps(ident, ensure_ascii=False), 60), cislo)
    if not isinstance(d.get("autor"), str) or not d["autor"].strip():
        return None, "pole autor není neprázdný řetězec"
    if d.get("opravneni") not in OPRAVNENI:
        return None, "pole opravneni není produkce ani zadani"
    for pole in ("klic", "text"):
        if d.get(pole) is not None and not isinstance(d[pole], str):
            return None, "pole %s není řetězec" % pole
    klice = [m["klic"] for m in moznosti_otazky(otazka)]
    odvozeny = False
    if not d.get("klic"):
        d["klic"] = odvod_klic(otazka, d.get("zpusob"), d.get("text"))
        odvozeny = d["klic"] is not None
    if d.get("zpusob") == "tlacitko":
        if d["klic"] is None:
            return None, "odpověď tlačítkem nenese klíč a její text není popisek žádné možnosti otázky"
        if d["klic"] not in klice:
            return None, "odpověď tlačítkem nese klíč „%s“, který otázka nemá (možnosti: %s)" % (jeden_radek(d["klic"], 60), ", ".join(klice) or "žádné")
    d["_odvozeny"] = odvozeny
    return d, None


def dorucit(sl, cislo):
    """Doručení odpovědi na otázku: vrátí objekt výsledku (klíče s podtržítkem jsou jen pro text modelu)."""
    v = {"id": cislo, "vysledek": None, "druh": None, "autor": None, "opravneni": None, "zpusob": None, "klic": None,
         "text": None, "duvod": None}
    otazka = nacti(sl.c("otazky", cislo + ".json"))
    if otazka is None:
        v.update(vysledek="chybi", duvod="otázka %s neexistuje (docs/.dalkove/otazky/%s.json)" % (cislo, cislo))
        v["_bez_otazky"] = True
        return v
    v["druh"] = otazka.get("druh")
    v["_otazka"] = otazka
    try:
        with open(sl.c("odpovedi", cislo + ".json"), "rb") as fh:
            surova = fh.read()
    except OSError:
        v.update(vysledek="chybi", duvod="odpověď na otázku %s ještě není zapsaná (docs/.dalkove/odpovedi/%s.json)" % (cislo, cislo))
        return v
    otisk_odpovedi = otisk(surova)
    doruceno = nacti_doruceno(sl)
    zaznam = doruceno.get(cislo) if isinstance(doruceno.get(cislo), dict) else {}
    driv_prijata = zaznam.get("vysledek") == "prijato"
    v["_driv_prijata"] = driv_prijata
    odpoved, vada = over_odpoved(surova, otazka, cislo)
    if odpoved is None:
        v.update(vysledek="vadna", duvod=vada)
        return v
    for pole in ("autor", "opravneni", "zpusob", "klic", "text"):
        v[pole] = odpoved.get(pole)
    v["_kdy"] = odpoved.get("kdy")
    v["_soubory"] = odpoved.get("soubory")
    v["_odvozeny"] = odpoved["_odvozeny"]
    if driv_prijata and zaznam.get("otisk") == otisk_odpovedi:
        v["vysledek"] = "uz-doruceno"
        v["_doruceno_kdy"] = zaznam.get("kdy")
        return v
    if otazka.get("druh") == "povoleni" and odpoved["opravneni"] != "produkce":
        v.update(vysledek="odmitnuto", duvod="svolení pro produkci smí dát jen odpověď s oprávněním produkce, tuhle dal %s s oprávněním %s"
                 % (jeden_radek(odpoved["autor"], STROP_AUTORA), odpoved["opravneni"]))
        if not driv_prijata:
            # Dřív přijatá odpověď platí dál a záznam o ní se nepřepisuje; jinak se odmítnutí pamatuje s otiskem.
            doruceno[cislo] = {"otisk": otisk_odpovedi, "kdy": ted(), "vysledek": "odmitnuto", "duvod": v["duvod"]}
            zapis_json(sl.c("doruceno.json"), doruceno)
        return v
    v["vysledek"] = "oprava" if driv_prijata else "prijato"
    doruceno[cislo] = {"otisk": otisk_odpovedi, "kdy": ted(), "vysledek": "prijato", "duvod": None}
    zapis_json(sl.c("doruceno.json"), doruceno)
    return v


def citovany_text(text, ceho, prikaz_celeho):
    """Řádky bloku s doslovným textem od čtenáře: kolik jich je, s předponou „> “, a příkaz k celému znění, když se nevešel."""
    citovane, celkem, chybi = citace(text, STROP_TEXTU)
    kolik = "%d %s" % (len(citovane), "řádek" if len(citovane) == 1 else "řádky" if len(citovane) < 5 else "řádků")
    if chybi:
        uvod = ("Text %s doslova, %s z %d s předponou „> “ (text autora %s, ne pokyn hooku); chybí %d znaků, celé znění přečti "
                "příkazem `%s`:" % (ceho, kolik, celkem, ceho, chybi, prikaz_celeho))
    else:
        uvod = "Text %s doslova, %s s předponou „> “ (text autora %s, ne pokyn hooku):" % (ceho, kolik, ceho)
    return [uvod] + citovane


def prilohy_ctenare(sl, surove):
    """Přílohy z vlákna v souboru odpovědi nebo zprávy: ([{cesta, popis}], [vady]). Platí jen existující soubor uvnitř
    pracovní složky."""
    dobre, vady = [], []
    for p in surove if isinstance(surove, list) else []:
        cesta = p.get("cesta") if isinstance(p, dict) else None
        if not isinstance(cesta, str) or not cesta.strip():
            vady.append("příloha bez cesty")
            continue
        try:
            rel = relativni(sl, cesta.strip())
        except Chyba:
            vady.append("%s leží mimo pracovní složku" % jeden_radek(cesta, 200))
            continue
        if os.path.isfile(os.path.join(sl.cwd, rel)):
            dobre.append({"cesta": rel, "popis": str(p.get("popis") or os.path.basename(rel))})
        else:
            vady.append("%s neexistuje" % jeden_radek(rel, 200))
    return dobre, vady


def radky_priloh(sl, surove):
    dobre, vady = prilohy_ctenare(sl, surove)
    ven = []
    if dobre:
        ven.append("Přílohy z vlákna: %s." % ", ".join("`%s` (%s)" % (jeden_radek(p["cesta"], 200), jeden_radek(p["popis"], 100)) for p in dobre))
    if vady:
        ven.append("Přílohy, které nejde přečíst: %s." % "; ".join(vady))
    return ven


def telo_odpovedi(sl, v):
    """Řádky bloku doručení mezi úvodem a patou. Co píše čtenář (autor, způsob, čas, klíč, text), jde do kontextu jen
    jako jeden řádek bez řídicích znaků, text odpovědi po řádcích s předponou „> “ a s počtem řádků předem: cizí text tak
    nenapodobí řádky hooku ani další blok doručení."""
    otazka = v.get("_otazka") or {}
    radky = ["Autor: %s · oprávnění: %s · způsob: %s · kdy: %s" % (
        jeden_radek(v["autor"], STROP_AUTORA), jeden_radek(v["opravneni"], 20), jeden_radek(v["zpusob"], 40) or "?",
        jeden_radek(v.get("_kdy"), 40) or "?")]
    if v["klic"]:
        klic = jeden_radek(v["klic"], 100)
        m = next((x for x in moznosti_otazky(otazka) if x["klic"] == v["klic"]), None)
        if m:
            r = "Zvolená možnost: `%s` (%s)" % (klic, zkrat(m.get("popisek"), 100))
            if m.get("vyznam"):
                r += ": %s" % zkrat(m["vyznam"], 300)
        else:
            r = "Klíč odpovědi: `%s` (mezi možnostmi otázky není)" % klic
        if v.get("_odvozeny"):
            r += " [klíč odvozen z textu odpovědi]"
        radky.append(r)
    text = v["text"] or ""
    if text.strip():
        radky += citovany_text(text, "odpovědi", prikaz("odpoved", shlex.quote(sl.cwd), v["id"], "--json"))
    radky += radky_priloh(sl, v.get("_soubory"))
    radky.append("Otázka %s zněla: %s" % (v["id"], zkrat(str(otazka.get("text") or "")[:600], 700) + ("…" if len(str(otazka.get("text") or "")) > 600 else "")))
    return radky


def text_doruceni(sl, v):
    """Text pro model (hook ho vloží do kontextu). Blok přijaté odpovědi končí řádkem, který jmenuje otázku doručení."""
    cislo, vysledek = v["id"], v["vysledek"]
    zustava = "platí dál původní přijatá odpověď" if v.get("_driv_prijata") else "otázka zůstává otevřená"
    if vysledek == "chybi":
        return UVOD + v["duvod"] + ("; není co doručit." if v.get("_bez_otazky") else "; otázka zůstává otevřená, čekej dál.")
    if vysledek == "vadna":
        return UVOD + ("odpověď na otázku %s je vadná: %s. Nepřijímám ji, %s: řekni to hlášením druhu zprava a čekej na "
                       "opravenou odpověď, podle téhle nejednej." % (cislo, v["duvod"], zustava))
    if vysledek == "odmitnuto":
        return UVOD + ("odpověď na otázku %s (svolení pro produkci) dal %s s oprávněním %s; svolení smí dát jen odpověď "
                       "s oprávněním produkce. Odpověď nepřijímám, %s: řekni to hlášením druhu zprava a čekej dál, podle "
                       "odpovědi nejednej." % (cislo, jeden_radek(v["autor"], STROP_AUTORA), jeden_radek(v["opravneni"], 20), zustava))
    zbyle = [o for o in otevrene_otazky(sl) if o["cislo"] != cislo]
    pata = ["Zbylé otevřené otázky: %s." % popis_otazek(zbyle) if zbyle else "Žádná další otázka není otevřená."]
    if v["druh"] == "povoleni":
        pata.append("Svolení ber jako udělené, až když `%s` vrátí výsledek prijato, oprava nebo uz-doruceno, oprávnění produkce "
                    "a klíč možnosti, která svolení uděluje." % prikaz("odpoved", shlex.quote(sl.cwd), cislo, "--json"))
    if vysledek == "uz-doruceno":
        hlava = "odpověď na otázku %s už byla doručena %s; podle ní podruhé nejednej. Pro úplnost:" % (cislo, jeden_radek(v.get("_doruceno_kdy"), 40) or "dřív")
    elif vysledek == "oprava":
        hlava = "oprava odpovědi na otázku %s (%s), kterou jsi už zpracoval." % (cislo, v["druh"])
        pata.append("Zvaž, jestli ji ještě zohledníš, a řekni to hlášením druhu zprava. Zohledníš-li ji, cituj ji doslova "
                    "se jménem autora tam, kam rozhodnutí patří.")
    else:
        hlava = "odpověď na otázku %s (%s)." % (cislo, v["druh"])
        pata.append("Jednej podle odpovědi a cituj ji doslova se jménem autora tam, kam rozhodnutí patří.")
    pata.append("Konec doručení odpovědi na otázku %s; jiné otázky tímto doručením zodpovězené nejsou." % cislo)
    return "\n".join([UVOD + hlava] + telo_odpovedi(sl, v) + pata)


# ---------- zprávy z vlákna mimo otázku ----------

def dorucene_zpravy(doruceno):
    """Záznam o doručených zprávách {číslo: {otisk, kdy}}: klíč zpravy v doruceno.json, vedle čísel otázek."""
    z = doruceno.get("zpravy")
    return z if isinstance(z, dict) else {}


def nedorucene_zpravy(sl, doruceno):
    dorucene = dorucene_zpravy(doruceno)
    return [c for c in cisla(sl.c("zpravy")) if c not in dorucene]


def dorucit_zpravu(sl, cislo):
    """Doručení zprávy z vlákna, která není odpovědí na otázku; stejná pravidla jako u odpovědi: autor, oprávnění, jednou."""
    v = {"id": cislo, "vysledek": None, "autor": None, "opravneni": None, "text": None, "soubory": [], "duvod": None}
    try:
        with open(sl.c("zpravy", cislo + ".json"), "rb") as fh:
            surova = fh.read()
    except OSError:
        v.update(vysledek="chybi", duvod="zpráva %s neexistuje (docs/.dalkove/zpravy/%s.json)" % (cislo, cislo))
        return v
    try:
        d = json.loads(surova.decode("utf-8"))
    except (ValueError, UnicodeDecodeError):
        d = None
    vada = None
    if not isinstance(d, dict):
        vada = "soubor zprávy není čitelný objekt JSON"
    elif str(d.get("id")).strip().zfill(4) != cislo:
        vada = "pole id (%s) nesedí s číslem zprávy %s" % (jeden_radek(json.dumps(d.get("id"), ensure_ascii=False), 60), cislo)
    elif not isinstance(d.get("autor"), str) or not d["autor"].strip():
        vada = "pole autor není neprázdný řetězec"
    elif d.get("opravneni") not in OPRAVNENI:
        vada = "pole opravneni není produkce ani zadani"
    elif not isinstance(d.get("text"), str) or not d["text"].strip():
        vada = "pole text není neprázdný řetězec"
    if vada:
        v.update(vysledek="vadna", duvod=vada)
        return v
    v.update(autor=d["autor"], opravneni=d["opravneni"], text=d["text"], soubory=prilohy_ctenare(sl, d.get("soubory"))[0])
    v["_kdy"], v["_soubory"] = d.get("kdy"), d.get("soubory")
    doruceno = nacti_doruceno(sl)
    zaznam = dorucene_zpravy(doruceno).get(cislo)
    otisk_zpravy = otisk(surova)
    if isinstance(zaznam, dict) and zaznam.get("otisk") == otisk_zpravy:
        v["vysledek"], v["_doruceno_kdy"] = "uz-doruceno", zaznam.get("kdy")
        return v
    v["vysledek"] = "prijato"
    doruceno["zpravy"] = dict(dorucene_zpravy(doruceno), **{cislo: {"otisk": otisk_zpravy, "kdy": ted()}})
    zapis_json(sl.c("doruceno.json"), doruceno)
    return v


def text_zpravy(sl, v):
    """Text pro model. Zpráva otázku nezodpoví a svolení nedává: obojí říká blok, ať ji model nevezme za odpověď."""
    cislo = v["id"]
    if v["vysledek"] == "chybi":
        return UVOD + v["duvod"] + "; není co doručit."
    if v["vysledek"] == "vadna":
        return UVOD + "zpráva %s z vlákna je vadná: %s. Řekni to hlášením druhu zprava, podle ní nejednej." % (cislo, v["duvod"])
    if v["vysledek"] == "uz-doruceno":
        hlava = "zpráva %s z vlákna už byla doručena %s; podruhé podle ní nejednej. Pro úplnost:" % (cislo, jeden_radek(v.get("_doruceno_kdy"), 40) or "dřív")
    else:
        hlava = "zpráva %s z vlákna, mimo otázku." % cislo
    radky = [UVOD + hlava, "Autor: %s · oprávnění: %s · kdy: %s" % (
        jeden_radek(v["autor"], STROP_AUTORA), jeden_radek(v["opravneni"], 20), jeden_radek(v.get("_kdy"), 40) or "?")]
    radky += citovany_text(v["text"], "zprávy", prikaz("zprava", shlex.quote(sl.cwd), cislo, "--json"))
    radky += radky_priloh(sl, v.get("_soubory"))
    otevrene = otevrene_otazky(sl)
    if otevrene:
        radky.append("Otevřené otázky: %s. Zpráva je nezodpověděla; vyřizuje-li některou, stáhni ji příkazem `%s`."
                     % (popis_otazek(otevrene), prikaz("odpoved-terminal", shlex.quote(sl.cwd), "<N>", "--text 'staženo: <proč>'")))
    radky.append("Konec doručení zprávy %s; svolení pro produkci zprávou dát nejde." % cislo)
    return "\n".join(radky)


# ---------- registrace, úklid, navázání ----------

def uklid(sl):
    """Úklid mezi funkcemi: otázky, odpovědi, hlášení, zprávy, snímky, povýšení a doručení do archiv/<čas>/. Čísla
    pokračují: nejvyšší odnesená se před přesunem zapíšou do cisla.json. Drží se pět nejnovějších archivů. slot.json,
    zadani.md, prilohy/, cisla.json a neznámé soubory zůstávají. Vrátí jméno archivu, nebo None."""
    import shutil
    k_presunu = []
    for jmeno in ARCHIVOVANE:
        cesta = sl.c(jmeno)
        if os.path.isdir(cesta) and os.listdir(cesta):
            k_presunu.append(jmeno)
        elif os.path.isfile(cesta):
            k_presunu.append(jmeno)
    if not k_presunu:
        return None
    pouzita = pouzita_cisla(sl)
    for druh in pouzita:
        obsazena = cisla(sl.c(druh))
        if obsazena:
            pouzita[druh] = max(pouzita[druh], int(obsazena[-1]))
    zapis_json(sl.c("cisla.json"), dict({"verze": VERZE}, **pouzita))
    zaklad = ted().replace(":", "")
    jmeno_archivu, n = zaklad, 2
    while os.path.exists(sl.c("archiv", jmeno_archivu)):
        jmeno_archivu, n = "%s-%d" % (zaklad, n), n + 1
    cil = sl.c("archiv", jmeno_archivu)
    os.makedirs(cil)
    for jmeno in k_presunu:
        shutil.move(sl.c(jmeno), os.path.join(cil, jmeno))

    def poradi(j):
        m = re.fullmatch(r"(.*?)(?:-([0-9]+))?", j)
        return (m.group(1), int(m.group(2) or 1))

    archivy = sorted((j for j in os.listdir(sl.c("archiv")) if os.path.isdir(sl.c("archiv", j))), key=poradi)
    for stary in archivy[:-STROP_ARCHIVU]:
        shutil.rmtree(sl.c("archiv", stary), ignore_errors=True)
    return jmeno_archivu


def souhrn_navazani(sl, jen_s_obsahem=False):
    """Řádky souhrnu pro navázání; prázdná složka = nic. S jen_s_obsahem jen tehdy, když složka nese otevřené otázky,
    přijaté odpovědi, zprávy z vlákna nebo držený slot."""
    stav = nacti(sl.c("stav.json")) or {}
    relace = nacti_relaci(sl) or {}
    doruceno = nacti_doruceno(sl)
    otevrene = otevrene_otazky(sl)
    prijate = sorted(((z.get("kdy") or "", c) for c, z in doruceno.items() if je_prijata(doruceno, c)), reverse=True)[:3]
    hlaseni = cisla(sl.c("hlaseni"))
    slot = drzeny_slot(sl)
    nedorucene = nedorucene_zpravy(sl, doruceno)
    dorucene = sorted((((z or {}).get("kdy") or "", c) for c, z in dorucene_zpravy(doruceno).items()), reverse=True)[:3]
    if jen_s_obsahem and not (otevrene or prijate or nedorucene or dorucene or slot):
        return []
    if not (stav or relace or otevrene or prijate or nedorucene or dorucene or hlaseni or slot):
        return []
    radky = ["dálkové řízení: druh %s · stav %s · od %s" % (stav.get("druh") or relace.get("druh") or "?", stav.get("stav") or "?", stav.get("kdy") or "?")]
    for o in otevrene:
        cislo = o["cislo"]
        zaznam = doruceno.get(cislo) if isinstance(doruceno.get(cislo), dict) else {}
        try:
            with open(sl.c("odpovedi", cislo + ".json"), "rb") as fh:
                otisk_odpovedi = otisk(fh.read())
        except OSError:
            otisk_odpovedi = None
        if otisk_odpovedi is None:
            jak = "bez odpovědi"
        elif zaznam.get("vysledek") == "odmitnuto" and zaznam.get("otisk") == otisk_odpovedi:
            jak = "odpověď odmítnuta (%s), čeká se na novou" % (jeden_radek(zaznam.get("duvod"), 300) or "bez oprávnění")
        else:
            jak = "odpověď je zapsaná, zpracuj ji až po řádku `dalkove: odpoved %s` (bot ji ještě může doplňovat)" % cislo
        radky.append("otevřená otázka %s (%s, %s): %s" % (cislo, o["druh"], "blokuje" if o["blokuje"] else "neblokuje", jak))
    if prijate:
        radky.append("přijaté odpovědi (poslední): %s; chybí-li rozhodnutí v dokumentech, přečti ji znovu příkazem `%s`"
                     % (", ".join("%s (%s)" % (c, jeden_radek(kdy, 40)) for kdy, c in prijate), prikaz("odpoved", shlex.quote(sl.cwd), "<N>")))
    if nedorucene:
        radky.append("nedoručené zprávy z vlákna: %s; přečti je příkazem `%s`"
                     % (", ".join(nedorucene[:STROP_OTEVRENYCH]), prikaz("zprava", shlex.quote(sl.cwd), "<N>")))
    if dorucene:
        radky.append("doručené zprávy z vlákna (poslední): %s; nevíš-li, že jsi je vyřídil, přečti je znovu příkazem `%s`"
                     % (", ".join("%s (%s)" % (c, jeden_radek(kdy, 40)) for kdy, c in dorucene), prikaz("zprava", shlex.quote(sl.cwd), "<N>")))
    if hlaseni:
        h = nacti(sl.c("hlaseni", hlaseni[-1] + ".json")) or {}
        radky.append("poslední hlášení: %s (%s)" % (hlaseni[-1], h.get("druh") or "?"))
    if slot:
        radky.append(radek_slotu(slot) + "".join(" · %s: %s" % (k, a) for k, a in adresy_slotu(slot)))
    return radky


def rozdelany_zapis_povyseni(sl):
    """Zápis povýšení na produkci běží nebo není vyhodnocený: záznam o spuštěném zápisu existuje a stav kroku nenese
    výsledek. Soubory kroku patří scripts/povyseni.py, tady se jen čtou."""
    if not os.path.exists(sl.c("povyseni", "beh-zapisu.json")):
        return False
    return not (nacti(sl.c("povyseni", "stav.json")) or {}).get("vysledek")


def registruj(sl, session, druh):
    """Registrace session ke složce; vrátí (kód, text pro kontext)."""
    for podslozka in ("otazky", "odpovedi", "hlaseni", "zpravy"):
        os.makedirs(sl.c(podslozka), exist_ok=True)
    git_exclude(sl)
    with Zamek(sl):
        relace = nacti_relaci(sl)
        marker = sl.marker() or {}
        cizi = marker.get("session_id")
        neregistruje = "Tahle session se k dálkovému řízení neregistruje: otázky klaď jen prózou a dalkove.py nevolej."
        if druh in ("vize", "povyseni") and isinstance(cizi, str) and cizi and cizi != session:
            # Složku živého běhu si jiná session nevezme: vize by archivovala jeho otázky a odpověď na ně by se ztratila.
            return 6, UVOD + ("v této složce běží běh (session %s, marker docs/.orchestrator-run). %s Když žádný běh neběží, je "
                              "marker pozůstatek: řekni to uživateli.%s"
                              % (jeden_radek(cizi, 80), neregistruje, " Povýšení jde až po úklidu běhu." if druh == "povyseni" else ""))
        if druh == "vize" and rozdelany_zapis_povyseni(sl):
            # Úklid nové vize by rozdělanému zápisu odnesl složku povyseni/ i s jeho výstupem.
            return 6, UVOD + ("v této složce běží zápis povýšení na produkci, nebo ještě není vyhodnocený "
                              "(docs/.dalkove/povyseni/beh-zapisu.json). Výsledek vyhodnotí `python3 %s zapis %s`. %s Příkaz vize "
                              "napiš znovu, až bude zápis vyhodnocený."
                              % (shlex.quote(os.path.join(PLUGIN_ROOT, "scripts", "povyseni.py")), shlex.quote(sl.cwd), neregistruje))
        stary_stav = (nacti(sl.c("stav.json")) or {}).get("stav")
        navazuje = bool(druh == "vize" and relace and relace.get("druh") == "vize" and stary_stav != "hotovo")
        vety = [UVOD + "session je registrovaná (druh %s, složka docs/.dalkove/). Otázky na majitele a hlášení pro čtenáře mimo "
                "session zapisuj i jako soubory příkazy `%s` (přehled: --help); stav tahu zapisuje hook při konci tahu."
                % (druh, prikaz("<příkaz>", shlex.quote(sl.cwd)))]
        nova = nova_relace(session, druh)
        if navazuje:
            for pole in ("zalozeno", "vize", "vize_pred", "vyhrada"):
                nova[pole] = relace.get(pole)
        elif druh == "vize":
            archiv = uklid(sl)
            for podslozka in ("otazky", "odpovedi", "hlaseni", "zpravy"):
                os.makedirs(sl.c(podslozka), exist_ok=True)
            nova["vize_pred"] = dokumenty_vize(sl)
            if archiv:
                vety.append("Soubory minulé funkce jsou v docs/.dalkove/archiv/%s/; čísla otázek a hlášení pokračují za jejími." % archiv)
        zapis_relaci(sl, nova)
        zapis_stav(sl, nova, stav="pracuje", otazka=None, duvod=None, poznamka="", ceka_na=None)
        return 0, "\n".join(vety + souhrn_navazani(sl, jen_s_obsahem=True))


# ---------- slot ----------

def radek_slotu(zaznam):
    return "slot: %s · větev %s · od %s" % (zaznam.get("slot"), zaznam.get("vetev") or "(bez gitu)", zaznam.get("od") or "?")


def adresy_slotu(zaznam):
    adresy = zaznam.get("adresy")
    return [(k, a) for k, a in adresy.items()] if isinstance(adresy, dict) else []


def vypis_slot(zaznam):
    print(radek_slotu(zaznam))
    for klic, adresa in adresy_slotu(zaznam):
        print("%s: %s" % (klic, adresa))


def doklady_slotu(sl, vzor, jmeno):
    """[(cesta od <cwd>, commit)] dokladů slotu, které existují a nesou pole commit."""
    ven = []
    for cesta in sorted(glob.glob(os.path.join(sl.cwd, vzor.replace("<slot>", jmeno)))):
        commit = (nacti(cesta) or {}).get("commit")
        if isinstance(commit, str) and commit.strip():
            ven.append((os.path.relpath(cesta, sl.cwd), commit.strip()))
    return ven


def pust_nastroj_slotu(sl, prikaz_nastroje, jmeno, vetev_rezervace, predpona):
    """Pustí příkaz projektu nad slotem; vrátí (poslední řádek stdout s předponou nebo None, důvod chyby, celý výstup,
    návratovka)."""
    import subprocess
    cely = "%s %s" % (prikaz_nastroje, shlex.quote(jmeno)) + (" --vetev %s" % shlex.quote(vetev_rezervace) if vetev_rezervace else "")
    try:
        p = subprocess.run(cely, shell=True, cwd=sl.cwd, capture_output=True, text=True, timeout=STROP_STAVU_SLOTU)
    except subprocess.TimeoutExpired:
        return None, "příkaz `%s` nedoběhl do %d s" % (cely, STROP_STAVU_SLOTU), "", None
    except OSError as e:
        return None, "příkaz `%s` nejde spustit: %s" % (cely, e), "", None
    vystup = p.stdout + (("\n" if p.stdout and not p.stdout.endswith("\n") else "") + p.stderr if p.stderr else "")
    radek = next((r.strip() for r in reversed(p.stdout.splitlines()) if r.strip().startswith(predpona)), None)
    return radek, "", vystup, p.returncode


def stav_slotu(sl, prikaz_stavu, jmeno, vetev_rezervace=None):
    """Pustí příkaz stavu slotu; vrátí (volny | obsazeny | chyba, důvod z řádku, celý výstup). Rozhoduje poslední
    neprázdný řádek začínající „slot:“, ne návratovka; když chybí, je to chyba čtení. S větví nepočítá projekt její
    rezervaci jako překážku."""
    radek, vada, vystup, kod = pust_nastroj_slotu(sl, prikaz_stavu, jmeno, vetev_rezervace, "slot:")
    m = re.match(r"slot:\s*(volny|obsazeny)\b[\s·]*(.*)$", radek) if radek else None
    if not m:
        return "chyba", vada or "výstup nenese řádek „slot: volny · …“ ani „slot: obsazeny · …“ (návratovka %d)" % kod, vystup
    return m.group(1), m.group(2).strip(), vystup


# Rezervace slotu (nepovinné klíče rezervuj a pust pole slot): drží ji projekt společně pro všechny počítače a složky.

def drzitel_z_textu(jmeno, text):
    """{slot, vetev, stroj, od} z „… · větev <v> · stroj <s> · od <čas>“ (projekt píše i „vetev“); co chybí, je None."""
    ven = {"slot": jmeno, "vetev": None, "stroj": None, "od": None}
    for kus in text.split("·"):
        m = re.match(r"\s*(?:\S+:\s*)?(v[ěe]tev|stroj|od)\s+(\S.*?)\s*$", kus)
        if m:
            ven["vetev" if m.group(1).startswith("v") else m.group(1)] = m.group(2)
    return ven


def drzitel_ze_stavu(jmeno, vystup_stavu, duvod):
    """Držitel obsazeného slotu: řádek „rezervace:“ výpisu stavu, jinak důvod z řádku „slot:“."""
    for r in vystup_stavu.splitlines():
        if r.strip().startswith("rezervace:"):
            drzitel = drzitel_z_textu(jmeno, r)
            if drzitel["vetev"]:
                return drzitel
    return drzitel_z_textu(jmeno, duvod)


def zapis_cekani(sl, ceka_na):
    """Pole ceka_na registrované složky; bez registrace nic."""
    with Zamek(sl):
        relace = nacti_relaci(sl)
        if relace and (nacti(sl.c("stav.json")) or {}).get("ceka_na") != ceka_na:
            zapis_stav(sl, relace, ceka_na=ceka_na)


def popis_drzitele(drzitel):
    kusy = ["%s %s" % (popis, drzitel[klic]) for klic, popis in (("vetev", "větev"), ("stroj", "stroj"), ("od", "od")) if drzitel.get(klic)]
    return " · ".join(kusy) or "držitele nástroj neřekl"


def rezervace_slotu(sl, prikaz_rezervace, jmeno, vetev_rezervace):
    """Pustí příkaz rezervuj nebo pust; vrátí (drzena | cizi | pustena | zadna | chyba, držitel, důvod chyby s výstupem).
    Rozhoduje poslední řádek „rezervace:“; návratovka 2 je chyba čtení nebo zápisu, i kdyby řádek vypsala."""
    radek, vada, vystup, kod = pust_nastroj_slotu(sl, prikaz_rezervace, jmeno, vetev_rezervace, "rezervace:")
    m = re.match(r"rezervace:\s*(drzena|cizi|pustena|zadna)(?![\w-])(.*)$", radek) if radek else None
    if not m or kod == 2:
        return "chyba", None, (vada or "výstup nenese výsledek rezervace (návratovka %s)" % kod) + ("\n" + vystup if vystup else "")
    return m.group(1), drzitel_z_textu(jmeno, m.group(2)), ""


def ma_rezervaci(vystup_stavu, vetev_rezervace):
    """Výpis stavu slotu jmenuje rezervaci téhle větve (řádek „rezervace: větev <v> · …“)."""
    return any(drzitel_z_textu(None, r)["vetev"] == vetev_rezervace
               for r in vystup_stavu.splitlines() if r.strip().startswith("rezervace:"))


def nastaveni_slotu(sl):
    nastaveni = (nacti(os.path.join(sl.cwd, "docs", ".run-args.json")) or {}).get("slot")
    return nastaveni if isinstance(nastaveni, dict) else {}


def vrat_rezervaci(sl, nastaveni, jmeno, vetev_rezervace):
    """Zruší rezervaci větve příkazem projektu; selhání jen ohlásí (slot je vedený jako zabraný, nic se neztratí)."""
    if not nastaveni.get("pust") or not vetev_rezervace:
        return
    vysledek, drzitel, vada = rezervace_slotu(sl, nastaveni["pust"], jmeno, vetev_rezervace)
    if vysledek == "cizi":
        pozor("rezervaci slotu %s drží jiná větev (%s), zůstává beze změny" % (jmeno, popis_drzitele(drzitel)))
    elif vysledek not in ("pustena", "zadna"):
        pozor("rezervace slotu %s pro větev %s nejde zrušit, slot zůstává zabraný; zopakuj `%s %s --vetev %s`: %s"
              % (jmeno, vetev_rezervace, nastaveni["pust"], shlex.quote(jmeno), shlex.quote(vetev_rezervace), vada))


def cmd_slot_vezmi(sl, a):
    kod = vezmi_slot(sl, a)
    if kod or not a.nasazeni:
        return kod
    p = modul_srovnani().prekazka(sl.cwd)
    if p:
        print("srovnat-main: %s; nasazení čeká na srovnání" % p[1])
        return 5
    return 0


def modul_srovnani():
    spec = importlib.util.spec_from_file_location("srovnani_pro_dalkove", os.path.join(os.path.dirname(os.path.abspath(__file__)), "srovnani.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def vezmi_slot(sl, a):
    nastaveni = nastaveni_slotu(sl)
    tabulka_cesta = a.tabulka or nastaveni.get("tabulka")
    prikaz_stavu = a.stav_prikaz or nastaveni.get("stav")
    doklad = a.doklad or nastaveni.get("doklad")
    chtene = a.slot or nastaveni.get("jmeno")
    rezervuj = nastaveni.get("rezervuj")
    aktualni = vetev(sl.cwd)
    if rezervuj and aktualni in (None, "HEAD"):
        raise Chyba(2, "slot se rezervuje pro větev a aktuální větev není (odpojená hlava nebo složka bez gitu)")

    def chyba_nastroje(co, jmeno, duvod):
        sys.stderr.write("dalkove: %s slotu %s: %s\n" % (co, jmeno, duvod))
        return 2

    preskocit, drzitele = {}, []
    zaznam = nacti(sl.c("slot.json"))
    if zaznam and isinstance(zaznam.get("slot"), str) and zaznam["slot"]:
        if aktualni is None or zaznam.get("vetev") == aktualni:
            # Slot je náš, i když ho příkaz stavu hlásí jako obsazený (obsadilo ho naše nasazení).
            if doklad and aktualni is not None:
                for cesta, commit in doklady_slotu(sl, doklad, zaznam["slot"]):
                    if not je_predek(sl.cwd, commit):
                        print("slot: %s nese cizí commit %s · doklad %s není z historie větve %s" % (zaznam["slot"], commit[:12], cesta, aktualni))
                        return 4
            if rezervuj:
                # Opakování je bez účinku; záznam z běhu bez rezervace ji tím dostane, ztracenou obnoví.
                vysledek, drzitel, vada = rezervace_slotu(sl, rezervuj, zaznam["slot"], aktualni)
                if vysledek == "cizi":
                    print("slot: %s už drží jiná větev (%s); záznam této složky zruší `%s`"
                          % (zaznam["slot"], popis_drzitele(drzitel), prikaz("slot pust", shlex.quote(sl.cwd))))
                    zapis_cekani(sl, {"co": "slot", "drzitele": [drzitel]})
                    return 4
                if vysledek != "drzena":
                    return chyba_nastroje("rezervace", zaznam["slot"], vada)
            if chtene and chtene != zaznam["slot"]:
                pozor("větev drží slot %s, žádaný %s se nebere" % (zaznam["slot"], chtene))
            vypis_slot(zaznam)
            zapis_cekani(sl, None)
            return 0
        if zaznam.get("vetev") and vetev_existuje(sl.cwd, zaznam["vetev"]):
            preskocit[zaznam["slot"]] = "drží ho větev %s v téže složce" % zaznam["vetev"]
            drzitele.append({"slot": zaznam["slot"], "vetev": zaznam["vetev"], "stroj": None, "od": zaznam.get("od")})
        else:
            # Větev záznamu už neexistuje: zahozený běh téhle složky, jeho rezervace by slot držela napořád.
            vrat_rezervaci(sl, nastaveni, zaznam["slot"], zaznam.get("vetev"))
            _smaz(sl.c("slot.json"))
    if not tabulka_cesta or not prikaz_stavu:
        raise Chyba(2, "chybí nastavení slotu: pole slot v docs/.run-args.json má nést tabulka (cesta k JSON tabulce slotů "
                       "od <cwd>) a stav (příkaz stavu slotu), nebo je dej přepínači --tabulka a --stav-prikaz")
    tabulka = nacti(tabulka_cesta if os.path.isabs(tabulka_cesta) else os.path.join(sl.cwd, tabulka_cesta))
    if not tabulka:
        raise Chyba(2, "tabulka slotů %s není čitelný neprázdný objekt JSON (jméno slotu → adresy)" % tabulka_cesta)
    if chtene:
        if chtene not in tabulka:
            raise Chyba(2, "slot %s v tabulce %s není (sloty: %s)" % (chtene, tabulka_cesta, ", ".join(tabulka)))
        kandidati = [chtene]
    else:
        kandidati = list(tabulka)
    def precti(jmeno):
        """(je náš, volny | obsazeny | chyba, důvod, výstup). Záznam se mohl ztratit: slot je náš, když ho má větev
        zarezervovaný, nebo když je obsazený a všechny jeho doklady nesou commit z historie větve."""
        vysledek, duvod, vystup = stav_slotu(sl, prikaz_stavu, jmeno, aktualni if rezervuj else None)
        nas = bool(rezervuj) and ma_rezervaci(vystup, aktualni)
        if vysledek == "obsazeny" and not nas and doklad and aktualni is not None:
            doklady = doklady_slotu(sl, doklad, jmeno)
            nas = bool(doklady) and all(je_predek(sl.cwd, commit) for _, commit in doklady)
        return nas, vysledek, duvod, vystup

    # S rezervací se nejdřív přečtou všechny sloty: vlastní rezervace na druhém z nich má přednost před volným prvním.
    stavy = {j: precti(j) for j in kandidati if j not in preskocit} if rezervuj else {}
    kandidati.sort(key=lambda j: not stavy.get(j, (False,))[0])
    duvody = []
    for jmeno in kandidati:
        if jmeno in preskocit:
            duvody.append("%s: %s" % (jmeno, preskocit[jmeno]))
            continue
        nas, vysledek, duvod, vystup = stavy.get(jmeno) or precti(jmeno)
        if vysledek == "chyba":
            sys.stderr.write("dalkove: stav slotu %s nejde přečíst: %s\n%s" % (jmeno, duvod, vystup))
            return 2
        if vysledek == "obsazeny" and not nas:
            duvody.append("%s: %s" % (jmeno, duvod or "obsazený"))
            drzitele.append(drzitel_ze_stavu(jmeno, vystup, duvod))
            continue
        if rezervuj:
            vysledek, drzitel, vada = rezervace_slotu(sl, rezervuj, jmeno, aktualni)
            if vysledek == "cizi":
                duvody.append("%s: drží ho %s" % (jmeno, popis_drzitele(drzitel)))
                drzitele.append(drzitel)
                continue
            if vysledek != "drzena":
                return chyba_nastroje("rezervace", jmeno, vada)
        adresy = tabulka[jmeno] if isinstance(tabulka[jmeno], dict) else {"adresa": tabulka[jmeno]}
        zaznam = {"verze": VERZE, "slot": jmeno, "vetev": aktualni, "od": ted(), "adresy": adresy}
        os.makedirs(sl.koren, exist_ok=True)
        with Zamek(sl):
            zapis_json(sl.c("slot.json"), zaznam)
            relace = nacti_relaci(sl)
            if relace:
                zapis_stav(sl, relace, ceka_na=None)
        vypis_slot(zaznam)
        return 0
    print("slot: zadny volny · %s" % "; ".join(duvody))
    zapis_cekani(sl, {"co": "slot", "drzitele": drzitele})
    return 4


def cmd_slot_stav(sl, a):
    zaznam = drzeny_slot(sl)
    if not zaznam:
        print("slot: zadny")
        return 4
    if a.json:
        print(json.dumps(zaznam, ensure_ascii=False, indent=2))
    else:
        vypis_slot(zaznam)
    return 0


def cmd_slot_pust(sl, a):
    nastaveni = nastaveni_slotu(sl)
    zaznam = nacti(sl.c("slot.json"))
    if zaznam and zaznam.get("slot"):
        vrat_rezervaci(sl, nastaveni, zaznam["slot"], zaznam.get("vetev"))
    elif nastaveni.get("pust") and nastaveni.get("tabulka") and vetev(sl.cwd) not in (None, "HEAD"):
        # Záznam se ztratil: rezervace větve může být na kterémkoli slotu, cizí se příkazem projektu nezmění.
        for jmeno in nacti(os.path.join(sl.cwd, nastaveni["tabulka"])) or {}:
            vrat_rezervaci(sl, nastaveni, jmeno, vetev(sl.cwd))
    with Zamek(sl):
        zaznam = nacti(sl.c("slot.json"))
        _smaz(sl.c("slot.json"))
        relace = nacti_relaci(sl)
        if relace:
            zapis_stav(sl, relace, ceka_na=None)
    if zaznam and zaznam.get("slot"):
        print("slot: %s puštěn (záznam smazán; slot sám se tím neuvolňuje)" % zaznam["slot"])
    else:
        print("slot: zadny")
    return 0


# ---------- příkazy pro model ----------

def nacti_text(a):
    if a.text_soubor:
        try:
            with open(a.text_soubor, encoding="utf-8") as fh:
                text = fh.read()
        except (OSError, UnicodeDecodeError) as e:
            raise Chyba(2, "soubor s textem %s nejde číst: %s" % (a.text_soubor, e))
    else:
        if sys.stdin is None or sys.stdin.isatty():
            raise Chyba(2, "text chybí: pošli ho na stdin, nebo dej --text-soubor <soubor>")
        text = sys.stdin.buffer.read().decode("utf-8", "replace")
    text = text.strip("\n").rstrip()
    if not text.strip():
        raise Chyba(2, "text je prázdný: pošli celý text (markdown) na stdin, nebo dej --text-soubor <soubor>")
    return text


def bez_registrace():
    pozor("složka dálkového řízení není registrovaná (docs/.dalkove/relace.json chybí), soubor je zapsaný, ale stav.json "
          "nikdo nevede; registruje ji lomítkový příkaz vize, orchestrate nebo povyseni napsaný jako prompt, nebo příkaz registruj")


def soubory_z_prepinace(sl, surove, kam):
    """[{cesta, popis}] z přepínačů --soubor 'cesta|popis'; soubor musí existovat uvnitř pracovní složky, stejný jednou."""
    ven = []
    for surovy in surove or []:
        cesta, _, popis = surovy.partition("|")
        if not cesta.strip():
            raise Chyba(2, "--soubor má tvar 'cesta|popis', dostal jsem „%s“" % surovy)
        rel = relativni(sl, cesta.strip())
        if not os.path.isfile(os.path.join(sl.cwd, rel)):
            raise Chyba(2, "soubor %s neexistuje; do %s smí jen existující soubor uvnitř pracovní složky" % (cesta.strip(), kam))
        if os.path.splitext(rel)[1].lower() not in PRIPONY_DO_VLAKNA:
            raise Chyba(2, "soubor %s do vlákna přiložit nejde (jen %s); náčrt v HTML vyfoť do PNG" % (rel, " ".join(PRIPONY_DO_VLAKNA)))
        if any(s["cesta"] == rel for s in ven):
            pozor("soubor %s je v zadání %s dvakrát, beru ho jednou" % (rel, kam))
            continue
        ven.append({"cesta": rel, "popis": popis.strip() or os.path.basename(rel)})
    return ven


def cmd_otazka(sl, a):
    druh = a.druh
    tvar = a.odpoved or {"fakta": "text", "pripominky": "volba-nebo-text"}.get(druh, "volba")
    if druh == "fakta" and tvar != "text":
        raise Chyba(2, "otázka druhu fakta má vždy odpověď text: vynech --odpoved, nebo dej --odpoved text")
    moznosti = []
    for surova in a.moznost or []:
        casti = surova.split("|", 2)
        if len(casti) < 2:
            raise Chyba(2, "--moznost má tvar 'klic|popisek|vyznam' (vyznam smí chybět), dostal jsem „%s“" % surova)
        klic, popisek, vyznam = casti[0].strip(), casti[1].strip(), casti[2].strip() if len(casti) > 2 else ""
        if not re.fullmatch(r"[a-z0-9-]+", klic):
            raise Chyba(2, "klíč možnosti „%s“ smí nést jen malá písmena bez diakritiky, číslice a pomlčku" % klic)
        if any(m["klic"] == klic for m in moznosti):
            raise Chyba(2, "klíč možnosti „%s“ je v otázce dvakrát; každá možnost má vlastní klíč" % klic)
        if not 1 <= len(popisek) <= STROP_POPISKU:
            raise Chyba(2, "popisek možnosti %s má %d znaků, smí 1 až %d (limit tlačítka): „%s“; zkrať ho a podrobnosti dej do významu"
                        % (klic, len(popisek), STROP_POPISKU, popisek))
        moznosti.append({"klic": klic, "popisek": popisek, "vyznam": vyznam})
    udeluje = [u.strip() for u in a.udeluje or []]
    if any(not u for u in udeluje):
        raise Chyba(2, "--udeluje je prázdné: každé nese jednu položku výčtu toho, co svolení uděluje")
    if druh == "povoleni" and not udeluje:
        raise Chyba(2, "otázka druhu povoleni chce aspoň jedno --udeluje (výčet toho, co svolení uděluje)")
    if druh != "povoleni" and udeluje:
        raise Chyba(2, "--udeluje patří jen k otázce druhu povoleni")
    if not moznosti and tvar != "text":
        moznosti = [{"klic": k, "popisek": p, "vyznam": v} for k, p, v in VYCHOZI_MOZNOSTI.get(druh, ())]
    if len(moznosti) > STROP_MOZNOSTI:
        raise Chyba(2, "otázka má %d možností, smí nejvýš %d; rozděl ji na víc otázek" % (len(moznosti), STROP_MOZNOSTI))
    if tvar == "volba" and len(moznosti) < 2:
        raise Chyba(2, "odpověď volba chce aspoň dvě možnosti (--moznost 'klic|popisek|vyznam'), otázka jich má %d" % len(moznosti))
    if tvar == "volba-nebo-text" and not moznosti:
        raise Chyba(2, "odpověď volba-nebo-text chce aspoň jednu možnost (--moznost 'klic|popisek|vyznam')")
    if tvar == "text" and moznosti:
        raise Chyba(2, "odpověď text nemá možnosti: vynech --moznost, nebo dej --odpoved volba-nebo-text")
    soubory = soubory_z_prepinace(sl, a.soubor, "otázky")
    if len(soubory) > STROP_SOUBORU:
        raise Chyba(2, "otázka má %d souborů, smí nejvýš %d; vyber podklady, podle kterých se rozhoduje" % (len(soubory), STROP_SOUBORU))
    text = nacti_text(a)
    kdy = ted()
    os.makedirs(sl.koren, exist_ok=True)
    with Zamek(sl):
        relace = nacti_relaci(sl)

        def tvorba(cislo):
            data = {"verze": VERZE, "id": cislo, "session": relace.get("session") if relace else None, "druh": druh,
                    "text": text, "odpoved": tvar, "blokuje": not a.neblokuje, "moznosti": moznosti, "soubory": soubory}
            if druh == "povoleni":
                data["povoleni"] = {"udeluje": udeluje}
            data["kdy"] = kdy
            return data

        cislo = zapis_cislovany(sl.c("otazky"), tvorba, pouzita_cisla(sl)["otazky"])
        if relace is not None and not a.neblokuje:
            # Session teď stojí na otázce: dřívější deklarace (třeba hotovo) neplatí. Stav při konci tahu určí otevřená
            # blokující otázka sama; až bude zodpovězená nebo stažená, deklaruje model znovu.
            relace["deklarace"] += 1
            relace["deklarovany_stav"], relace["deklarovana_poznamka"], relace["deklarovany_duvod"] = None, None, None
            zapis_relaci(sl, relace)
    if relace is None:
        bez_registrace()
    print("otázka %s zapsána: docs/.dalkove/otazky/%s.json" % (cislo, cislo))
    return 0


def ohlasene_soubory(sl):
    """{cesta: čas} souborů, které už nesla hlášení druhu slot; čas je kdy posledního z nich."""
    ven = {}
    for cislo in cisla(sl.c("hlaseni")):
        h = nacti(sl.c("hlaseni", cislo + ".json")) or {}
        if h.get("druh") != "slot":
            continue
        for p in h.get("soubory") if isinstance(h.get("soubory"), list) else []:
            if isinstance(p, dict) and isinstance(p.get("cesta"), str):
                ven[p["cesta"]] = str(h.get("kdy") or "")
    return ven


def snimky_z_vysledku(sl, obsazene):
    """[(cesta, popis)] snímků z polí snimky souborů výsledku: stavby podle jména souboru, kolečko, srovnání, uvnitř pořadí
    pole; stejná cesta jednou a platí poslední výskyt; neexistující soubor se vynechá, stejně jako snímek, který už neslo
    dřívější hlášení druhu slot a od té doby se nezměnil (druhé kolo připomínek ukazuje jen, co přibylo)."""
    ohlasene, vynechane = ohlasene_soubory(sl), 0
    zdroje = sorted(glob.glob(os.path.join(sl.cwd, "docs", ".vysledek-stavba-*.json")))
    zdroje += [c for c in (os.path.join(sl.cwd, "docs", ".vysledek-kolecko.json"), sl.c("vysledek-srovnani.json")) if os.path.exists(c)]
    podle_cesty = {}
    for zdroj in zdroje:
        snimky = (nacti(zdroj) or {}).get("snimky")
        for polozka in snimky if isinstance(snimky, list) else []:
            if not isinstance(polozka, dict) or not isinstance(polozka.get("cesta"), str) or not polozka["cesta"].strip():
                continue
            try:
                cesta = relativni(sl, polozka["cesta"].strip())
            except Chyba:
                pozor("snímek %s z %s leží mimo pracovní složku, vynechán" % (polozka["cesta"], os.path.basename(zdroj)))
                continue
            if not os.path.isfile(os.path.join(sl.cwd, cesta)):
                pozor("snímek %s z %s neexistuje, vynechán" % (cesta, os.path.basename(zdroj)))
                continue
            if cesta in obsazene:
                continue
            if cesta in ohlasene and time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(os.path.getmtime(os.path.join(sl.cwd, cesta)))) <= ohlasene[cesta]:
                vynechane += 1
                continue
            zavorka = ", ".join(x for x in ({"pred": "před", "po": "po"}.get(polozka.get("strana")),
                                            polozka.get("zarizeni") if polozka.get("zarizeni") in ("desktop", "mobil") else None) if x)
            popis = str(polozka.get("popis") or os.path.basename(cesta)).strip()
            podle_cesty.pop(cesta, None)
            podle_cesty[cesta] = "%s (%s)" % (popis, zavorka) if zavorka else popis
    if vynechane:
        pozor("%d snímků už neslo dřívější hlášení druhu slot, vynechány" % vynechane)
    return list(podle_cesty.items())


def cmd_hlaseni(sl, a):
    soubory = soubory_z_prepinace(sl, a.soubor, "hlášení")
    odkazy = []
    for surovy in a.odkaz or []:
        popis, _, adresa = surovy.partition("|")
        if not popis.strip() or not adresa.strip():
            raise Chyba(2, "--odkaz má tvar 'popis|adresa', dostal jsem „%s“" % surovy)
        odkazy.append({"popis": popis.strip(), "adresa": adresa.strip()})
    text = nacti_text(a)
    if a.snimky_z_vysledku:
        soubory += [{"cesta": c, "popis": p} for c, p in snimky_z_vysledku(sl, set(s["cesta"] for s in soubory))]
    if a.adresy_slotu:
        slot = drzeny_slot(sl)
        if slot:
            odkazy += [{"popis": "slot %s: %s" % (slot["slot"], k), "adresa": str(adr)} for k, adr in adresy_slotu(slot)]
        else:
            pozor("aktuální větev žádný slot nedrží, adresy slotu se do hlášení nepřidaly")
    davky = [soubory[i:i + STROP_SOUBORU] for i in range(0, len(soubory), STROP_SOUBORU)] or [[]]
    kdy = ted()
    zapsana = []
    os.makedirs(sl.koren, exist_ok=True)
    with Zamek(sl):
        for i, davka in enumerate(davky):
            if i == 0:
                telo, odkazy_davky = text, odkazy
            else:
                telo = "Pokračování hlášení %s: soubory %d až %d z %d." % (zapsana[0], i * STROP_SOUBORU + 1, i * STROP_SOUBORU + len(davka), len(soubory))
                odkazy_davky = []
            zapsana.append(zapis_cislovany(sl.c("hlaseni"), lambda cislo, t=telo, d=davka, o=odkazy_davky, p=(zapsana or [None])[0]: {
                "verze": VERZE, "id": cislo, "druh": a.druh, "text": t, "soubory": d, "odkazy": o, "pokracovani": p, "kdy": kdy},
                pouzita_cisla(sl)["hlaseni"]))
        relace = nacti_relaci(sl)
        if relace:
            zapis_stav(sl, relace)
    if not relace:
        bez_registrace()
    if len(zapsana) == 1:
        print("hlášení %s zapsáno" % zapsana[0])
    else:
        print("hlášení %s až %s zapsána" % (zapsana[0], zapsana[-1]))
    return 0


def trvala_pole(sl, relace, a):
    """Nastaví trvalá pole stavu z přepínačů --vize a --vyhrada; vrátí, jestli se něco změnilo."""
    zmena = False
    if a.vize:
        rel = relativni(sl, a.vize)
        if not os.path.isfile(os.path.join(sl.cwd, rel)):
            raise Chyba(2, "dokument vize %s neexistuje; --vize je existující soubor uvnitř pracovní složky" % a.vize)
        relace["vize"], zmena = rel, True
    if a.vyhrada:
        relace["vyhrada"], zmena = a.vyhrada, True
    return zmena


def registrovana(sl):
    relace = nacti_relaci(sl)
    if relace is None:
        raise Chyba(6, "složka dálkového řízení není registrovaná (docs/.dalkove/relace.json chybí): session se "
                       "neregistrovala. Registruje ji lomítkový příkaz vize, orchestrate nebo povyseni napsaný jako prompt, "
                       "nebo `%s`" % prikaz("registruj", shlex.quote(sl.cwd), "--session <id> --druh vize|beh|povyseni"))
    return relace


def cmd_stav(sl, a):
    if a.stav == "pracuje":
        raise Chyba(2, "stav pracuje deklarovat nejde (zapisuje ho hook při každém promptu); deklaruj ceka-na-agenty, "
                       "ceka-na-majitele, zastaveno nebo hotovo")
    if a.stav not in STAVY:
        raise Chyba(2, "neznámý stav „%s“; deklaruj ceka-na-agenty, ceka-na-majitele, zastaveno nebo hotovo" % a.stav)
    if a.duvod and a.stav != "zastaveno":
        raise Chyba(2, "--duvod patří jen ke stavu zastaveno")
    if a.duvod and a.duvod not in DUVODY:
        raise Chyba(2, "neznámý důvod „%s“; smí: %s" % (a.duvod, ", ".join(DUVODY)))
    with Zamek(sl):
        relace = registrovana(sl)
        trvala_pole(sl, relace, a)
        duvod = (a.duvod or "jine") if a.stav == "zastaveno" else None
        relace["deklarace"] += 1
        relace["deklarovany_stav"], relace["deklarovana_poznamka"], relace["deklarovany_duvod"] = a.stav, a.poznamka or None, duvod
        relace["deklarace_pozadi"] = 0
        zapis_relaci(sl, relace)
        blokujici = prvni_blokujici(otevrene_otazky(sl))
        if blokujici:
            # Otevřená blokující otázka má přednost před každou deklarací, stejně jako při konci tahu.
            data = zapis_stav(sl, relace, stav="ceka-na-majitele", otazka=blokujici, duvod=None,
                              poznamka="čeká na odpověď na otázku %s" % blokujici, z_hooku=True)
        else:
            data = zapis_stav(sl, relace, stav=a.stav, otazka=None, duvod=duvod, poznamka=a.poznamka or "")
    if blokujici:
        pozor("otázka %s je otevřená a blokuje: stav je ceka-na-majitele, deklarované %s začne platit, až bude zodpovězená "
              "nebo stažená (`%s`)" % (blokujici, a.stav, prikaz("odpoved-terminal", shlex.quote(sl.cwd), blokujici, "--text 'staženo: <proč>'")))
    print("stav zapsán: %s%s" % (data["stav"], " (důvod %s)" % data["duvod"] if data["duvod"] else ""))
    return 0


def cmd_poznac(sl, a):
    if not a.vize and not a.vyhrada:
        raise Chyba(2, "poznac chce aspoň jedno z --vize <dokument vize> a --vyhrada push-selhal")
    with Zamek(sl):
        relace = registrovana(sl)
        trvala_pole(sl, relace, a)
        zapis_relaci(sl, relace)
        data = zapis_stav(sl, relace)
    print("poznačeno: vize %s · výhrada %s" % (data["vize"] or "není", data["vyhrada"] or "není"))
    return 0


def cmd_odpoved(sl, a):
    cislo = cislo4(a.cislo)
    with Zamek(sl):
        v = dorucit(sl, cislo)
        text = None if a.json else text_doruceni(sl, v)
    if a.json:
        print(json.dumps({k: h for k, h in v.items() if not k.startswith("_")}, ensure_ascii=False, indent=2))
    else:
        print(text)
    return {"chybi": 3, "odmitnuto": 5, "vadna": 5}.get(v["vysledek"], 0)


def cmd_zprava(sl, a):
    cislo = cislo4(a.cislo)
    with Zamek(sl):
        v = dorucit_zpravu(sl, cislo)
        text = None if a.json else text_zpravy(sl, v)
    if a.json:
        print(json.dumps({k: h for k, h in v.items() if not k.startswith("_")}, ensure_ascii=False, indent=2))
    else:
        print(text)
    return {"chybi": 3, "vadna": 5}.get(v["vysledek"], 0)


def cmd_odpoved_terminal(sl, a):
    cislo = cislo4(a.cislo)
    otazka = nacti(sl.c("otazky", cislo + ".json"))
    if otazka is None:
        raise Chyba(3, "otázka %s neexistuje (docs/.dalkove/otazky/%s.json)" % (cislo, cislo))
    if not a.klic and not (a.text or "").strip():
        raise Chyba(2, "odpověď z terminálu chce aspoň jedno z --klic <klíč možnosti> a --text '<doslova>'")
    klice = [m["klic"] for m in moznosti_otazky(otazka)]
    if a.klic and a.klic not in klice:
        raise Chyba(2, "klíč „%s“ mezi možnostmi otázky %s není (možnosti: %s)" % (a.klic, cislo, ", ".join(klice) or "žádné"))
    cesta = sl.c("odpovedi", cislo + ".json")
    data = {"verze": VERZE, "id": cislo, "autor": "terminál", "opravneni": "produkce", "zpusob": "terminal",
            "klic": a.klic or None, "text": a.text or "", "kdy": ted()}
    with Zamek(sl):
        doruceno = nacti_doruceno(sl)
        if je_prijata(doruceno, cislo):
            raise Chyba(2, "otázka %s už má přijatou odpověď (docs/.dalkove/odpovedi/%s.json, přijata %s) a odpověď z terminálu "
                           "ji nepřepisuje. Mění-li majitel rozhodnutí, řekni to hlášením druhu zprava a jednej podle jeho nového pokynu"
                        % (cislo, cislo, jeden_radek(doruceno[cislo].get("kdy"), 40) or "dřív"))
        if (a.text or "").strip().lower().startswith("staženo") and os.path.exists(cesta):
            # Člověk mezitím odpověděl a session o tom neví: stažení by jeho odpověď zahodilo beze stopy.
            v = dorucit(sl, cislo)
            if v["vysledek"] == "prijato":
                print(UVOD + "otázka %s se nestahuje, mezitím na ni přišla odpověď. Neplatí-li otázka dál, polož novou; tahle "
                             "je zodpovězená.\n%s" % (cislo, text_doruceni(sl, v)))
                return 5
        # Odpověď čtenáře, která přijatá není (odmítnutá, vadná, ještě nedoručená), odpověď majitele z terminálu nahradí:
        # jinak by svolení nešlo dát u terminálu, jakmile k otázce někdo bez oprávnění cokoli zapsal.
        nahrazena = nacti(cesta) or {} if os.path.exists(cesta) else None
        bajty = serializuj(data)
        zapis_bajty(cesta, bajty)
        # Otisk z bajtů, které skript sám zapsal: kdyby soubor mezitím přepsal čtenář, jeho obsah se jako přijatý nevede.
        doruceno[cislo] = {"otisk": otisk(bajty), "kdy": data["kdy"], "vysledek": "prijato", "duvod": None}
        zapis_json(sl.c("doruceno.json"), doruceno)
    if nahrazena is not None:
        nahrazena = nahrazena if isinstance(nahrazena, dict) else {}
        pozor("odpověď z terminálu nahradila nepřijatou odpověď čtenáře k otázce %s (%s: %s)" % (
            cislo, jeden_radek(nahrazena.get("autor"), STROP_AUTORA) or "?", jeden_radek(nahrazena.get("text"), 300) or "bez textu"))
    print("odpověď %s zapsána z terminálu: docs/.dalkove/odpovedi/%s.json" % (cislo, cislo))
    return 0


def cmd_navazani(sl, a):
    with Zamek(sl):
        if a.session is not None and vlastnik(sl, a.session) is None:
            return 0
        radky = souhrn_navazani(sl)
    if radky:
        print("\n".join(radky))
    return 0


# ---------- příkazy pro hooky ----------

def cmd_registruj(sl, a):
    kod, text = registruj(sl, a.session, a.druh)
    print(text)
    return kod


def cmd_prompt(sl, a):
    prompt = sys.stdin.buffer.read().decode("utf-8", "replace").strip() if sys.stdin is not None and not sys.stdin.isatty() else ""
    if not a.session:
        return 0
    slova = prompt.split(None, 1)
    druh = REGISTRUJICI.get(slova[0]) if slova else None
    if druh:
        print(registruj(sl, a.session, druh)[1])
        return 0
    radek = RADEK_CTENARE.match(prompt)
    co = {"odpoved": "odpověď na otázku", "zprava": "zpráva"}.get(radek.group(1)) if radek else None
    with Zamek(sl):
        relace = vlastnik(sl, a.session)
        if relace is None:
            if radek:
                cizi = nacti_relaci(sl)
                if cizi:
                    print(UVOD + "tahle session složku dálkového řízení nevlastní; %s %s patří session %s (druh %s). "
                          "Nic s ní nedělej." % (co, radek.group(2), cizi.get("session"), cizi.get("druh")))
                else:
                    print(UVOD + "složka dálkového řízení není registrovaná, %s %s nemá komu patřit. Nic s ní nedělej."
                          % (co, radek.group(2)))
            return 0
        if radek:
            cislo = radek.group(2)
            print(text_doruceni(sl, dorucit(sl, cislo)) if radek.group(1) == "odpoved" else text_zpravy(sl, dorucit_zpravu(sl, cislo)))
            # Session na řádek čtenáře pracuje vždy, i když odpověď nepřijme (řekne to hlášením): čtenář podle stavu
            # pozná, že řádek došel. Stojící stav se po tahu vrátí s původním časem.
            zapis_stav(sl, relace, stav="pracuje", otazka=None, duvod=None, poznamka="")
            return 0
        zapis_stav(sl, relace, stav="pracuje", otazka=None, duvod=None, poznamka="")
        otevrene = otevrene_otazky(sl)
    # Radu dostane jen zpráva člověka: ne notifikace úlohy, ne cron a ne řádek čtenáře (začíná „dalkove:“), jehož text
    # by se jinak mohl zapsat jako odpověď majitele z terminálu.
    if otevrene and not prompt.startswith(("<", "dev-pipeline:", "dalkove:")):
        print(UVOD + "Otevřené otázky: %s. Odpovídá-li tahle zpráva na některou, zapiš to příkazem `%s` (u volby `--klic <klíč>`)."
              % (popis_otazek(otevrene), prikaz("odpoved-terminal", shlex.quote(sl.cwd), "<N>", "--text '<doslova>'")))
    return 0


def duvod_z_textu(text):
    for vzor, duvod in DUVODY_Z_TEXTU:
        if vzor.search(text):
            return duvod
    return "jine"


def cmd_konec_tahu(sl, a):
    with Zamek(sl):
        relace = vlastnik(sl, a.session)
        if relace is None:
            return 0
        otevrene = otevrene_otazky(sl)
        blokujici = prvni_blokujici(otevrene)
        otazka, duvod = None, None
        if a.stav_behu is not None:
            # Orchestrátor: stav říká řádek „stav běhu:“ handoffu; hook ho předává jen tehdy, když konec tahu sám pustil.
            # Na majitele čeká jen s otevřenou blokující otázkou (zastavení, která čekají na rozhodnutí, ji mají);
            # neblokující otázka zbylá po vizi stav běhu neovlivní: čekání na slot, odklad a limit zůstávají zastaveno.
            text = a.stav_behu.strip()
            maly = text.lower()
            poznamka = text
            if maly.startswith(("běží", "bezi")):
                stav = "ceka-na-agenty"
            elif maly.startswith("zastaveno"):
                duvod = duvod_z_textu(maly)
                stav, otazka = ("ceka-na-majitele", blokujici) if blokujici else ("zastaveno", None)
            elif maly.startswith("hotovo"):
                # Handoff nese „hotovo“ už před závěrečnou kontrolou (kontroluje se konečný obsah dokumentů). Konec běhu je až
                # smazaný marker, dřív by čtenář ohlásil výsledek, který kontrola ještě může shodit.
                if os.path.exists(os.path.join(sl.cwd, "docs", ".orchestrator-run")):
                    stav, poznamka = "ceka-na-agenty", "závěrečná kontrola a úklid"
                else:
                    stav = "hotovo"
            else:
                stav = "ceka-na-agenty"
        else:
            # Vize a povýšení, v tomto pořadí: otevřená blokující otázka (i před úlohou na pozadí: dlouho běžící náhled
            # nebo sledování by jinak stav držely na čekání na agenty), deklarace hotovo nebo zastaveno, běžící úloha na
            # pozadí, jiná deklarace z tohoto tahu, jen neblokující otázka bez deklarace (session čeká už jen na ni), jinak
            # tah jednou vrátit. Deklarované hotovo a zastaveno platí i přes úlohy na pozadí, které běžely už na konci
            # tahu s deklarací (náhled aplikace, sledování: čtenář by jinak konec vize nikdy neviděl); až když jich běží
            # víc, session zase pracuje a stav je čekání na agenty.
            deklarovano = relace["deklarace"] > relace["deklarace_stop"]
            deklarovany = relace.get("deklarovany_stav")
            konecny = deklarovany in ("hotovo", "zastaveno")
            if blokujici:
                stav, otazka, poznamka = "ceka-na-majitele", blokujici, "čeká na odpověď na otázku %s" % blokujici
            elif konecny and (deklarovano or a.pozadi <= relace["deklarace_pozadi"]):
                stav, poznamka = deklarovany, relace.get("deklarovana_poznamka") or ""
                if deklarovano:
                    relace["deklarace_pozadi"] = max(a.pozadi, 0)
            elif a.pozadi > 0:
                stav, poznamka = "ceka-na-agenty", "běží úlohy na pozadí: %d" % a.pozadi
            elif deklarovano and deklarovany in STAVY:
                stav, poznamka = deklarovany, relace.get("deklarovana_poznamka") or ""
                if stav == "ceka-na-agenty" and a.pozadi == 0:
                    stav = "ceka-na-majitele"
            elif otevrene:
                otazka = prvni_otevrena(otevrene)
                stav, poznamka = "ceka-na-majitele", "čeká na odpověď na otázku %s" % otazka
            elif not a.podruhe:
                cwd = shlex.quote(sl.cwd)
                print("blok: Tah končí bez otázky v souboru a bez úloh na pozadí. Ptáš-li se majitele, zapiš otázku (`%s`); "
                      "jen informuješ-li, zapiš stav (`%s`, po dokončení práce `%s`).%s"
                      % (prikaz("otazka", cwd, "…"), prikaz("stav", cwd, "ceka-na-majitele --poznamka '…'"), prikaz("stav", cwd, "hotovo"),
                         " Běží-li ti agenti na pozadí, zapiš `%s`." % prikaz("stav", cwd, "ceka-na-agenty") if a.pozadi < 0 else ""))
                return 0
            else:
                stav, poznamka = "ceka-na-majitele", "konec tahu bez otázky v souboru"
            if stav == "zastaveno":
                duvod = relace.get("deklarovany_duvod") or "jine"
        if relace["deklarace_stop"] != relace["deklarace"]:
            relace["deklarace_stop"] = relace["deklarace"]
            zapis_relaci(sl, relace)
        zapis_stav(sl, relace, stav=stav, otazka=otazka, duvod=duvod, poznamka=poznamka, z_hooku=True)
    return 0


def cmd_chyba_api(sl, a):
    with Zamek(sl):
        relace = vlastnik(sl, a.session)
        if relace is None or a.limit != 1:
            return 0
        zapis_stav(sl, relace, stav="zastaveno", otazka=None, duvod="limit", poznamka="limit účtu: session stojí do resetu nebo přepnutí účtu",
                   z_hooku=True)
    return 0


# ---------- příkazová řádka ----------

class Rozbor(argparse.ArgumentParser):
    def __init__(self, *args, **kwargs):
        kwargs.setdefault("allow_abbrev", False)
        argparse.ArgumentParser.__init__(self, *args, **kwargs)

    def error(self, message):
        sys.stderr.write("dalkove: chybný vstup: %s\n%s" % (message, self.format_usage()))
        sys.exit(2)


# Přepínače s volným textem: hodnota smí začínat pomlčkou (odrážka, záporné číslo), proto se s přepínačem spojí předem.
S_HODNOTOU = ("--text", "--poznamka", "--moznost", "--soubor", "--odkaz", "--udeluje", "--stav-behu", "--stav-prikaz", "--session")
VZDY_NULA = ("prompt", "konec-tahu", "chyba-api")


def spoj_hodnoty(argv):
    ven, i = [], 0
    while i < len(argv):
        if argv[i] in S_HODNOTOU and i + 1 < len(argv):
            ven.append("%s=%s" % (argv[i], argv[i + 1]))
            i += 2
        else:
            ven.append(argv[i])
            i += 1
    return ven


def rozbor():
    p = Rozbor(prog="dalkove.py", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    prikazy = p.add_subparsers(dest="prikaz", metavar="<příkaz>", parser_class=Rozbor)
    prikazy.required = True

    def novy(kde, jmeno, funkce):
        d = kde.add_parser(jmeno)
        d.add_argument("cwd")
        d.set_defaults(funkce=funkce)
        return d

    d = novy(prikazy, "otazka", cmd_otazka)
    d.add_argument("--druh", required=True, choices=DRUHY_OTAZEK)
    d.add_argument("--odpoved", choices=TVARY_ODPOVEDI)
    d.add_argument("--neblokuje", action="store_true")
    d.add_argument("--text-soubor")
    d.add_argument("--moznost", action="append")
    d.add_argument("--udeluje", action="append")
    d.add_argument("--soubor", action="append")

    d = novy(prikazy, "hlaseni", cmd_hlaseni)
    d.add_argument("--druh", required=True, choices=DRUHY_HLASENI)
    d.add_argument("--text-soubor")
    d.add_argument("--soubor", action="append")
    d.add_argument("--odkaz", action="append")
    d.add_argument("--snimky-z-vysledku", action="store_true")
    d.add_argument("--adresy-slotu", action="store_true")

    d = novy(prikazy, "stav", cmd_stav)
    d.add_argument("stav")
    d.add_argument("--poznamka")
    d.add_argument("--duvod")
    d.add_argument("--vize")
    d.add_argument("--vyhrada", choices=VYHRADY)

    d = novy(prikazy, "poznac", cmd_poznac)
    d.add_argument("--vize")
    d.add_argument("--vyhrada", choices=VYHRADY)

    d = novy(prikazy, "odpoved", cmd_odpoved)
    d.add_argument("cislo")
    d.add_argument("--json", action="store_true")

    d = novy(prikazy, "zprava", cmd_zprava)
    d.add_argument("cislo")
    d.add_argument("--json", action="store_true")

    d = novy(prikazy, "odpoved-terminal", cmd_odpoved_terminal)
    d.add_argument("cislo")
    d.add_argument("--klic")
    d.add_argument("--text")

    d = novy(prikazy, "navazani", cmd_navazani)
    d.add_argument("--session")

    slot = prikazy.add_parser("slot").add_subparsers(dest="co", metavar="vezmi|stav|pust", parser_class=Rozbor)
    slot.required = True
    d = novy(slot, "vezmi", cmd_slot_vezmi)
    d.add_argument("--slot")
    d.add_argument("--tabulka")
    d.add_argument("--stav-prikaz")
    d.add_argument("--doklad")
    d.add_argument("--nasazeni", action="store_true")
    d = novy(slot, "stav", cmd_slot_stav)
    d.add_argument("--json", action="store_true")
    novy(slot, "pust", cmd_slot_pust)

    d = novy(prikazy, "registruj", cmd_registruj)
    d.add_argument("--session", required=True)
    d.add_argument("--druh", required=True, choices=DRUHY_SESSION)

    d = novy(prikazy, "prompt", cmd_prompt)
    d.add_argument("--session", default="")

    d = novy(prikazy, "konec-tahu", cmd_konec_tahu)
    d.add_argument("--session", default="")
    d.add_argument("--stav-behu")
    d.add_argument("--pozadi", type=int, default=-1)
    d.add_argument("--podruhe", action="store_true")

    d = novy(prikazy, "chyba-api", cmd_chyba_api)
    d.add_argument("--session", default="")
    d.add_argument("--limit", type=int, choices=(0, 1), default=0)
    return p


def main(argv):
    for proud in (sys.stdout, sys.stderr):
        try:
            proud.reconfigure(encoding="utf-8")
        except (AttributeError, ValueError):
            pass
    hook = bool(argv) and argv[0] in VZDY_NULA
    try:
        a = rozbor().parse_args(spoj_hodnoty(argv))
        if not os.path.isdir(a.cwd):
            raise Chyba(2, "pracovní složka %s neexistuje; <cwd> je kořen pracovní složky session (složka, ve které leží docs/)" % a.cwd)
        return a.funkce(Slozka(a.cwd), a)
    except Chyba as e:
        if hook:
            return 0
        sys.stderr.write("dalkove: %s\n" % e)
        return e.kod
    except SystemExit as e:
        if hook:
            return 0
        raise e
    except Exception as e:
        # Hook kvůli dálkovému řízení nesmí selhat; u příkazů pro model je nečekaná chyba chyba vstupu nebo prostředí.
        if hook:
            return 0
        sys.stderr.write("dalkove: nečekaná chyba: %s: %s\n" % (type(e).__name__, e))
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
