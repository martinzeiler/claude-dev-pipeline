#!/usr/bin/env python3
"""Krok povýšení větve ze zkušebního slotu na produkci nad nástrojem projektu: plán, otázka svolení, zápis.

Běh nasazuje na zkušební slot a do main neslučuje; na produkci jde větev tímto krokem, zvlášť a jen se svolením majitele.
Skript nástroj projektu jen pouští a čte: jeho jméno nezná (příkaz dostane `plan` v --prikaz a uloží ho do stavu kroku)
a pokyny z jeho posledního řádku neprovádí, jen je předává (stdout, hlášení). <cwd> je kořen pracovní složky, ve které běh
skončil (leží v ní docs/ i doklady slotu; smí to být připojená složka gitu, main rozbalený mít nemusí); nástroj se pouští
v ní, proto skript pouštěj mimo sandbox. Po povýšení může složka stát na odpojeném main a větev být smazaná.

Použití:
  povyseni.py plan   <cwd> --prikaz '<příkaz povýšení>' (--zprava-text T | --zprava-soubor F) [--slot S]
  povyseni.py otazka <cwd> --udeluje T [--udeluje T]…
  povyseni.py zapis  <cwd>
  povyseni.py stav   <cwd>

Kontrakt nástroje (příkaz je v CLAUDE.md projektu): `<příkaz> --slot <slot> --zprava <soubor> [--zapis]`; bez --zapis nic
nemění a vypíše plán. Poslední neprázdný řádek jeho stdout je `povyseni: hotovo|plan|castecne|zastaveno · …`. Rozhoduje
ten řádek, ne návratovka: `hotovo` se selhaným pushem vrací 1 a řádek nese slova „push selhal“. Stderr nástroje (stack
neočekávané chyby, varování běhového prostředí) o výsledku nerozhoduje; ukládá se do téhož souboru za řádek
„--- stderr ---“.

Přepínače --slot, --zprava a --zapis přidává k příkazu krok sám: --prikaz se dává bez nich. Příkaz, který některý z nich
už nese (i jako --zapis=…, v uvozovkách nebo uvnitř vnořeného příkazu shellu), končí kódem 2 a nic se nepustí: plán by
jinak pustil zápis na produkci bez otázky a bez svolení.

plan    Slot z --slot, jinak z docs/.dalkove/slot.json (jeho větev musí být aktuální větev). Není-li větev srovnaná
        s hlavní (scripts/srovnani.py, prekazka: chybí jí commit, hlavní větev nese nepushnutý kód nebo ji musí srovnat
        člověk, srovnání není dokončené nebo ověřené), nástroj nepustí: vypíše řádek `srovnani: <druh> · …`, zapíše hlášení
        druhu zastaveni a stav zastaveno s důvodem jine (u druhu zastaveno vada, bez poznámky: čekáním ani srovnáním se
        nevyřeší), kód 10. Povýšení samo nic neslučuje. Zprávu sloučení zapíše do
        docs/.dalkove/povyseni/zprava.txt (gitignorované místo: brána nástroje chce čistý strom) a pustí příkaz bez
        --zapis (strop 30 minut, po něm plán ukončí: nic nemění), výstup průběžně do docs/.dalkove/povyseni/plan.txt.
        Poslední řádek `povyseni: plan`: zapíše hlášení druhu povyseni-plan (řádek plánu, pod ním konec výstupu v bloku
        kódu, příloha plan.txt) a stav kroku; stdout `plán: <řádek>` a `hlášení <NNNN>`, kód 0. Jiný konec (zastaveno,
        bez řádku, strop): stdout `plán neprošel: <řádek>` a cesta k plan.txt, kód 5, hlášení ani stav kroku nevzniknou
        (vadu brány smí volající napravit a plán pustit znovu; co do vlákna, rozhodne on); neignoruje-li git
        docs/.dalkove/, řekne to řádek `pozor:` (brána pak vidí soubory kroku jako špinavý strom). Spuštěný plán ruší
        předchozí plán i s jeho otázkou.
otazka  Jen po úspěšném plánu a nad stejným commitem. Zapíše otázku druhu povoleni (co se povýší, řádek plánu, číslo
        hlášení plánu, výčet z --udeluje) a její číslo uloží do stavu kroku; stdout `otázka <NNNN>`. Jeden plán má
        jednu otázku; nové svolení je nový plán.
zapis   Nástroj se --zapis pustí jen tehdy, když platí všechno: stav kroku s otázkou existuje, běh skončil, HEAD a větev
        jsou stejné jako při plánu a `dalkove.py odpoved <cwd> <N> --json` vrátí přijatou odpověď (prijato, oprava,
        uz-doruceno) s oprávněním produkce a klíčem ano. Jiný klíč je svolení neudělené; odmítnutá, vadná nebo chybějící
        odpověď znamená čekat. Potom se znovu ptá, jestli je větev srovnaná s hlavní: když mezi plánem a svolením na hlavní
        větev něco přibylo, končí jako plan (kód 10, řádek `srovnani: …`, hlášení, stav) a nástroj se nepustí. Zápis se pouští nejvýš jednou na plán, výstup průběžně do
        docs/.dalkove/povyseni/zapis.txt. Podle posledního řádku:
          hotovo bez „push selhal“   výsledek hotovo, kód 0
          hotovo s „push selhal“     výsledek hotovo-push-selhal, kód 0 (produkce je nasazená), výhrada push-selhal do stavu
          castecne                   výsledek castecne, kód 7
          zastaveno                  výsledek zastaveno, kód 8
          plan, jiný nebo žádný      výsledek neznamy, kód 9
        Po hotovo a hotovo-push-selhal pustí záznam o drženém slotu (`dalkove.py slot pust`) a do stavu kroku zapíše
        `uvolnit: <slot>`: slot projektu sám neuvolňuje, řádek `uvolneni slotu: …` nástroje jen zopakuje. Po castecne,
        zastaveno a neznamy zapíše hlášení druhu zastaveni (řádek, příloha zapis.txt) a stav zastaveno s důvodem vada.
        Zastavil-li nástroj dřív, než větev sloučil, a větev přitom srovnaná není (na hlavní větev něco přibylo až po
        kontrole), nesou hlášení, stav i řádek `srovnani: …` na stdout totéž co u kódu 10; kód zůstává 8.
        Stdout vždy `výsledek: <výsledek>` a `řádek: <poslední řádek>`; co se po zápisu nepovedlo zapsat přes
        dalkove.py, říká řádek `pozor:` a výsledek ani jeho kód to nemění.
        Zápis trvá desítky minut: pouštěj ho na pozadí. Nástroj se --zapis běží oddělený od kroku (dvojí fork: jeho
        rodičem je dozorující proces, jehož rodičem je init, ne krok) a píše rovnou do souborů; krok na něj jen čeká
        dotazem na živost jeho skupiny procesů. Konec kroku (signál, zabití kroku i s jeho skupinou nebo stromem
        procesů, zastavení úlohy na pozadí, konec session) proto nasazení nezabije, a krok sám nástroj se --zapis
        neukončuje nikdy (dozor je ve výpisu procesů vidět pod příkazem kroku, i když krok už skončil).
        Čeká nejdéle strop čekání (3 hodiny); běží-li nástroj déle, vypíše `výsledek: bezi`
        a `řádek: <zatím poslední řádek>`, nic nezapíše a skončí kódem 6, nástroj běží dál.
        Další `zapis` nic nepouští: běží-li nástroj, počká na něj (znovu nejdéle strop čekání), po jeho konci výstup
        vyhodnotí a vrátí kód výsledku; čeká-li na něj právě jiný krok, skončí kódem 2. Po zapsaném výsledku končí
        kódem 2 („povýšení už proběhlo: <výsledek>“).
stav    Vytiskne stav kroku čitelně (plán, otázka, zápis, co zbývá); nic nemění, odpověď nevyzvedává, kód 0.

Plán, otázka a zápis se nad jednou složkou nepřekrývají: drží výlučný zámek (docs/.dalkove/povyseni/zamek, padá
s procesem kroku); druhý krok skončí kódem 2.

Soubory v docs/.dalkove/povyseni/: zprava.txt, plan.txt, zapis.txt, stav.json (stav kroku: {verze, slot, vetev, commit,
prikaz, zprava, plan_radek, hlaseni, otazka, vysledek, kdy}, po otázce udeluje, po zápisu radek, navratovka, uvolnit,
hlaseni_zapisu, kdy_zapisu), beh-zapisu.json (záznam o spuštěném zápisu: skupina procesů nástroje; dokud existuje, zápis
se podruhé nepustí), zapis.zije (zámek živosti, který nástroj dědí), konec-zapisu.json (návratovka nástroje od dozoru),
zapis-predchozi.txt (výstup zápisu minulého plánu), zamek.

`dalkove.py` volá jako podproces vedle sebe; cestu přebije proměnná DEV_PIPELINE_DALKOVE (testy). Stropy v sekundách
přebijí DEV_PIPELINE_POVYSENI_STROP_PLAN a DEV_PIPELINE_POVYSENI_STROP_ZAPIS (testy).

Návratové kódy: 0 v pořádku · 2 chybný vstup nebo nesplněná podmínka (nic se nepouští, hláška na stderr říká proč)
· 3 dalkove.py selhal tam, kde na něm krok stojí (hlášení plánu, otázka, čtení odpovědi) · 5 plán neprošel · 6 zápis běží
déle než strop čekání a běží dál (výsledek zatím není) · 7 castecne · 8 zastaveno · 9 neznamy · 10 větev není srovnaná
s hlavní větví · 130 krok přerušen signálem (plán je ukončen, zápis běží dál).
"""
import fcntl
import importlib.util
import json
import os
import re
import resource
import shlex
import signal
import subprocess
import sys
import time
from datetime import datetime, timezone

VERZE = 1
STROP_PLAN = 30 * 60
STROP_ZAPIS = 3 * 60 * 60        # strop čekání na nástroj se --zapis; nástroj sám se neukončuje
VYSTUP_V_HLASENI = 6000          # nejvýš tolik posledních znaků výstupu plánu jde do textu hlášení
SLOZKA = ("docs", ".dalkove", "povyseni")
RADEK_NASTROJE = re.compile(r"povyseni:\s*(hotovo|plan|castecne|zastaveno)(?![\w-])")
KODY = {"hotovo": 0, "hotovo-push-selhal": 0, "castecne": 7, "zastaveno": 8, "neznamy": 9}
KOD_BEZI = 6
LIDSKY = {"castecne": "částečně: část aplikací je na produkci, část ne",
          "zastaveno": "zastaveno",
          "neznamy": "bez závěrečného řádku nástroje, stav produkce není znám"}
PRIJATE = ("prijato", "oprava", "uz-doruceno")
POKYNY = "Pokyny z řádku jsou pro majitele; krok povýšení provede jen návrat nepushnutého sloučení, když jeho příkaz řádek nese."
PREPINACE_KROKU = ("--zapis", "--slot", "--zprava")
SIGNALY = (signal.SIGTERM, signal.SIGINT, signal.SIGHUP)
ZDEDENE_FD_STROP = 65536


class Preruseni(Exception):
    """Krok dostal signál k ukončení, zatímco čekal na nástroj."""


class NejdeSpustit(Exception):
    """Nástroj se nepodařilo pustit: nic neběží a nic se nezměnilo."""


def chyba(kod, text):
    print(f"povyseni.py: {text}", file=sys.stderr)
    sys.exit(kod)


def ted():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def v_kroku(cwd, jmeno):
    return os.path.join(cwd, *SLOZKA, jmeno)


def od_korene(jmeno):
    return "/".join(SLOZKA + (jmeno,))


def nacti_json(cesta):
    """Objekt ze souboru JSON; None, když soubor chybí, nejde přečíst nebo nenese objekt."""
    try:
        with open(cesta, encoding="utf-8") as f:
            d = json.load(f)
    except (OSError, ValueError):
        return None
    return d if isinstance(d, dict) else None


def zapis_json(cesta, data):
    tmp = f"{cesta}.{os.getpid()}.tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write("\n")
    os.replace(tmp, cesta)


def smaz(cesta):
    try:
        os.remove(cesta)
    except OSError:
        pass


def git(cwd, *args):
    try:
        r = subprocess.run(["git", "-C", cwd] + list(args), capture_output=True, encoding="utf-8", errors="replace", timeout=60)
    except (OSError, subprocess.SubprocessError):
        return ""
    return r.stdout.strip() if r.returncode == 0 else ""


def git_ignoruje(cwd, cesta):
    """Jestli git cestu ignoruje; když se to nedá zjistit, ano (varování jen s jistotou)."""
    try:
        return subprocess.run(["git", "-C", cwd, "check-ignore", "-q", cesta], capture_output=True, timeout=60).returncode != 1
    except (OSError, subprocess.SubprocessError):
        return True


def vetev_a_commit(cwd):
    """(větev, commit) pracovní složky; chybí-li jedno, povýšení nemá nad čím stát."""
    vetev, commit = git(cwd, "symbolic-ref", "--short", "-q", "HEAD"), git(cwd, "rev-parse", "HEAD")
    if not commit:
        chyba(2, f"{cwd} není git repozitář s commitem; povýšení se pouští ve složce, ve které běh skončil, na větvi, kterou slot vyzkoušel")
    if not vetev:
        chyba(2, "HEAD není na větvi (odpojený HEAD); povýšení se pouští na větvi, kterou slot vyzkoušel")
    return vetev, commit


def dalkove(args, vstup=None):
    """(kód, stdout, stderr) příkazu dalkove.py; kód None, když skript nejde spustit."""
    skript = os.environ.get("DEV_PIPELINE_DALKOVE") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "dalkove.py")
    try:
        r = subprocess.run([sys.executable, "-I", skript] + list(args), input=vstup, capture_output=True, encoding="utf-8",
                           errors="replace", timeout=300)
    except (OSError, subprocess.SubprocessError) as e:
        return None, "", str(e)
    return r.returncode, r.stdout, r.stderr


def duvod_dalkove(kod, out, err):
    radky = (err.strip() or out.strip()).splitlines()
    return f"kód {kod}: {radky[-1] if radky else 'bez výstupu'}" if kod is not None else f"nejde spustit: {err}"


def cislo(text, slovo):
    m = re.search(slovo + r"\s+(\d{4})\b", text)
    return m.group(1) if m else None


def volby(argv, jednou=(), vickrat=()):
    """Přepínače s hodnotou do slovníku; neznámý, neúplný nebo opakovaný přepínač končí kódem 2."""
    out = {k: [] for k in vickrat}
    i = 0
    while i < len(argv):
        k = argv[i]
        if k not in jednou and k not in vickrat:
            chyba(2, f"neznámý argument {k} (viz povyseni.py --help)")
        if i + 1 >= len(argv):
            chyba(2, f"argument {k} nemá hodnotu")
        if k in vickrat:
            out[k].append(argv[i + 1])
        elif k in out:
            chyba(2, f"argument {k} je dvakrát")
        else:
            out[k] = argv[i + 1]
        i += 2
    return out


def strop(promenna, vychozi):
    try:
        return max(1, int(os.environ.get(promenna) or vychozi))
    except ValueError:
        return vychozi


def trvani(sekund):
    return f"{sekund // 60} min" if sekund >= 60 else f"{sekund} s"


def over_prikaz(prikaz, kdo):
    """Příkaz povýšení nesmí nést přepínače, které přidává krok: s --zapis by už plán zapisoval na produkci bez svolení,
    s --slot nebo --zprava by nástroj dostal jiný slot nebo zprávu, než jmenuje otázka. Hledá se ve slovech příkazu
    (--zapis i --zapis=…, i v uvozovkách) i v jeho textu (vnořený příkaz shellu); nález končí kódem 2."""
    try:
        slova = shlex.split(prikaz)
    except ValueError as e:
        chyba(2, f"{kdo}: příkaz povýšení nejde rozložit na slova ({e}); nic se nepustilo")
    nese = [p for p in PREPINACE_KROKU
            if any(s == p or s.startswith(p + "=") for s in slova) or re.search(r"(?<![\w-])" + re.escape(p) + r"(?![\w-])", prikaz)]
    if nese:
        chyba(2, f"{kdo}: příkaz povýšení nese {', '.join(nese)}; přepínače slotu, zprávy a zápisu (--slot, --zprava, --zapis) "
                 "přidává krok sám: plán vždy bez --zapis, zápis až po svolení majitele. Dej příkaz bez nich; nic se nepustilo")


# ---------- signály, zámek kroku, živost nástroje ----------

def preruseni(*_):
    raise Preruseni()


def zachyt_signaly():
    """Signál k ukončení od teď zvedne Preruseni (instaluje se před startem nástroje); signál, který volající ignoruje,
    zůstává ignorovaný. Vrací původní obsluhy pro vrat_signaly."""
    puvodni = {}
    for s in SIGNALY:
        if signal.getsignal(s) != signal.SIG_IGN:
            puvodni[s] = signal.signal(s, preruseni)
    return puvodni


def vrat_signaly(puvodni):
    for s, obsluha in puvodni.items():
        signal.signal(s, obsluha)


_zamek_kroku = None     # deskriptor výlučného zámku kroku; drží se do konce procesu


def zamkni_krok(cwd):
    """Výlučný zámek kroku nad složkou povýšení (flock: padá s procesem, nezůstane po zabitém kroku). False, když ho
    drží jiný krok."""
    global _zamek_kroku
    fd = os.open(v_kroku(cwd, "zamek"), os.O_RDWR | os.O_CREAT, 0o644)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        os.close(fd)
        return False
    _zamek_kroku = fd
    return True


def zaznam_zapisu(cwd):
    """Záznam o spuštěném zápisu (beh-zapisu.json); None, když není. Soubor, který nejde přečíst, je prázdný záznam."""
    cesta = v_kroku(cwd, "beh-zapisu.json")
    z = nacti_json(cesta)
    return z if z is not None else ({} if os.path.exists(cesta) else None)


def drzi_zivost(cwd):
    """Jestli někdo drží zámek živosti zapis.zije. Držet ho smí jen procesy, které ho zdědily při startu zápisu (dozor,
    nástroj a jeho potomci): cizí proces, který dostal recyklované číslo, ho nemá."""
    try:
        fd = os.open(v_kroku(cwd, "zapis.zije"), os.O_RDWR)
    except OSError:
        return False
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return True
    finally:
        os.close(fd)
    return False


def zije_nastroj(cwd, zaznam):
    """Nástroj se --zapis běží, když jeho skupina procesů existuje (dozor, nástroj i potomci, kteří ho přežili) a je
    naše (někdo z ní drží zámek živosti). Samotné číslo skupiny nestačí: po jejím konci ho smí dostat cizí proces."""
    pgid = zaznam.get("pgid")
    if not isinstance(pgid, int) or isinstance(pgid, bool) or pgid <= 1:
        return False
    try:
        os.killpg(pgid, 0)
    except PermissionError:
        pass
    except OSError:
        return False
    return drzi_zivost(cwd)


# ---------- spuštění nástroje ----------

def ukonci(proc):
    """Ukončí plán i s jeho potomky (běží ve vlastní skupině procesů): nejdřív slušně, po 10 s natvrdo."""
    for sig in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(proc.pid, sig)
        except OSError:
            break
        try:
            proc.wait(timeout=10)
            break
        except subprocess.TimeoutExpired:
            continue


def spust_plan(cwd, prikaz, limit):
    """Pustí příkaz plánu (bez --zapis) v <cwd> přes shell ve vlastní skupině procesů, stdout průběžně do plan.txt, stderr
    do plan.stderr.txt. Vrací (návratovka, vypršel strop). Po stropu i při signálu plán ukončí: nic nemění."""
    puvodni, proc = zachyt_signaly(), None
    try:
        with open(v_kroku(cwd, "plan.txt"), "wb") as o, open(v_kroku(cwd, "plan.stderr.txt"), "wb") as e:
            proc = subprocess.Popen(prikaz, shell=True, cwd=cwd, stdin=subprocess.DEVNULL, stdout=o, stderr=e,
                                    start_new_session=True)
        return proc.wait(timeout=limit), False
    except OSError as ex:
        raise NejdeSpustit(str(ex))
    except subprocess.TimeoutExpired:
        ukonci(proc)
        return proc.returncode, True
    except Preruseni:
        if proc is not None:
            ukonci(proc)
        chyba(130, "krok přerušen, plán ukončen (nic nezměnil); pusť plán znovu")
    finally:
        vrat_signaly(puvodni)


def zavri_zdedene(ponech):
    """V odděleném procesu zavře zděděné deskriptory od 3 výš kromě vyjmenovaných: zámek kroku a roury volajícího
    nesmí držet proces, který krok přežije."""
    mez = resource.getrlimit(resource.RLIMIT_NOFILE)[0]
    mez = ZDEDENE_FD_STROP if mez == resource.RLIM_INFINITY or mez > ZDEDENE_FD_STROP else mez
    od = 3
    for fd in sorted(ponech):
        os.closerange(od, fd)
        od = fd + 1
    os.closerange(od, max(od, mez))


def ohlas(roura, vada):
    try:
        os.write(roura, str(vada).encode("utf-8", errors="replace")[:2000])
    except OSError:
        pass


def dozor(cwd, prikaz, roura, zivost):
    """Tělo dozorujícího procesu (druhý fork, nikdy se nevrací): pustí nástroj s výstupem rovnou do souborů, zavřením
    roury řekne kroku, že nástroj běží, počká na něj a zapíše jeho návratovku. Drží zámek živosti a předává ho nástroji,
    takže živý je zápis i tehdy, když nástroj zděděné deskriptory zavře, nebo když ho přežijí jeho potomci."""
    try:
        with open(v_kroku(cwd, "zapis.txt"), "wb") as o, open(v_kroku(cwd, "zapis.stderr.txt"), "wb") as e:
            proc = subprocess.Popen(prikaz, shell=True, cwd=cwd, stdin=subprocess.DEVNULL, stdout=o, stderr=e, pass_fds=(zivost,))
    except BaseException as ex:
        ohlas(roura, ex)
        os._exit(1)
    try:
        os.close(roura)
        zapis_json(v_kroku(cwd, "konec-zapisu.json"), {"navratovka": proc.wait(), "kdy": ted()})
    finally:
        os._exit(0)


def prostrednik(cwd, prikaz, zaznam, roura):
    """Tělo prostředníka (první fork, nikdy se nevrací): založí vlastní session a skupinu procesů, vezme zámek živosti,
    zapíše číslo skupiny do záznamu o zápisu (dřív, než nástroj vznikne), pustí dozor a hned skončí; dozor tak osiří
    a jeho rodičem je init. Zámek kroku drží do zápisu záznamu: jiný krok se mezi fork a záznam nevejde."""
    try:
        os.setsid()
        for s in SIGNALY:
            if signal.getsignal(s) is preruseni:
                signal.signal(s, signal.SIG_DFL)
        nic = os.open(os.devnull, os.O_RDWR)
        for fd in (0, 1, 2):
            os.dup2(nic, fd)
        zavri_zdedene({roura} | ({_zamek_kroku} if _zamek_kroku is not None else set()))
        smaz(v_kroku(cwd, "zapis.zije"))
        zivost = os.open(v_kroku(cwd, "zapis.zije"), os.O_RDWR | os.O_CREAT | os.O_EXCL, 0o644)
        fcntl.flock(zivost, fcntl.LOCK_EX)
        zaznam["pgid"] = os.getpid()
        zapis_json(v_kroku(cwd, "beh-zapisu.json"), zaznam)
        if _zamek_kroku is not None:
            os.close(_zamek_kroku)
        if os.fork() == 0:
            dozor(cwd, prikaz, roura, zivost)
    except BaseException as ex:
        ohlas(roura, ex)
        os._exit(1)
    os._exit(0)


def spust_oddelene(cwd, prikaz, zaznam):
    """Pustí nástroj se --zapis tak, aby nebyl potomkem kroku (krok → prostředník → dozor → nástroj; prostředník hned
    skončí). Zabití kroku i s jeho stromem procesů se tak nástroje nedotkne. Vrací, až nástroj běží; NejdeSpustit, když
    se nespustil."""
    sys.stdout.flush()
    sys.stderr.flush()
    cteni, zapis_roury = os.pipe()
    pid = os.fork()
    if pid == 0:
        prostrednik(cwd, prikaz, zaznam, zapis_roury)
    os.close(zapis_roury)
    vada = b""
    try:
        while True:
            kus = os.read(cteni, 4096)
            if not kus:
                break
            vada += kus
    finally:
        os.close(cteni)
    os.waitpid(pid, 0)
    if vada:
        raise NejdeSpustit(vada.decode("utf-8", errors="replace"))


def cekej_na_nastroj(cwd, zaznam, limit):
    """Čeká dotazem na živost skupiny nástroje. True, když skončila; False po stropu čekání (nástroj běží dál)."""
    konec, pauza = time.monotonic() + limit, 0.05
    while zije_nastroj(cwd, zaznam):
        zbyva = konec - time.monotonic()
        if zbyva <= 0:
            return False
        time.sleep(min(pauza, zbyva))
        pauza = min(pauza * 2, 2.0)
    return True


def stdout_nastroje(cwd, jmeno):
    try:
        with open(v_kroku(cwd, jmeno + ".txt"), "rb") as f:
            return f.read().decode("utf-8", errors="replace")
    except OSError:
        return ""


def posledni_radek(text):
    for r in reversed(text.splitlines()):
        if r.strip():
            return r.strip()
    return ""


def pripoj_stderr(cwd, jmeno):
    """Stderr nástroje za jeho stdout v témže souboru (oddělený řádkem „--- stderr ---“); vedlejší soubor zmizí."""
    vedlejsi = v_kroku(cwd, jmeno + ".stderr.txt")
    try:
        with open(vedlejsi, "rb") as f:
            data = f.read()
        if data.strip():
            with open(v_kroku(cwd, jmeno + ".txt"), "ab") as o:
                o.write(b"\n--- stderr ---\n" + data)
    except OSError:
        return
    smaz(vedlejsi)


# ---------- podmínky ----------

def stav_kroku(cwd):
    return nacti_json(v_kroku(cwd, "stav.json"))


def over_cwd(cwd):
    if not os.path.isdir(os.path.join(cwd, "docs")):
        chyba(2, f"{cwd}/docs neexistuje; <cwd> je kořen pracovní složky projektu")


def over_beh(cwd):
    if os.path.exists(os.path.join(cwd, "docs", ".orchestrator-run")):
        chyba(2, "docs/.orchestrator-run existuje: v této složce ještě neskončil běh. Povýšení jde až po úklidu běhu "
                 "(závěrečná zpráva, úklid markeru); nic se nepouští")


def over_stejny_commit(cwd, st):
    vetev, commit = vetev_a_commit(cwd)
    if vetev != st.get("vetev") or commit != st.get("commit"):
        chyba(2, f"větev se od plánu změnila, pusť plán znovu (plán: {st.get('vetev')} {str(st.get('commit'))[:8]}, "
                 f"teď: {vetev} {commit[:8]}); nic se nepouští")


def jiny_krok(cwd, kdo):
    """Zámek kroku drží jiný krok: kód 2 s tím, co běží."""
    zaznam = zaznam_zapisu(cwd)
    if zaznam is not None and not (stav_kroku(cwd) or {}).get("vysledek"):
        chyba(2, f"{kdo}: zápis povýšení už běží (od {zaznam.get('od')}) a jiný krok na něj čeká; podruhé se nepouští. Výstup "
                 f"průběžně v {od_korene('zapis.txt')}, stav ukáže `povyseni.py stav <cwd>`")
    chyba(2, f"{kdo}: jiný krok povýšení (plán, otázka nebo vyhodnocení zápisu) nad touto složkou právě běží; počkej na jeho konec")


# ---------- příkazy ----------

def prekazka_srovnani(cwd):
    """(druh, věta), proč větev není srovnaná s hlavní, nebo None (scripts/srovnani.py)."""
    spec = importlib.util.spec_from_file_location("srovnani_pro_povyseni", os.path.join(os.path.dirname(os.path.abspath(__file__)), "srovnani.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m.prekazka(cwd, i_neoverene=True)


def rada_srovnani(druh):
    return ("Povýšit půjde, až hlavní větev nebude napřed: potom spusť plán znovu, větev případně nejdřív srovná `/dev-pipeline:orchestrate "
            "srovnani`." if druh in ("ceka", "zastaveno") else
            "Větev srovná a znovu vyzkouší na slotu `/dev-pipeline:orchestrate srovnani` v téže složce. Pak přijde nový plán a nová otázka na svolení.")


def stav_srovnani(cwd, druh):
    if druh == "zastaveno":
        return ["stav", cwd, "zastaveno", "--duvod", "vada"]
    return ["stav", cwd, "zastaveno", "--duvod", "jine", "--poznamka",
            "čeká na hlavní větev" if druh == "ceka" else "čeká na srovnání s hlavní větví"]


def ohlas_srovnani(cwd, vetev, druh, veta, uvod=""):
    """Kód 10: hlášení a stav pro čtenáře mimo session; výsledek řekne i to, co se zapsat nepovedlo."""
    print(f"srovnani: {druh} · {vetev}: {veta}")
    text = f"Povýšení větve {vetev} čeká: {veta}. {uvod}{rada_srovnani(druh)}\n"
    for args, vstup in ((["hlaseni", cwd, "--druh", "zastaveni"], text), (stav_srovnani(cwd, druh), None)):
        kod, out, err = dalkove(args, vstup=vstup)
        print(out.strip() if kod == 0 else f"pozor: {args[0]} se nepovedl zapsat ({duvod_dalkove(kod, out, err)})")
    return 10


def plan(cwd, argv):
    opt = volby(argv, jednou=("--prikaz", "--zprava-text", "--zprava-soubor", "--slot"))
    prikaz = (opt.get("--prikaz") or "").strip()
    if not prikaz:
        chyba(2, "plan: chybí --prikaz '<příkaz povýšení>' (příkaz nástroje projektu z jeho CLAUDE.md, bez --slot, --zprava a --zapis)")
    over_prikaz(prikaz, "plan")
    if ("--zprava-text" in opt) == ("--zprava-soubor" in opt):
        chyba(2, "plan: zpráva sloučení jde právě jedním z --zprava-text T a --zprava-soubor F")
    if "--zprava-soubor" in opt:
        try:
            with open(opt["--zprava-soubor"], encoding="utf-8") as f:
                zprava = f.read()
        except (OSError, ValueError) as e:
            chyba(2, f"plan: --zprava-soubor nejde přečíst ({e})")
    else:
        zprava = opt["--zprava-text"]
    if not zprava.strip():
        chyba(2, "plan: zpráva sloučení je prázdná")
    over_cwd(cwd)
    over_beh(cwd)
    slot = (opt.get("--slot") or "").strip()
    if "--slot" in opt and not slot:
        chyba(2, "plan: --slot je prázdný")
    # Zámek kroku dřív, než plán sáhne na soubory kroku: souběžný zápis ani druhý plán se s ním nepřekryje.
    os.makedirs(os.path.join(cwd, *SLOZKA), exist_ok=True)
    if not zamkni_krok(cwd):
        jiny_krok(cwd, "plan")
    # Rozdělaný zápis (spuštěný a bez zapsaného výsledku) nový plán nepřepíše: běžící se nechá doběhnout, skončený vyhodnotit.
    zaznam = zaznam_zapisu(cwd)
    if zaznam is not None and not (stav_kroku(cwd) or {}).get("vysledek"):
        if zije_nastroj(cwd, zaznam):
            chyba(2, f"plan: zápis povýšení právě běží (od {zaznam.get('od')}); nový plán až po jeho konci a vyhodnocení "
                     "(`povyseni.py zapis <cwd>` na něj počká)")
        if os.path.exists(v_kroku(cwd, "zapis.txt")):
            chyba(2, "plan: předchozí zápis povýšení skončil bez vyhodnocení; nejdřív `povyseni.py zapis <cwd>` (nic nepouští, "
                     "jen vyhodnotí jeho výstup), pak nový plán")
    vetev, commit = vetev_a_commit(cwd)
    if not slot:
        drzeny = nacti_json(os.path.join(cwd, "docs", ".dalkove", "slot.json")) or {}
        if not str(drzeny.get("slot") or "").strip():
            chyba(2, "plan: slot není znám: docs/.dalkove/slot.json chybí nebo nenese slot; dej --slot <jméno slotu>")
        if drzeny.get("vetev") != vetev:
            chyba(2, f"plan: slot {drzeny.get('slot')} v docs/.dalkove/slot.json drží větev {drzeny.get('vetev')}, ne aktuální "
                     f"{vetev}; přepni na větev, kterou slot vyzkoušel, nebo dej --slot <jméno slotu>")
        slot = str(drzeny["slot"]).strip()
    prekazka = prekazka_srovnani(cwd)
    if prekazka:
        return ohlas_srovnani(cwd, vetev, *prekazka)
    # Spuštěný plán ruší předchozí plán i s jeho otázkou: svolení k dřívějšímu plánu se na nový nepřenáší.
    for jmeno in ("stav.json", "beh-zapisu.json", "zapis.stderr.txt", "konec-zapisu.json", "zapis.zije"):
        smaz(v_kroku(cwd, jmeno))
    # Výstup minulého zápisu nesmí zůstat pod jménem, ze kterého se vyhodnocuje zápis nového plánu.
    if os.path.exists(v_kroku(cwd, "zapis.txt")):
        os.replace(v_kroku(cwd, "zapis.txt"), v_kroku(cwd, "zapis-predchozi.txt"))
    with open(v_kroku(cwd, "zprava.txt"), "w", encoding="utf-8") as f:
        f.write(zprava.rstrip("\n") + "\n")
    limit = strop("DEV_PIPELINE_POVYSENI_STROP_PLAN", STROP_PLAN)
    try:
        kod, vyprsel = spust_plan(cwd, f"{prikaz} --slot {shlex.quote(slot)} --zprava {shlex.quote(v_kroku(cwd, 'zprava.txt'))}", limit)
    except NejdeSpustit as e:
        chyba(2, f"plan: nástroj nejde spustit ({e})")
    vystup = stdout_nastroje(cwd, "plan")
    radek = posledni_radek(vystup)
    pripoj_stderr(cwd, "plan")
    m = RADEK_NASTROJE.match(radek)
    if vyprsel or not m or m.group(1) != "plan":
        if vyprsel:
            radek = f"nástroj nedoběhl do stropu {trvani(limit)} a krok ho ukončil" + (f" (poslední řádek: {radek})" if radek else "")
        print(f"plán neprošel: {radek or '(výstup nástroje je prázdný)'}")
        print(f"výstup: {od_korene('plan.txt')} (návratovka nástroje {kod})")
        if not git_ignoruje(cwd, od_korene("zprava.txt")):
            print("pozor: docs/.dalkove/ git neignoruje, brána nástroje proto vidí soubory kroku jako špinavý strom; složku do "
                  "výjimek gitu přidává registrace session (prompt povýšení, `dalkove.py registruj`)")
        return 5
    konec = vystup.rstrip("\n")
    if len(konec) > VYSTUP_V_HLASENI:
        konec = konec[-VYSTUP_V_HLASENI:]
        konec = "…\n" + konec[konec.find("\n") + 1:]
    text = (f"Plán povýšení na produkci: větev `{vetev}` (commit `{commit[:8]}`), slot `{slot}`.\n\n{radek}\n\n"
            "```\n" + konec.replace("```", "'''") + "\n```\n")
    hk, hout, herr = dalkove(["hlaseni", cwd, "--druh", "povyseni-plan", "--soubor", f"{od_korene('plan.txt')}|výstup plánu povýšení"],
                             vstup=text)
    hlaseni = cislo(hout, "hlášení") if hk == 0 else None
    if not hlaseni:
        print(f"plán: {radek}")
        chyba(3, f"plán prošel, ale hlášení plánu se nezapsalo (dalkove.py hlaseni, {duvod_dalkove(hk, hout, herr)}); stav kroku "
                 "nevznikl, po nápravě pusť plán znovu")
    zapis_json(v_kroku(cwd, "stav.json"), {
        "verze": VERZE, "slot": slot, "vetev": vetev, "commit": commit, "prikaz": prikaz, "zprava": od_korene("zprava.txt"),
        "plan_radek": radek, "hlaseni": hlaseni, "otazka": None, "vysledek": None, "kdy": ted()})
    print(f"plán: {radek}")
    print(f"hlášení {hlaseni}")
    return 0


def otazka(cwd, argv):
    udeluje = [u.strip() for u in volby(argv, vickrat=("--udeluje",))["--udeluje"]]
    if not udeluje or not all(udeluje):
        chyba(2, "otazka: chybí --udeluje T (aspoň jednou, neprázdné): výčet toho, co svolení uděluje (sloučení do main, "
                 "nasazení vyjmenovaných aplikací na produkci, zkušební poptávky na produkci, push)")
    over_cwd(cwd)
    if not stav_kroku(cwd):
        chyba(2, "otazka: chybí úspěšný plán; nejdřív `povyseni.py plan <cwd> --prikaz … --zprava-text …`")
    if not zamkni_krok(cwd):
        jiny_krok(cwd, "otazka")
    st = stav_kroku(cwd)
    if not st or not st.get("plan_radek"):
        chyba(2, "otazka: chybí úspěšný plán; nejdřív `povyseni.py plan <cwd> --prikaz … --zprava-text …`")
    if st.get("vysledek") or zaznam_zapisu(cwd) is not None:
        chyba(2, f"otazka: zápis povýšení už byl spuštěn (výsledek: {st.get('vysledek') or 'zatím nezapsán'}); nové svolení je nový plán")
    if st.get("otazka"):
        chyba(2, f"otazka: otázka svolení k tomuto plánu už je zapsaná: {st['otazka']}; čeká se na odpověď. Jiný výčet nebo "
                 "nové svolení je nový plán")
    over_stejny_commit(cwd, st)
    text = (f"Svolení k povýšení na produkci: větev `{st['vetev']}` (commit `{str(st['commit'])[:8]}`) ze slotu `{st['slot']}`.\n\n"
            f"Plán povýšení (hlášení {st['hlaseni']}):\n\n```\n{st['plan_radek']}\n```\n\n"
            "Svolením uděluješ:\n" + "".join(f"- {u}\n" for u in udeluje)
            + "\nSvolení platí jen pro tento plán a tento commit; změní-li se větev, plán i otázka se pouštějí znovu.\n")
    kod, out, err = dalkove(["otazka", cwd, "--druh", "povoleni"] + [x for u in udeluje for x in ("--udeluje", u)], vstup=text)
    n = cislo(out, "otázka") if kod == 0 else None
    if not n:
        chyba(3, f"otázka svolení se nezapsala (dalkove.py otazka, {duvod_dalkove(kod, out, err)})")
    st.update({"otazka": n, "udeluje": udeluje})
    zapis_json(v_kroku(cwd, "stav.json"), st)
    print(f"otázka {n}")
    return 0


def over_svoleni(cwd, st):
    """Svolení platí jen jako přijatá odpověď s oprávněním produkce a klíčem ano na otázku tohoto plánu; cokoli jiného
    končí kódem 2."""
    n = str(st["otazka"])
    # Číslo otázky smí po úklidu složky patřit jiné otázce: svolení se váže na otázku s výčtem tohoto plánu.
    q = nacti_json(os.path.join(cwd, "docs", ".dalkove", "otazky", n + ".json")) or {}
    vycet = (q.get("povoleni") or {}).get("udeluje") if isinstance(q.get("povoleni"), dict) else None
    bez_mezer = lambda xs: [" ".join(str(x).split()) for x in xs] if isinstance(xs, list) else None
    if q.get("druh") != "povoleni" or bez_mezer(vycet) is None or bez_mezer(vycet) != bez_mezer(st.get("udeluje")):
        chyba(2, f"zapis: otázka {n} ve složce není otázka svolení tohoto plánu (jiný druh nebo výčet); pusť plán a otázku "
                 "znovu, nic se nepouští")
    kod, out, err = dalkove(["odpoved", cwd, n, "--json"])
    try:
        o = json.loads(out)
    except ValueError:
        o = None
    if not isinstance(o, dict) or "vysledek" not in o:
        chyba(3, f"odpověď na otázku {n} nejde přečíst (dalkove.py odpoved, {duvod_dalkove(kod, out, err)}); nic se nepouští")
    vysledek = o.get("vysledek")
    if vysledek == "chybi":
        chyba(2, f"zapis: odpověď na otázku {n} ještě není; čeká se na svolení majitele, nic se nepouští")
    if vysledek not in PRIJATE:
        chyba(2, f"zapis: odpověď na otázku {n} nepřijata ({vysledek}: {o.get('duvod') or 'bez důvodu'}); čeká se na platnou "
                 "odpověď s oprávněním produkce, nic se nepouští")
    if o.get("druh") not in (None, "povoleni"):
        chyba(2, f"zapis: otázka {n} není svolení (druh {o.get('druh')}); pusť plán a otázku znovu, nic se nepouští")
    if o.get("opravneni") != "produkce":
        chyba(2, f"zapis: odpověď na otázku {n} nemá oprávnění produkce (autor {o.get('autor')}, oprávnění {o.get('opravneni')}); "
                 "nic se nepouští")
    if o.get("klic") != "ano":
        chyba(2, f"zapis: svolení neuděleno (odpověď na otázku {n}: klíč {json.dumps(o.get('klic'), ensure_ascii=False)}, autor "
                 f"{o.get('autor')}); nic se nepouští. Nové svolení je nový plán a nová otázka")
    return o


def vyhodnot(cwd, st, dodatecne=False):
    """Výsledek zápisu z posledního řádku stdout nástroje: kroky podle výsledku, stav kroku, stdout; vrací kód výsledku."""
    vystup = stdout_nastroje(cwd, "zapis")
    radek = posledni_radek(vystup)
    m = RADEK_NASTROJE.match(radek)
    slovo = m.group(1) if m else None
    if slovo == "hotovo":
        vysledek = "hotovo-push-selhal" if "push selhal" in radek.lower() else "hotovo"
    else:
        vysledek = slovo if slovo in ("castecne", "zastaveno") else "neznamy"
    navratovka = (nacti_json(v_kroku(cwd, "konec-zapisu.json")) or {}).get("navratovka")
    slot, pozor, hlaseni, prekazka = st.get("slot"), [], None, None

    def volej(args, co, vstup=None):
        kod, out, err = dalkove(args, vstup=vstup)
        if kod != 0:
            pozor.append(f"{co} se nepovedlo (dalkove.py {args[0]}, {duvod_dalkove(kod, out, err)})")
        return out if kod == 0 else ""

    if vysledek in ("hotovo", "hotovo-push-selhal"):
        volej(["slot", "pust", cwd], "puštění záznamu o drženém slotu")
        if vysledek == "hotovo-push-selhal":
            volej(["poznac", cwd, "--vyhrada", "push-selhal"], "zápis výhrady push-selhal do stavu")
    else:
        text = f"Povýšení slotu `{slot}` na produkci (větev `{st.get('vetev')}`) skončilo: {LIDSKY[vysledek]}.\n\n"
        text += f"```\n{radek or '(výstup nástroje je prázdný)'}\n```\n\n{POKYNY}\n"
        text += (f"\nNávratovka nástroje: {navratovka}.\n" if isinstance(navratovka, int) else
                 "\nZáznam o konci nástroje chybí: jeho proces nejspíš někdo ukončil zvenčí (zabitý proces, restart stroje).\n")
        # Na hlavní větev smí něco přibýt i mezi kontrolou v zapis a bránou nástroje: ta drží, ale důvod řekne jen svými slovy.
        # Po sloučení už o srovnání nejde, i kdyby na hlavní větev přibylo cokoli.
        if vysledek == "zastaveno" and git(cwd, "rev-list", "-n", "1", str(st.get("commit")), "^refs/heads/main"):
            prekazka = prekazka_srovnani(cwd)
        if prekazka:
            text += f"\nNic se nesloučilo a větev není srovnaná s hlavní: {prekazka[1]}. {rada_srovnani(prekazka[0])}\n"
        if dodatecne:
            text += "\nVýsledek je vyhodnocen dodatečně z výstupu nástroje: krok, který zápis spustil, na jeho konec nedočkal.\n"
        hlaseni = cislo(volej(["hlaseni", cwd, "--druh", "zastaveni", "--soubor", f"{od_korene('zapis.txt')}|výstup povýšení"],
                              "hlášení o zastavení", vstup=text), "hlášení")
        volej(stav_srovnani(cwd, prekazka[0]) if prekazka else ["stav", cwd, "zastaveno", "--duvod", "vada"], "zápis stavu zastaveno")
    st.update({"vysledek": vysledek, "radek": radek, "navratovka": navratovka if isinstance(navratovka, int) else None,
               "kdy_zapisu": ted()})
    if vysledek in ("hotovo", "hotovo-push-selhal"):
        st["uvolnit"] = slot
    if hlaseni:
        st["hlaseni_zapisu"] = hlaseni
    zapis_json(v_kroku(cwd, "stav.json"), st)
    pripoj_stderr(cwd, "zapis")
    print(f"výsledek: {vysledek}")
    print(f"řádek: {radek or '(výstup nástroje je prázdný)'}")
    if prekazka:
        print(f"srovnani: {prekazka[0]} · {st.get('vetev')}: {prekazka[1]}")
    uvolneni = [r.strip() for r in vystup.splitlines() if r.strip().startswith("uvolneni slotu:")]
    if uvolneni and "uvolnit" in st:
        print(uvolneni[-1])
    if hlaseni:
        print(f"hlášení {hlaseni}")
    if vysledek == "hotovo-push-selhal":
        pozor.insert(0, "produkce je nasazená, push větve main selhal; pokyn z řádku je pro majitele, krok povýšení ho sám neprovádí")
    elif vysledek != "hotovo":
        pozor.insert(0, POKYNY[0].lower() + POKYNY[1:].rstrip("."))
    if dodatecne:
        pozor.append("výsledek vyhodnocen dodatečně z výstupu nástroje (zápis spustil dřívější krok); nic se nepouštělo")
    for p in pozor:
        print(f"pozor: {p}")
    return KODY[vysledek]


def bezi_dal(cwd, limit):
    """Strop čekání vypršel a nástroj se --zapis běží dál: krok ho neukončuje a nic nezapisuje, jen to řekne."""
    radek = posledni_radek(stdout_nastroje(cwd, "zapis"))
    print("výsledek: bezi")
    print(f"řádek: {radek or '(nástroj zatím nic nevypsal)'}")
    print(f"pozor: nástroj se --zapis běží déle než strop čekání ({trvani(limit)}) a běží dál; krok ho neukončil a výsledek "
          "nezapsal. Další `povyseni.py zapis <cwd>` nic nepouští: počká na jeho konec a výsledek vyhodnotí")
    return KOD_BEZI


def dockej(cwd, st, limit, dodatecne):
    """Počká na běžící nástroj a vyhodnotí ho; po stropu čekání kód 6, při signálu kód 130. Nástroj se neukončuje nikdy."""
    puvodni = zachyt_signaly()
    try:
        skoncil = cekej_na_nastroj(cwd, zaznam_zapisu(cwd) or {}, limit)
    except Preruseni:
        chyba(130, f"krok přerušen; nástroj povýšení běží dál (krok ho neukončuje), výstup průběžně v {od_korene('zapis.txt')}. "
                   "Další `povyseni.py zapis <cwd>` nic nepouští: počká na jeho konec a výsledek vyhodnotí")
    finally:
        vrat_signaly(puvodni)
    if not skoncil:
        return bezi_dal(cwd, limit)
    if not dodatecne and not os.path.exists(v_kroku(cwd, "zapis.txt")):
        # Soubor výstupu zakládá dozor těsně před nástrojem: bez něj nástroj nevznikl (dozor skončil dřív).
        smaz(v_kroku(cwd, "beh-zapisu.json"))
        chyba(2, "zapis: nástroj se nespustil (oddělený proces skončil dřív, než ho pustil); nic se nezměnilo, zápis jde pustit znovu")
    return vyhodnot(cwd, st, dodatecne=dodatecne)


def zapis(cwd, argv):
    volby(argv)
    over_cwd(cwd)
    if not stav_kroku(cwd):
        chyba(2, "zapis: chybí úspěšný plán; nejdřív `povyseni.py plan`, pak `povyseni.py otazka` a svolení majitele. Nic se nepouští")
    if not zamkni_krok(cwd):
        jiny_krok(cwd, "zapis")
    st = stav_kroku(cwd)
    if not st or not st.get("plan_radek"):
        chyba(2, "zapis: chybí úspěšný plán; nejdřív `povyseni.py plan`, pak `povyseni.py otazka` a svolení majitele. Nic se nepouští")
    if st.get("vysledek"):
        chyba(2, f"zapis: povýšení už proběhlo: {st['vysledek']} (řádek: {st.get('radek')}); nic se nepouští. Další pokus je nový plán")
    limit = strop("DEV_PIPELINE_POVYSENI_STROP_ZAPIS", STROP_ZAPIS)
    zaznam = zaznam_zapisu(cwd)
    if zaznam is not None:
        # Zápis už jednou spuštěný se podruhé nepouští: běžící se dočká, skončený vyhodnotí.
        if zije_nastroj(cwd, zaznam):
            return dockej(cwd, st, limit, dodatecne=True)
        if os.path.exists(v_kroku(cwd, "zapis.txt")):
            return vyhodnot(cwd, st, dodatecne=True)
        # Soubor výstupu zakládá dozor těsně před nástrojem: záznam bez výstupu a bez živé skupiny je krok, který skončil
        # dřív, než nástroj vznikl. Nic neběželo, zápis se pouští jako poprvé (se všemi podmínkami).
        smaz(v_kroku(cwd, "beh-zapisu.json"))
    if not st.get("otazka"):
        chyba(2, "zapis: plán nemá otázku svolení; nejdřív `povyseni.py otazka <cwd> --udeluje …` a odpověď majitele. Nic se nepouští")
    over_beh(cwd)
    over_stejny_commit(cwd, st)
    over_prikaz(str(st.get("prikaz") or ""), "zapis (příkaz uložený plánem; pusť plán znovu)")
    over_svoleni(cwd, st)
    # Svolení mohlo přijít hodiny po plánu: co mezitím přibylo na hlavní větev, by nástroj odmítl až po spuštění, a jen svými slovy.
    prekazka = prekazka_srovnani(cwd)
    if prekazka:
        return ohlas_srovnani(cwd, st["vetev"], *prekazka, uvod="Svolení se nepoužilo, na produkci se nic nezměnilo. ")
    # Záznam o spuštění vzniká výlučným založením souboru před nástrojem: zápis, o kterém se rozhodlo, se podruhé
    # nepustí, ani když krok vzápětí skončí. Číslo skupiny procesů do něj zapíše prostředník, než nástroj vznikne.
    zaznam = {"verze": VERZE, "pgid": None, "od": ted()}
    try:
        with os.fdopen(os.open(v_kroku(cwd, "beh-zapisu.json"), os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o644), "w", encoding="utf-8") as f:
            json.dump(zaznam, f)
    except FileExistsError:
        chyba(2, "zapis: zápis povýšení právě spustil jiný krok; podruhé se nepouští")
    prikaz = f"{st['prikaz']} --slot {shlex.quote(str(st['slot']))} --zprava {shlex.quote(v_kroku(cwd, 'zprava.txt'))} --zapis"
    puvodni = zachyt_signaly()
    try:
        spust_oddelene(cwd, prikaz, zaznam)
    except NejdeSpustit as e:
        smaz(v_kroku(cwd, "beh-zapisu.json"))
        chyba(2, f"zapis: nástroj nejde spustit ({e}); nic se nezměnilo")
    except Preruseni:
        chyba(130, "krok přerušen při spouštění nástroje povýšení; jestli nástroj běží, řekne `povyseni.py stav <cwd>`. Další "
                   "`povyseni.py zapis <cwd>` ho podruhé nepustí: běžící dočká a vyhodnotí")
    finally:
        vrat_signaly(puvodni)
    return dockej(cwd, st, limit, dodatecne=False)


def stav(cwd, argv):
    volby(argv)
    over_cwd(cwd)
    st = stav_kroku(cwd)
    if not st:
        print(f"povýšení: žádný plán ({od_korene('stav.json')} neexistuje); začni `povyseni.py plan`")
        return 0
    print(f"povýšení: slot {st.get('slot')} · větev {st.get('vetev')} · commit {str(st.get('commit'))[:8]}")
    print(f"příkaz: {st.get('prikaz')}")
    print(f"plán: {st.get('plan_radek')} ({st.get('kdy')}, hlášení {st.get('hlaseni')}, výstup {od_korene('plan.txt')})")
    if st.get("otazka"):
        print(f"otázka svolení: {st['otazka']} (uděluje: {'; '.join(st.get('udeluje') or [])})")
    else:
        print("otázka svolení: zatím nezapsaná (`povyseni.py otazka <cwd> --udeluje …`)")
    zaznam = zaznam_zapisu(cwd)
    if st.get("vysledek"):
        print(f"zápis: výsledek {st['vysledek']} ({st.get('kdy_zapisu')}, výstup {od_korene('zapis.txt')}"
              + (f", návratovka nástroje {st['navratovka']}" if st.get("navratovka") is not None else "")
              + (f", hlášení {st['hlaseni_zapisu']}" if st.get("hlaseni_zapisu") else "") + ")")
        print(f"řádek: {st.get('radek') or '(výstup nástroje je prázdný)'}")
        if st.get("uvolnit"):
            print(f"uvolnit slot: {st['uvolnit']} (až na pokyn majitele; krok povýšení slot projektu sám neuvolňuje)")
    elif zaznam is not None and zije_nastroj(cwd, zaznam):
        print(f"zápis: běží od {zaznam.get('od')} (skupina procesů {zaznam.get('pgid')}), výstup průběžně v {od_korene('zapis.txt')}; "
              "na výsledek počká `povyseni.py zapis <cwd>`")
    elif zaznam is not None and os.path.exists(v_kroku(cwd, "zapis.txt")):
        print(f"zápis: spuštěn {zaznam.get('od')}, skončil bez vyhodnocení; `povyseni.py zapis <cwd>` jen vyhodnotí výstup")
    elif st.get("otazka"):
        print("zápis: neproběhl; po svolení majitele (oprávnění produkce, klíč ano) `povyseni.py zapis <cwd>`")
    else:
        print("zápis: neproběhl")
    return 0


PRIKAZY = {"plan": plan, "otazka": otazka, "zapis": zapis, "stav": stav}


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0
    if argv[0] not in PRIKAZY or len(argv) < 2 or argv[1].startswith("--"):
        chyba(2, "použití: povyseni.py plan|otazka|zapis|stav <cwd> … (viz povyseni.py --help)")
    return PRIKAZY[argv[0]](os.path.abspath(argv[1]), argv[2:])


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
