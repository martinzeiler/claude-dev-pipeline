#!/usr/bin/env python3
"""Měření cesty běhu (lehká, nebo plná): orchestrátor cestu neodhaduje, změří ji tímto skriptem.

Cestu navrhne vize (řádek `**Cesta běhu:**` v Provozních poznámkách) a setup ji zapíše do docs/handoff.md jako řádek
`cesta: lehká | plná` pod `stav běhu:`. Orchestrátor ji přeměří po schválení PRD a po stavbě a smí jen přejít z lehké na
plnou (skills/orchestrate/CESTA.md).

Použití:
  cesta-behu.py vize <vize.md>
  cesta-behu.py prd  <cwd> <NN> --prd-run <runId>          (záložní cesta: --prd-vysledek <soubor .output>)
  cesta-behu.py diff <cwd> [--base <větev>]

Výstup: jeden řádek na stdout `cesta: lehká · <důvody>` nebo `cesta: plná · <důvody>`, důvody oddělené „ · “. U plné
jsou to podmínky, které neplatí, a za nimi nezjištěné a neuplatněné; u lehké všechno, co se změřilo. Návratové kódy:
0 lehká drží · 10 plná · 2 chyba vstupu (hláška `cesta-behu: …` na stderr, stdout prázdný).

Režimy:
  vize   řádek Cesta běhu (vize bez řádku je plná), počet řádků plánu (lehká má jeden) a odhad řádku plánu proti
         PRAH_VIZE_RADKU. Handoff ani seznam kritických cest nečte.
  prd    z výsledku bloku PRD (soubor běhu Workflow podle --prd-run, stejné čtení jako args-bloku.py): `casti_pocet` 0,
         `odhad_radku` do PRAH_PRD_RADKU, `migrace` false, `lesen` false, `rozdelit_navrh` prázdné a `stavba.soubory_rezu`
         mimo seznam kritických cest. Základní pole musí výsledek nést, jinak je to chyba vstupu (kód 2, hláška jmenuje, co
         chybí): počet částí (`casti_pocet`, jinak seznam `stavba.casti`) a klíč `odhad_radku`. Soubor jen s objektem
         stavba (má `prd_path` a seznam `casti`; tvar, který bere i args-bloku.py) se čte z toho, co nese: části a soubory
         z něj, `odhad_radku` v něm není a vede se jako nezjištěný. Ostatní pole, která výsledek nenese (`migrace`, `lesen`,
         `rozdelit_navrh`, `stavba.soubory_rezu`, prázdné `odhad_radku`), vypíše jako „nezjištěno“ a cestu kvůli nim
         nemění (rozhodne měření diff po stavbě).
  diff   `git diff --numstat --no-renames <merge-base HEAD base>..HEAD`: součet přidaných a odebraných řádků bez docs/
         a lock souborů do PRAH_DIFF_RADKU (přesun souboru se počítá dvakrát, jako v odhadu architekta), žádný změněný
         soubor není migrace (komponenta cesty `migrations` nebo přípona `.sql`, pravidlo `je_migrace` z odkazy-archivu.py)
         a žádný neleží na kritické cestě. `base` z --base, jinak z pole `base` v docs/.run-args.json, jinak `main`.
         Počítá jen commitnuté změny.

Handoff (režimy prd a diff): řádek `cesta: plná …` vrací 10 bez měření (zpět na lehkou se nepřechází), handoff bez
řádku `cesta:` je plná cesta a vrací taky 10; `cesta: údržba` je chyba vstupu (údržbový běh cestu neměří). Bez
docs/handoff.md (měření mimo běh) skript měří.

Seznam kritických cest: cestu k němu od kořene projektu nese pole `kriticke_cesty_seznam` v docs/.run-args.json. Soubor
je JSON pole položek `{"nazev": "…", "soubory": ["glob", …]}`; jiná pole položky se nečtou a položka bez `soubory` se
přeskočí. Glob je cesta od kořene projektu: `*` a `?` lomítko nepřekročí, `**` ano, hranaté závorky jsou obyčejné znaky
(`app/[slug]/page.tsx`); glob, který vyhoví adresáři, platí i pro všechno pod ním. Když projekt seznam nemá, řádek nese
důvod `kritické cesty: projekt seznam nemá, podmínka se neuplatní`. Seznam, který jmenovaný je a nejde přečíst nebo nemá
tento tvar, je chyba vstupu.
"""
import importlib.util
import json
import os
import re
import subprocess
import sys

# Prahy lehké cesty (rozhodnuto 17. 12. 2026): nad prahem je cesta plná.
PRAH_VIZE_RADKU = 1000    # odhad řádku plánu ve vizi
PRAH_PRD_RADKU = 2000     # odhad_radku architekta PRD u řezu bez částí
PRAH_DIFF_RADKU = 2500    # skutečný diff řezu bez docs/ a lock souborů

LEHKA, PLNA, CHYBA = 0, 10, 2
BEZ_SEZNAMU = "kritické cesty: projekt seznam nemá, podmínka se neuplatní"
LOCK_SOUBORY = {"package-lock.json", "npm-shrinkwrap.json", "pnpm-lock.yaml", "yarn.lock", "bun.lock", "bun.lockb",
                "cargo.lock", "poetry.lock", "uv.lock", "pipfile.lock", "gemfile.lock", "composer.lock", "go.sum",
                "flake.lock"}
MAX_VYPIS = 3


class Vstup(Exception):
    """Chyba vstupu: hláška na stderr a kód 2."""


def modul(soubor):
    """Sousední skript jako modul (jméno s pomlčkou nejde importovat příkazem import)."""
    cesta = os.path.join(os.path.dirname(os.path.abspath(__file__)), soubor)
    spec = importlib.util.spec_from_file_location(soubor.replace("-", "_").replace(".py", "") + "_pro_cestu", cesta)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def args_bloku():
    """args-bloku.py: čtení výsledku bloku PRD, markeru, handoffu a docs/.run-args.json; jeho chyba() je tu chyba vstupu."""
    ab = modul("args-bloku.py")

    def chyba(kod, text):
        raise Vstup(text)
    ab.chyba = chyba
    return ab


def cislo(n):
    return f"{n:,}".replace(",", " ")


def vypis(kusy):
    kusy = list(kusy)
    return ", ".join(kusy[:MAX_VYPIS]) + (f" a {len(kusy) - MAX_VYPIS} dalších" if len(kusy) > MAX_VYPIS else "")


# ---------- kritické cesty ----------

def od_korene(cesta):
    """Cesta nebo glob bez úvodního ./ a bez lomítek na krajích."""
    g = cesta.strip()
    while g.startswith("./"):
        g = g[2:]
    return g.strip("/")


def glob_regex(glob):
    """Glob od kořene projektu jako regulární výraz: * a ? lomítko nepřekročí, ** ano; shoda s adresářem platí i pod ním."""
    g = od_korene(glob)
    out, i = [], 0
    while i < len(g):
        if g.startswith("**/", i):
            out.append("(?:.*/)?")
            i += 3
        elif g.startswith("**", i):
            out.append(".*")
            i += 2
        elif g[i] == "*":
            out.append("[^/]*")
            i += 1
        elif g[i] == "?":
            out.append("[^/]")
            i += 1
        else:
            out.append(re.escape(g[i]))
            i += 1
    return re.compile("^" + "".join(out) + "(?:/.*)?$")


def pevny_zacatek(glob):
    """Část globu před první hvězdičkou nebo otazníkem (adresář, pod kterým kritická cesta leží)."""
    return re.split(r"[*?]", od_korene(glob), 1)[0]


def kriticke_cesty(ab, cwd):
    """[(název, [(glob, regex)])] ze seznamu kritických cest projektu; None, když projekt seznam nemá."""
    rel = ab.run_args(cwd).get("kriticke_cesty_seznam")
    if not rel:
        return None
    if not isinstance(rel, str):
        raise Vstup("kriticke_cesty_seznam v docs/.run-args.json musí být cesta k souboru (řetězec)")
    cesta = rel if os.path.isabs(rel) else os.path.join(cwd, rel)
    try:
        with open(cesta, encoding="utf-8") as f:
            data = json.load(f)
    except OSError as e:
        raise Vstup(f"seznam kritických cest {rel} nejde přečíst ({e}); cestu nese kriticke_cesty_seznam v docs/.run-args.json")
    except ValueError as e:
        raise Vstup(f"seznam kritických cest {rel} není validní JSON ({e})")
    if not isinstance(data, list):
        raise Vstup(f"seznam kritických cest {rel} musí být JSON pole položek {{nazev, soubory: [globy]}}")
    out = []
    for i, p in enumerate(data):
        if not isinstance(p, dict):
            raise Vstup(f"seznam kritických cest {rel}: položka {i} není objekt {{nazev, soubory: [globy]}}")
        soubory = p.get("soubory")
        if soubory is None or soubory == []:
            continue
        if not (isinstance(soubory, list) and all(isinstance(g, str) and g.strip() for g in soubory)):
            raise Vstup(f"seznam kritických cest {rel}: položka {i} má soubory v jiném tvaru než seznam globů")
        out.append((str(p.get("nazev") or f"položka {i}").strip(), [(g, glob_regex(g)) for g in soubory]))
    return out


def zasahy(seznam, soubory, i_adresare=False):
    """[„název: soubor“] pro soubory na kritické cestě. i_adresare: soubor smí být adresář nebo vzor z PRD („apps/api/src/“),
    zásah je i kritická cesta, která pod ním leží."""
    out = []
    for s in soubory:
        for nazev, globy in seznam:
            hit = any(rx.match(s) for _, rx in globy)
            if not hit and i_adresare:
                adresar = re.split(r"[*?]", s, 1)[0].rstrip("/")
                hit = bool(adresar) and (s.endswith("/") or "*" in s) and any(
                    (pevny_zacatek(g) + "/").startswith(adresar + "/") for g, _ in globy)
            if hit:
                out.append(f"{nazev}: {s}")
                break
    return out


def duvod_kritickych(seznam, hity, pocet, co):
    if seznam is None:
        return None, BEZ_SEZNAMU
    if hity:
        return False, f"zásah do kritické cesty ({vypis(hity)})"
    return True, f"kritické cesty: {co} mimo seznam ({pocet})"


# ---------- handoff ----------

def podle_handoffu(ab, cwd):
    """(kód, řádek), když handoff měření vylučuje (plná, bez řádku), jinak None. Údržbový běh je chyba vstupu."""
    if not os.path.isfile(os.path.join(cwd, "docs", "handoff.md")):
        return None
    cesta, dovetek = ab.cesta_handoffu(cwd)
    if cesta == "lehka":
        return None
    if cesta == "udrzba":
        raise Vstup("docs/handoff.md nese cesta: údržba; údržbový běh cestu neměří")
    if cesta == "plna":
        return PLNA, f"cesta: plná · handoff nese cesta: plná{' ' + dovetek if dovetek else ''}, měření se nekoná"
    return PLNA, "cesta: plná · handoff nemá řádek cesta (běh bez řádku je na plné cestě), měření se nekoná"


# ---------- režimy ----------

def vysledek(podminky):
    """podminky: [(platí True | neplatí False | nezjištěno nebo neuplatněno None, text)] → (kód, řádek). Cestu mění jen
    podmínka, která neplatí; u plné se vypíšou ty, které neplatí, a k nim nezjištěné."""
    neplati = [t for ok, t in podminky if ok is False]
    if neplati:
        return PLNA, "cesta: plná · " + " · ".join(neplati + [t for ok, t in podminky if ok is None])
    return LEHKA, "cesta: lehká · " + " · ".join(t for _, t in podminky)


def rezim_vize(argv):
    if len(argv) != 1:
        raise Vstup("použití: cesta-behu.py vize <vize.md>")
    try:
        with open(argv[0], encoding="utf-8") as f:
            radky = f.read().splitlines()
    except OSError as e:
        raise Vstup(f"vize nejde číst: {e}")
    vc = modul("vize-check.py")
    _, _, plan = vc.zkontroluj(radky)
    odhady = plan["odhady"]
    if not odhady:
        raise Vstup(f"{argv[0]} nemá v Plánu řezů žádný řádek; cesta se měří nad vizí s plánem")
    podminky = []
    vyskyty = vc.cesty_behu(radky)
    if not vyskyty:
        podminky.append((False, "vize nemá řádek Cesta běhu (vize bez řádku je plná)"))
    elif vyskyty[0][1] is None:
        podminky.append((False, f"řádek Cesta běhu nese „{vyskyty[0][2]}“, ne lehká ani plná (bere se jako plná)"))
    else:
        podminky.append((vyskyty[0][1] == "lehká", f"řádek Cesta běhu: {vyskyty[0][1]}"))
    podminky.append((len(odhady) == 1, "plán má jeden řez" if len(odhady) == 1 else f"plán má víc řezů ({len(odhady)}; lehká má jeden)"))
    for rez, o in odhady:
        if o is None:
            podminky.append((False, f"odhad řezu {rez} nejde přečíst"))
        elif o > PRAH_VIZE_RADKU:
            podminky.append((False, f"odhad řezu {rez} {cislo(o)} ř. nad {cislo(PRAH_VIZE_RADKU)}"))
        elif len(odhady) == 1:
            podminky.append((True, f"odhad {cislo(o)} ř. do {cislo(PRAH_VIZE_RADKU)}"))
    return vysledek(podminky)


def volby(argv, zname):
    """{volba: hodnota} z dvojic --volba hodnota; neznámá nebo neúplná je chyba vstupu."""
    out = {}
    while argv:
        if argv[0] not in zname or len(argv) < 2:
            raise Vstup(f"neznámý nebo neúplný argument {argv[0]}")
        out[argv[0]] = argv[1]
        argv = argv[2:]
    return out


def koren(cesta):
    cwd = os.path.abspath(cesta)
    if not os.path.isdir(cwd):
        raise Vstup(f"{cwd} není adresář projektu")
    return cwd


def soubor_z_prd(text):
    """Položka seznamu souborů z PRD („`apps/web/a.ts` (nový)“) jako cesta od kořene projektu."""
    t = str(text).strip().strip("`'\"")
    t = t.split()[0].strip("`'\",;") if t.split() else ""
    while t.startswith("./"):
        t = t[2:]
    return t.lstrip("/")


def rezim_prd(argv):
    if len(argv) < 2 or argv[1].startswith("--"):
        raise Vstup("použití: cesta-behu.py prd <cwd> <NN> --prd-run <runId>")
    ab = args_bloku()
    cwd, NN = koren(argv[0]), ab.nn(argv[1])
    opt = volby(argv[2:], ("--prd-run", "--prd-vysledek"))
    if len(opt) != 1:
        raise Vstup("prd: dej právě jednu z voleb --prd-run <runId> a --prd-vysledek <soubor .output>")
    stop = podle_handoffu(ab, cwd)
    if stop:
        return stop
    if "--prd-run" in opt:
        r = ab.nacti_beh(cwd, opt["--prd-run"], NN, "--prd-run")[0]
    else:
        r = ab.nacti_vysledek(opt["--prd-vysledek"], "--prd-vysledek")
    if not isinstance(r, dict):
        raise Vstup("výsledek bloku PRD není objekt")
    # Soubor jen s objektem stavba (prd_path a seznam casti nahoře, tvar pro args-bloku.py --prd-vysledek): čte se z něj.
    jen_stavba = (not isinstance(r.get("stavba"), dict) and "casti_pocet" not in r and isinstance(r.get("casti"), list)
                  and bool(r.get("prd_path")))
    stavba = r["stavba"] if isinstance(r.get("stavba"), dict) else r if jen_stavba else {}
    rez = r.get("rez") if r.get("rez") is not None else stavba.get("rez")
    if rez is not None and ab.nn(rez) != NN:
        raise Vstup(f"výsledek bloku PRD patří řezu {ab.nn(rez)}, ne řezu {NN}")
    if r.get("ok") is False:
        raise Vstup(f"blok PRD skončil ok: false ({str(r.get('duvod') or '')[:200]}); cesta se měří nad schváleným PRD")
    casti = r.get("casti_pocet")
    if not isinstance(casti, int) or isinstance(casti, bool):
        casti = len(stavba["casti"]) if isinstance(stavba.get("casti"), list) else None
    # Základní pole vrací blok PRD odjakživa: výsledek bez nich není výsledek bloku PRD a „nic nezjištěno“ není lehká cesta.
    chybi = ([] if casti is not None else ["počet částí (casti_pocet) ani seznam částí (stavba.casti)"]) \
        + ([] if jen_stavba or "odhad_radku" in r else ["odhad_radku"])
    if chybi:
        raise Vstup(f"výsledek nenese základní pole bloku PRD: {'; '.join(chybi)}. Cesta se měří nad výsledkem bloku PRD "
                    "(soubor běhu, soubor .output, nebo jeho objekt stavba s prd_path a casti)")
    seznam = kriticke_cesty(ab, cwd)
    podminky = [(casti == 0, "řez bez částí" if casti == 0 else f"řez s částmi ({casti}; lehká je řez bez částí)")]

    odhad = r.get("odhad_radku")
    if isinstance(odhad, bool) or not isinstance(odhad, (int, float)):
        podminky.append((None, "odhad řádků: nezjištěno (" + ("objekt stavba odhad_radku nenese" if "odhad_radku" not in r
                                                               else "výsledek nese odhad_radku prázdné") + ")"))
    elif odhad > PRAH_PRD_RADKU:
        podminky.append((False, f"odhad PRD {cislo(round(odhad))} ř. nad {cislo(PRAH_PRD_RADKU)}"))
    else:
        podminky.append((True, f"odhad PRD {cislo(round(odhad))} ř. do {cislo(PRAH_PRD_RADKU)}"))

    for pole, ano, ne in (("migrace", "řez nese migraci databáze", "bez migrace"), ("lesen", "řez je lešení", "není lešení")):
        v = r.get(pole)
        if not isinstance(v, bool):
            podminky.append((None, f"{pole}: nezjištěno (výsledek pole nenese)"))
        else:
            podminky.append((not v, ano if v else ne))

    if "rozdelit_navrh" not in r:
        podminky.append((None, "rozdelit_navrh: nezjištěno (výsledek pole nenese)"))
    elif str(r.get("rozdelit_navrh") or "").strip():
        podminky.append((False, "architekt navrhuje řez rozdělit"))
    else:
        podminky.append((True, "bez návrhu rozdělit"))

    soubory = stavba.get("soubory_rezu")
    if not isinstance(soubory, list) and casti and isinstance(stavba.get("casti"), list):
        # starší výsledek bez soubory_rezu: u řezu s částmi jsou to soubory částí
        soubory = [s for c in stavba["casti"] if isinstance(c, dict) and isinstance(c.get("soubory"), list) for s in c["soubory"]]
    if seznam is None:
        podminky.append((None, BEZ_SEZNAMU))
    elif not isinstance(soubory, list):
        podminky.append((None, "kritické cesty: nezjištěno (výsledek nenese stavba.soubory_rezu)"))
    else:
        cesty = [c for c in (soubor_z_prd(s) for s in soubory) if c]
        podminky.append(duvod_kritickych(seznam, zasahy(seznam, cesty, i_adresare=True), len(cesty), "soubory řezu podle PRD"))
    return vysledek(podminky)


def git(cwd, *args):
    try:
        return subprocess.run(["git", "-C", cwd, "-c", "core.quotepath=off", *args], capture_output=True, text=True, timeout=300)
    except (OSError, subprocess.SubprocessError) as e:
        raise Vstup(f"git nejde spustit ({e})")


def rezim_diff(argv):
    if not argv or argv[0].startswith("--"):
        raise Vstup("použití: cesta-behu.py diff <cwd> [--base <větev>]")
    ab = args_bloku()
    cwd = koren(argv[0])
    opt = volby(argv[1:], ("--base",))
    stop = podle_handoffu(ab, cwd)
    if stop:
        return stop
    base = opt.get("--base") or ab.run_args(cwd).get("base") or "main"
    if not isinstance(base, str) or not base.strip() or base.startswith("-"):
        raise Vstup(f"base musí být jméno větve nebo commit, ne {base!r}")
    if git(cwd, "rev-parse", "--git-dir").returncode != 0:
        raise Vstup(f"{cwd} není git repozitář")
    mb = git(cwd, "merge-base", "HEAD", base)
    if mb.returncode != 0 or not mb.stdout.strip():
        raise Vstup(f"git merge-base HEAD {base} selhal ({mb.stderr.strip()[:200] or 'bez společného předka'}); dej --base <větev>")
    od = mb.stdout.strip()
    # --relative: cesty od kořene projektu (cwd smí být podadresář repozitáře), změny mimo něj se nepočítají
    d = git(cwd, "diff", "--numstat", "--no-renames", "--no-ext-diff", "--relative", "-z", f"{od}..HEAD")
    if d.returncode != 0:
        raise Vstup(f"git diff {od[:12]}..HEAD selhal: {d.stderr.strip()[:200]}")
    je_migrace = modul("odkazy-archivu.py").je_migrace
    radku, pocitane, zmenene = 0, 0, []
    for zaznam in d.stdout.split("\0"):
        kusy = zaznam.split("\t", 2)
        if len(kusy) != 3:
            continue
        pridano, odebrano, soubor = kusy
        if soubor.startswith("docs/"):
            continue
        zmenene.append(soubor)
        jmeno = soubor.rsplit("/", 1)[-1].lower()
        if jmeno in LOCK_SOUBORY or jmeno.endswith((".lock", ".lockb")):
            continue
        pocitane += 1
        radku += (int(pridano) if pridano.isdigit() else 0) + (int(odebrano) if odebrano.isdigit() else 0)
    seznam = kriticke_cesty(ab, cwd)
    podminky = []
    proti = f"souborů mimo docs/ a lock soubory: {pocitane}; proti {base}@{od[:8]}"
    if radku > PRAH_DIFF_RADKU:
        podminky.append((False, f"diff {cislo(radku)} ř. nad {cislo(PRAH_DIFF_RADKU)} ({proti})"))
    else:
        podminky.append((True, f"diff {cislo(radku)} ř. do {cislo(PRAH_DIFF_RADKU)} ({proti})"))
    migrace = [s for s in zmenene if je_migrace(s)]
    podminky.append((not migrace, f"diff nese migraci ({vypis(migrace)})" if migrace else "bez migrace"))
    podminky.append(duvod_kritickych(seznam, [] if seznam is None else zasahy(seznam, zmenene), len(zmenene), "změněné soubory"))
    return vysledek(podminky)


REZIMY = {"vize": rezim_vize, "prd": rezim_prd, "diff": rezim_diff}


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0
    if argv[0] not in REZIMY:
        print(f"cesta-behu: neznámý režim {argv[0]}; režimy: vize <vize.md> | prd <cwd> <NN> --prd-run <runId> | diff <cwd> [--base <větev>]",
              file=sys.stderr)
        return CHYBA
    try:
        kod, radek = REZIMY[argv[0]](argv[1:])
    except Vstup as e:
        print(f"cesta-behu: {e}", file=sys.stderr)
        return CHYBA
    print(radek)
    return kod


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
