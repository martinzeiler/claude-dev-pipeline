#!/usr/bin/env python3
"""dev-pipeline: rozbor volání nástroje pro hook guard-tajemstvi.sh (soubory s tajemstvím se do přepisu nevypisují).

Vstup: JSON hooku PreToolUse na stdin (Read, Grep, Bash). Výstup: důvod zamítnutí na stdout, nebo nic (volání projde).
Hook ho pouští jen po shodě předfiltru, takže běžný příkaz Python nestojí.

Příkaz se rozebere malým lexerem (uvozovky, $( ), zpětné apostrofy, <( ), přesměrování, heredoc, cd, přiřazení proměnných a
for), ne regulárem nad textem: tatáž cesta je v `. ~/.x.env` v pořádku, v `cat ~/.x.env` únik a v `echo "viz ~/.x.env"` text.
Každý segment, kterému je soubor s tajemstvím argumentem nebo vstupem, musí být na seznamu povolených použití, jinak neprojde:
zakázat čtení výčtem příkazů nejde (cat, sed, jq, xxd, python, cp jinam…).
Rekurzivní hledání (rg, grep -r, nástroj Grep) tajný soubor nejmenuje, ale řádky z něj vypíše: guard projde cílovou složku a
zamítne ho, jen když by tajný soubor opravdu četl (vypnuté ignorování, kladný glob, složka mimo projekt).
Fail-open: co rozebrat nejde (chyba, nerozvinutelná proměnná), projde.
Známé meze (projdou): cesta ze vstupu smyčky (`find … | while read -r f; do cat "$f"; done`), hodnota přejmenovaná do další
proměnné (`Y=$X; echo $Y`) nebo předaná programu, který ji vypíše, čtení stromu přes find -exec a xargs bez jména souboru,
pomocný skript zapsaný nástrojem Write.
"""
import collections
import fnmatch
import glob
import json
import os
import re
import subprocess
import sys
import time

DOMOV = os.path.expanduser("~")
VZORY_BEZ_TAJEMSTVI = (".example", ".sample", ".template", ".dist", ".defaults")
# Zdrojový kód a dokumenty, které mají tajemství jen v názvu (e2e-creds.test.mjs, creds.md).
PRIPONY_KODU = (".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs", ".py", ".sh", ".go", ".rs", ".rb", ".php", ".java", ".md", ".astro", ".css", ".html")
SHELLY = ("bash", "sh", "zsh")
INTERPRETI = re.compile(r"^(python[0-9.]*|node|bun|deno|ruby|perl|php|osascript|awk|gawk)$")
OBALY = ("sudo", "env", "time", "nice", "nohup", "command", "builtin", "exec", "caffeinate")
KLICOVA = ("then", "do", "else", "elif", "if", "while", "until", "!", "{", "}", "(", ")", "fi", "done", "esac")
# Příkazy, které obsah souboru nevypíšou.
BEZ_OBSAHU = ("ls", "stat", "test", "[", "[[", "wc", "chmod", "chown", "touch", "mkdir", "rm", "dirname", "basename",
              "realpath", "readlink", "file", "du", "echo", "printf", ":", "true", "shasum", "md5", "sha256sum", "cd", "export", "local",
              "declare", "typeset", "unset", "return", "exit", "read", "set", "trap", "wait", "sleep", "date", "cmp")
FILTRY = ("cat", "head", "tail", "cut", "sed", "tr", "awk", "xxd", "od", "hexdump", "base64", "fold", "rev", "tee", "less", "more", "jq", "grep", "rg")
# Příkazy gitu, které obsah nevypíšou, nebo vypíšou jen commitnutý (soubor v gitu tajemství není); s --no-index a --untracked ne.
GIT_BEZ_OBSAHU = ("check-ignore", "ls-files", "status", "commit", "log", "show", "diff", "cat-file", "blame", "grep", "rm", "reset",
                  "restore", "checkout", "rev-parse")
GIT_S_HODNOTOU = ("-C", "-c", "--git-dir", "--work-tree", "--namespace")
SPOUSTECE_TS = ("tsx", "ts-node", "vite-node")
HLEDACE = ("rg", "grep", "egrep", "fgrep", "ugrep", "ag", "git-grep")
RIPGREP = ("rg", "ag")
# Krátké přepínače hledačů s hodnotou (zbytek shluku, nebo další slovo) a dlouhé s hodnotou v dalším slově.
RG_S_HODNOTOU, GREP_S_HODNOTOU = "ABCEMTdefgjmrt", "ABCDdefm"
HLEDAC_DLOUHE = re.compile(r"^--(regexp|file|glob|iglob|include|exclude|exclude-dir|exclude-from|ignore-file|type|type-not|type-add|max-count|context|"
                           r"after-context|before-context|max-depth|maxdepth|max-columns|max-filesize|replace|sort|sortr|threads|encoding|engine|colors|"
                           r"context-separator|field-match-separator|label|binary-files|directories|devices|pre|pre-glob)$")
# Přepínače, se kterými hledač vypíše jen počet, jména souborů nebo nic.
HLEDAC_BEZ_OBSAHU = re.compile(r"^--(count|count-matches|files|files-with-matches|files-without-match|quiet|silent)$")
PREPINACE_PREDANI = re.compile(r"^--(secrets?-file|env-file|env-file-if-exists|credentials-file|netrc-file)$")
PREPINACE_VYNECHANI = re.compile(r"^--?(exclude|exclude-dir|ignore|ignore-file|iglob|glob|include|name|iname|g)$")
# Použitá proměnná; délka ${#X} a zkouška ${X:+ano} hodnotu nevypíšou.
PROMENNA = re.compile(r"\$\{?([A-Za-z_][A-Za-z0-9_]*)(?![A-Za-z0-9_])(?!:?\+)")
# Jméno tajemství podle zvyklostí: jen když jména z načteného souboru zjistit nejde. Klíč, který údaj nenese, vypsat jde.
JMENO_TAJEMSTVI = re.compile(r"SECRET|TOKEN|PASSW|HESLO|KLIC|KEY|CREDENTIAL|(^|_)(PASS|PWD|DSN|AUTH)(_|$)")
JMENO_NEVINNE = re.compile(r"_(ID|HOST|PORT|REGION|NAME|ENV|EMAIL)$|^(DEBUG|NODE_ENV|PORT|HOST)$|^(PUBLIC|VITE|NEXT_PUBLIC)_")
DOTENV = re.compile(r"dotenv|loadEnvFile")
# Hodnota proměnné prostředí v kódu a volání, které ji vypíše.
PROSTREDI_V_KODU = re.compile(r"(?:process\.env\??\.|import\.meta\.env\.)([A-Za-z_]\w*)|(?:process\.env|os\.environ|ENV)\[\s*['\"](\w+)['\"]\s*\]"
                              r"|os\.(?:environ\.get|getenv)\(\s*['\"](\w+)['\"]")
VYPIS_V_KODU = re.compile(r"(?:console\.\w+|\bprint|\bpprint|\bputs|stdout\.write|stderr\.write)\s*\(")
# Volání, které hodnotu jen přetvoří a výpis ji vypíše; jiné volání uvnitř výpisu (fetch s hlavičkou, hash) vypíše svůj výsledek.
UPRAVA_TEXTU = re.compile(r"(^|\.)(String|str|repr|format|join|concat|slice|substring|substr|trim|strip|replace|replaceAll|toString|stringify|dumps|"
                          r"inspect|encode|decode|from|b64encode|btoa|atob|encodeURIComponent|quote|list|dict|tuple|split|upper|lower|toUpperCase|"
                          r"toLowerCase|padEnd|padStart|at|charAt|map|log|info|warn|error|debug|print|pprint|write|puts)$")
CTENI_V_KODU = re.compile(r"open\s*\(|read_text|read_bytes|readFile|createReadStream|load_dotenv|dotenv|File\.(read|open)|execSync|execFile|spawn|subprocess|os\.system|check_output|popen|loadEnvFile|Bun\.file|file_get_contents|while\s*\(?<")
VYPIS_PROSTREDI_V_KODU = re.compile(r"(console\.\w+|print|pprint|dumps|stringify|puts|inspect)\s*\(\s*(dict\()?(process\.env|os\.environ|ENV)\s*[),]")


class Neurceno(Exception):
    """Příkaz nejde rozebrat: volání projde."""


def tajny(cesta, cwd):
    """Cesta míří na soubor s tajemstvím (podle jména; .pem a .key jen když soubor existuje: `.key` je i filtr jq)."""
    if not cesta or cesta.startswith("!") or any(z in cesta for z in "\n\t") or len(cesta) > 1000:
        return False
    if cesta.startswith("@"):
        cesta = cesta[1:]
    jmeno = os.path.basename(cesta.rstrip("/"))
    # Svislítko a závorky: regulární výraz v kódu (r"access|e2e-creds"), ne cesta.
    if not jmeno or any(z in jmeno for z in " |()<>"):
        return False
    if any(v in jmeno for v in VZORY_BEZ_TAJEMSTVI):
        return False
    if re.match(r"^\.env(\..+)?$", jmeno) or jmeno.startswith(".dev.vars"):
        return True
    uplna = os.path.normpath(os.path.join(cwd, cesta))
    slozka = os.path.dirname(uplna)
    if jmeno.endswith(".env") and (jmeno.startswith(".") or slozka == DOMOV):
        return True
    if jmeno in (".netrc", ".npmrc") and (slozka == DOMOV or "/" not in cesta):
        return True
    if "creds" in jmeno and not jmeno.endswith(PRIPONY_KODU) and re.search(r"(^|[._-])creds([._-]|$)", jmeno):
        return True
    if (jmeno.endswith("-ucty") and (jmeno.startswith(".") or os.path.isfile(uplna))) or re.search(r"-relace\.json(\.|$)", jmeno) or re.match(r"^credentials.*\.json$", jmeno):
        return True
    if jmeno == "credentials" and re.search(r"/\.[^/]+$", slozka):
        return True
    if jmeno.endswith((".pem", ".key")):
        return os.path.isfile(uplna)
    return False


# ---------- lexer ----------

class Slovo(object):
    __slots__ = ("text", "vnorene")

    def __init__(self, text, vnorene):
        self.text, self.vnorene = text, vnorene


class Segment(object):
    __slots__ = ("slova", "vstupy", "vystupy", "heredoc", "doslovny", "za")

    def __init__(self):
        self.slova, self.vstupy, self.vystupy, self.heredoc, self.doslovny, self.za = [], [], [], None, False, ""


def do_zavorky(s, i):
    """Konec $( … ) nebo <( … ); i je index za otevírací závorkou. Vrátí (vnitřek, index za uzavírací)."""
    hloubka, z, j = 1, i, i
    while j < len(s):
        c = s[j]
        if c == "\\":
            j += 2
            continue
        if c == "'":
            k = s.find("'", j + 1)
            if k < 0:
                raise Neurceno()
            j = k + 1
            continue
        if c == '"':
            j += 1
            while j < len(s) and s[j] != '"':
                j += 2 if s[j] == "\\" else 1
            j += 1
            continue
        if c == "(":
            hloubka += 1
        elif c == ")":
            hloubka -= 1
            if hloubka == 0:
                return s[z:j], j + 1
        j += 1
    raise Neurceno()


def slozene(t):
    """Rozvinutí složených závorek shellu: a{b,c}d → abd, acd (vnořené i vícenásobné, nejvýš 50 tvarů)."""
    ven, fronta = [], [t]
    while fronta and len(ven) + len(fronta) < 50:
        x = fronta.pop(0)
        m = re.search(r"(?<!\$)\{([^{}\s]*,[^{}\s]*)\}", x)
        if not m:
            ven.append(x)
            continue
        fronta += [x[:m.start()] + c + x[m.end():] for c in m.group(1).split(",")]
    return ven + fronta


def hledani(prvni, args):
    """Rozbor příkazové řádky hledače: vzory, cíle, globy, typy a co z přepínačů rozhoduje o tom, co přečte a vypíše."""
    rg = prvni in RIPGREP
    s_hodnotou = RG_S_HODNOTOU if rg else GREP_S_HODNOTOU
    h = {"vzor": False, "slova": [], "plus": [], "minus": [], "typy": [], "soubory": [], "skryte": not rg, "vse": not rg, "rek": rg, "nic": False}

    def hodnota(jm, v):
        if jm in ("e", "--regexp"):
            h["vzor"] = True
        elif jm in ("f", "--file"):
            h["vzor"] = True
            h["soubory"].append(v)
        elif jm in ("g", "--glob", "--iglob", "--include") and (rg or jm == "--include"):
            (h["minus"] if v.startswith("!") else h["plus"]).append(v.lstrip("!"))
        elif jm in ("--exclude", "--exclude-dir"):
            h["minus"].append(v)
        elif jm in ("t", "--type") and rg:
            h["typy"].append(v)

    k = 0
    while k < len(args):
        a = args[k]
        k += 1
        if a == "--":
            h["slova"] += args[k:]
            break
        if a.startswith("--"):
            jm, je, v = a.partition("=")
            if HLEDAC_BEZ_OBSAHU.match(jm):
                h["nic"] = True
            elif jm.startswith("--no-ignore") or jm == "--unrestricted":
                h["vse"] = True
            elif jm == "--hidden":
                h["skryte"] = True
            elif jm in ("--recursive", "--dereference-recursive"):
                h["rek"] = True
            elif je:
                hodnota(jm, v)
            elif HLEDAC_DLOUHE.match(jm) and k < len(args):
                hodnota(jm, args[k])
                k += 1
        elif a.startswith("-") and len(a) > 1:
            n_u = 0
            for p, c in enumerate(a[1:], 2):
                if c in s_hodnotou:
                    if a[p:]:
                        hodnota(c, a[p:].lstrip("="))
                    elif k < len(args):
                        hodnota(c, args[k])
                        k += 1
                    break
                if c in "clq" or (c == "L" and not rg):
                    h["nic"] = True
                elif c == "u" and rg:
                    n_u += 1
                    h["vse"] = True
                    h["skryte"] = h["skryte"] or n_u > 1
                elif c == "." and rg:
                    h["skryte"] = True
                elif c in "rR" and not rg:
                    h["rek"] = True
        else:
            h["slova"].append(a)
    h["cile"] = h["slova"] if h["vzor"] else h["slova"][1:]
    return h


def shoda_globu(rel, vzor):
    """Glob hledače proti cestě od prohledávané složky: bez lomítka platí pro jméno souboru i složky, jinak pro celou cestu."""
    vzor = vzor.replace("**/", "").replace("/**", "/*") if vzor.startswith("**/") else vzor.replace("**", "*")
    if "/" not in vzor.strip("/"):
        return any(fnmatch.fnmatch(c, vzor.strip("/")) for c in rel.split("/"))
    return fnmatch.fnmatch(rel, vzor.lstrip("/")) or fnmatch.fnmatch(rel, vzor.strip("/") + "/*")


def segmenty(s):
    """Seznam segmentů příkazu; text v uvozovkách zůstává jedním slovem, vnořené příkazy ($( ), ``, <( )) nese slovo."""
    ven, seg = [], Segment()
    text, vnorene, je = [], [], False
    cekaji = []   # heredocy, jejichž tělo začne na dalším řádku: (segment, oddělovač, zkrátit tabulátory)
    smer = None   # poslední přesměrování čeká na slovo: "<", ">", "<<", "<<<"
    i, n = 0, len(s)

    def konec_slova():
        nonlocal text, vnorene, je, smer
        if je:
            sl = Slovo("".join(text), vnorene)
            if smer == "<":
                seg.vstupy.append(sl)
            elif smer == ">":
                seg.vystupy.append(sl)
            elif smer == "2>":
                pass
            elif smer in ("<<", "<<-"):
                cekaji.append((seg, sl.text, smer == "<<-"))
                seg.doslovny = s[max(0, i - 1):i] in ("'", '"') or "\\" in s[max(0, i - len(sl.text) - 1):i]
            elif smer == "<<<":
                seg.slova.append(Slovo("", sl.vnorene))
            else:
                seg.slova.append(sl)
            smer = None
        text, vnorene, je = [], [], False

    def konec_segmentu(za):
        nonlocal seg
        konec_slova()
        seg.za = za
        if seg.slova or seg.vstupy or seg.vystupy or seg.heredoc is not None or any(c[0] is seg for c in cekaji):
            ven.append(seg)
        seg = Segment()

    while i < n:
        c = s[i]
        if c == "\\" and i + 1 < n:
            if s[i + 1] != "\n":
                text.append(s[i + 1])
                je = True
            i += 2
        elif c == "'":
            k = s.find("'", i + 1)
            if k < 0:
                raise Neurceno()
            # Text v jednoduchých uvozovkách se nerozvíjí: $ dostane značku, kterou rozvinuti vrátí zpátky.
            text.append(s[i + 1:k].replace("$", "\x00"))
            je = True
            i = k + 1
        elif c == '"':
            je = True
            i += 1
            while i < n and s[i] != '"':
                if s[i] == "\\" and i + 1 < n:
                    text.append(("\x00" if s[i + 1] == "$" else s[i + 1]) if s[i + 1] in '"\\$`' else s[i:i + 2])
                    i += 2
                elif s.startswith("$(", i) and not s.startswith("$((", i):
                    vnitrek, i = do_zavorky(s, i + 2)
                    vnorene.append(vnitrek)
                    text.append("\x01")
                elif s[i] == "`":
                    k = s.find("`", i + 1)
                    if k < 0:
                        raise Neurceno()
                    vnorene.append(s[i + 1:k])
                    text.append("\x01")
                    i = k + 1
                else:
                    text.append(s[i])
                    i += 1
            if i >= n:
                raise Neurceno()
            i += 1
        elif c == "$" and s.startswith("$(", i) and not s.startswith("$((", i):
            vnitrek, i = do_zavorky(s, i + 2)
            vnorene.append(vnitrek)
            text.append("\x01")
            je = True
        elif c == "$" and s.startswith("$'", i):
            k = s.find("'", i + 2)
            if k < 0:
                raise Neurceno()
            text.append(s[i + 2:k])
            je = True
            i = k + 1
        elif c == "`":
            k = s.find("`", i + 1)
            if k < 0:
                raise Neurceno()
            vnorene.append(s[i + 1:k])
            text.append("\x01")
            je = True
            i = k + 1
        elif c in "<>" and i + 1 < n and s[i + 1] == "(":
            vnitrek, i = do_zavorky(s, i + 2)
            vnorene.append(vnitrek)
            text.append("\x01")
            je = True
        elif c == "<":
            if je and "".join(text).isdigit():
                text, je = [], False
            konec_slova()
            for op in ("<<<", "<<-", "<<", "<&", "<"):
                if s.startswith(op, i):
                    smer = "<" if op == "<&" else op
                    i += len(op)
                    break
        elif c == ">" or (c == "&" and i + 1 < n and s[i + 1] == ">"):
            chyby = je and "".join(text) == "2"
            if je and "".join(text).isdigit():
                text, je = [], False
            konec_slova()
            i += 1 if c == ">" else 2
            while i < n and s[i] in ">|":
                i += 1
            if i < n and s[i] == "&":
                i += 1
                while i < n and (s[i].isdigit() or s[i] == "-"):
                    i += 1
            else:
                smer = "2>" if chyby else ">"
        elif c == "\n":
            konec_segmentu("\n")
            i += 1
            for cil, odd, zkratit in cekaji:
                telo = []
                while i < n:
                    k = s.find("\n", i)
                    radek, i = (s[i:], n) if k < 0 else (s[i:k], k + 1)
                    if (radek.lstrip("\t") if zkratit else radek) == odd:
                        break
                    telo.append(radek)
                cil.heredoc = "\n".join(telo)
            del cekaji[:]
        elif c in " \t":
            konec_slova()
            i += 1
        elif c == "#" and not je:
            k = s.find("\n", i)
            i = n if k < 0 else k
        elif c in ";&|":
            op = c
            while i + 1 < n and s[i + 1] in ";&|":
                i += 1
                op += s[i]
            konec_segmentu(op)
            i += 1
        elif c == "(" and je and "".join(text).endswith("="):
            # pole: A=(a b "$c"); obsah jde jako slova přiřazení, na segmenty se nedělí
            vnitrek, i = do_zavorky(s, i + 1)
            for vs in segmenty(vnitrek):
                for sl in vs.slova:
                    vnorene.extend(sl.vnorene)
            text.append("\x01")
        elif c in "()" and not je:
            konec_segmentu(c)
            i += 1
        elif c == ")":
            konec_segmentu(c)
            i += 1
        elif c == "(":
            # definice funkce jmeno() { … }: jméno není příkaz
            text, vnorene, je = [], [], False
            i += 1
        else:
            text.append(c)
            je = True
            i += 1
    konec_segmentu("")
    if any(c[0].heredoc is None for c in cekaji):
        raise Neurceno()
    return ven


# ---------- čtení v kódu interpretu ----------

def otevrena_volani(kod, i):
    """Jména volání, v jejichž závorkách místo i leží, od nejbližšího; jde se nejvýš 600 znaků zpět."""
    ven, hloubka = [], 0
    for j in range(i - 1, max(-1, i - 600), -1):
        if kod[j] == ")":
            hloubka += 1
        elif kod[j] == "(":
            if hloubka:
                hloubka -= 1
            else:
                ven.append((re.search(r"([\w.$]*)\s*$", kod[max(0, j - 60):j]).group(1), j))
    return ven


CTECI = re.compile(r"(^|\.)(open|fdopen|readFile\w*|createReadStream|dotenv_values|file|file_get_contents|read|readlines|foreach|exec\w*|spawn\w*|"
                   r"run|call|check_output|check_call|Popen|popen|system)$")


def ctene_promenne(kod):
    """Proměnné, které kód předává čtení, a vlastní funkce, které čtou: přes ně řetězec s cestou znamená čtení."""
    kod = kod[:40000]
    ven = set(re.findall(r"(?:def|function)\s+(\w+)\s*\(", kod)) | set(re.findall(r"(\w+)\s*=\s*(?:async\s*)?(?:lambda\b|\([^()]*\)\s*=>|\w+\s*=>)", kod))
    for m in re.finditer(r"[A-Za-z_]\w*", kod):
        if any(CTECI.search(j) for j, _ in otevrena_volani(kod, m.start())[:4]) or re.match(r"\)*\.(read_text|read_bytes|open)\b", kod[m.end():m.end() + 14]):
            ven.add(m.group(0))
    # Co se do čtené proměnné dostane z jiné: x = y, for x in y
    for _ in range(3):
        for cil, zdroj in re.findall(r"(?:^|[;\s(])(?:for\s+)?\(?(?:const\s+|let\s+|var\s+)?(\w+)\s*(?:=(?!=)|\bin\b|\bof\b)([^\n;:]*)", kod):
            if cil in ven:
                ven |= set(re.findall(r"[A-Za-z_]\w*", re.sub(r"'[^']*'|\"[^\"]*\"", "", zdroj)))
    return ven


def v_cteni(kod, zac, konec, ctene):
    """Řetězec s cestou k tajemství na [zac, konec) je v místě, které soubor čte; hledaný text, porovnání a zápis ne."""
    if re.match(r"\s*,\s*(mode\s*=\s*)?['\"][wax][bt+]*['\"]\s*\)", kod[konec:konec + 30]):
        return False
    volani = otevrena_volani(kod, zac)
    if any(CTECI.search(j) or j in ctene for j, _ in volani if j not in ("print",)):
        # s.replace("…"), open(p).write("…"): nejbližší volání je práce s textem
        return not re.search(r"\.(replace|includes|index|indexOf|find|count|split|startswith|endswith|startsWith|endsWith|write|append|push|sub|replaceAll)$",
                             volani[0][0] or "")
    if re.match(r"\s*\)*\s*\.\s*(read_text|read_bytes|open)\b", kod[konec:konec + 30]):
        return True
    zacatek = kod.rfind("\n", 0, zac) + 1
    m = re.search(r"(?:^|[;\s(])(?:for\s+)?\(?(?:const\s+|let\s+|var\s+)?(\w+)\s*(?:=(?!=)|\bin\b|\bof\b)[^;=]*$", kod[max(zacatek, zac - 300):zac])
    if m is None and kod[zacatek:zac].strip(" \t'\",[") == "":
        # pokračování seznamu z předchozích řádků: SOUBORY = [\n  ".env",
        m = re.search(r"(\w+)\s*=\s*[\[({][^\])}]*$", kod[max(0, zac - 600):zac])
    return bool(m) and m.group(1) in ctene and not re.search(r"\bif\b|\bnot in\b", m.group(0))


# ---------- rozbor příkazu ----------

class Rozbor(object):
    def __init__(self, cwd, projekt, plugin):
        self.cwd, self.projekt, self.plugin = cwd, projekt, plugin
        self.prom = {"HOME": [DOMOV], "PWD": [cwd]}
        if os.environ.get("TMPDIR"):
            self.prom["TMPDIR"] = [os.environ["TMPDIR"]]
        self.nacteno, self.zachycene, self.sledovane = False, set(), {}
        # jména klíčů načtených souborů; odhad = soubor bez zjistitelných jmen; trasa = shell vypisuje, co provádí (set -x, -v)
        self.jmena, self.odhad, self.trasa = set(), False, False

    def verzovany(self, cesta):
        """Soubor v gitu tajemství není (apps/web/.env.production s veřejnými adresami)."""
        u = os.path.normpath(os.path.join(self.cwd, cesta))
        if not os.path.isfile(u):
            return False
        if u not in self.sledovane:
            try:
                self.sledovane[u] = subprocess.run(["git", "-C", os.path.dirname(u), "ls-files", "--error-unmatch", "--", u],
                                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5).returncode == 0
            except (OSError, subprocess.SubprocessError):
                self.sledovane[u] = False
        return self.sledovane[u]

    def rozvin(self, t):
        """Možné hodnoty slova: ~ a známé proměnné; neznámá proměnná zůstane."""
        if t == "~" or t.startswith("~/"):
            t = DOMOV + t[1:]
        hodnoty = [t]
        for m in set(re.findall(r"\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?", t)):
            if m not in self.prom:
                continue
            hodnoty = [re.sub(r"\$\{%s\}|\$%s(?![A-Za-z0-9_])" % (m, m), lambda _: v, h) for h in hodnoty for v in self.prom[m]][:50]
        hodnoty = [h.replace("\x00", "$") for h in hodnoty]
        return [x for h in hodnoty for x in slozene(h)][:200] if "{" in t else hodnoty

    def klice(self, cesta):
        """Jména klíčů načteného souboru (KLIC=hodnota); hodnoty se nikam nepředávají."""
        self.nacteno = True
        jmena = set()
        try:
            with open(os.path.join(self.cwd, cesta), encoding="utf-8", errors="replace") as f:
                jmena = set(m.group(1) for m in (re.match(r"\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)=", r) for r in f.read(1000000).splitlines()) if m)
        except (OSError, ValueError):
            pass
        if jmena:
            self.jmena |= set(n for n in jmena if not JMENO_NEVINNE.search(n))
        else:
            self.odhad = True

    def je_tajna(self, jmeno):
        return jmeno in self.zachycene or jmeno in self.jmena or bool(self.odhad and JMENO_TAJEMSTVI.search(jmeno) and not JMENO_NEVINNE.search(jmeno))

    def tajna_promenna(self, text):
        return next((m.group(1) for m in PROMENNA.finditer(text) if self.je_tajna(m.group(1))), None)

    def ve_slozce(self, slozka, h):
        """První soubor s tajemstvím, který by rekurzivní hledání ve složce přečetlo, jako cesta od ní; jinak None.

        Ripgrep bere kladný glob jako výjimku z ignorování i ze skrytých souborů (rg -g '*.json' přečte i ignorovaný
        docs/.e2e-relace.json). Prochází se do šířky a nejvýš vteřinu: co se do ní nevejde, projde."""
        konec, fronta, nalezy = time.time() + 1.0, collections.deque([""]), []
        while fronta and time.time() < konec and len(nalezy) < 50:
            rel = fronta.popleft()
            try:
                polozky = sorted(os.scandir(os.path.join(slozka, rel)), key=lambda p: p.name)
            except OSError:
                continue
            for p in polozky:
                r = os.path.join(rel, p.name)
                if any(shoda_globu(r, g) for g in h["minus"]):
                    continue
                if p.is_dir(follow_symlinks=False):
                    if p.name not in ("node_modules", ".git"):
                        fronta.append(r)
                    continue
                if not tajny(os.path.join(slozka, r), self.cwd) or (h["typy"] and not ("json" in h["typy"] and r.endswith(".json"))):
                    continue
                vyjimka = any(shoda_globu(r, g) for v in h["plus"] for g in slozene(v))
                if h["plus"] and not vyjimka:
                    continue
                if not vyjimka and not h["skryte"] and any(c.startswith(".") for c in r.split("/")):
                    continue
                if not self.verzovany(os.path.join(slozka, r)):
                    if vyjimka or h["vse"]:
                        return r
                    nalezy.append(r)
        if nalezy:
            # Ignorovaný soubor hledač přeskočí; mimo repo git (kód 128) ignorování neplatí.
            try:
                v = subprocess.run(["git", "-C", slozka, "check-ignore", "--stdin"], input="\n".join(nalezy), stdout=subprocess.PIPE,
                                   stderr=subprocess.DEVNULL, universal_newlines=True, timeout=5)
            except (OSError, subprocess.SubprocessError):
                return None
            ignorovane = v.stdout.splitlines() if v.returncode in (0, 1) else []
            return next((r for r in nalezy if r not in ignorovane), None)
        return None

    def rekurze(self, h, bez_cile):
        """Důvod zamítnutí hledání, které složku prochází rekurzivně, nebo None."""
        if not h["rek"] or h["nic"]:
            return None
        for c in [x for a in h["cile"] for x in self.rozvin(a)] or ([] if bez_cile else [self.cwd]):
            u = os.path.normpath(os.path.join(self.cwd, c))
            if "$" in c or "\x01" in c or not os.path.isdir(u):
                continue
            if u == DOMOV or DOMOV.startswith(u.rstrip("/") + "/"):
                return self.cteni("~")
            r = self.ve_slozce(u, h)
            if r:
                jm = os.path.basename(r)
                return ("Hledání ve složce %s by vypsalo i řádky ze souboru %s, který nese tajemství. Vynech ho (rg: -g '!%s', grep: --exclude='%s'), "
                        "hledej bez vypnutého ignorování, nebo vypiš jen jména souborů (-l)." % (c, r, jm, jm))
        return None

    def tajne(self, t):
        """Slovo je cesta k souboru s tajemstvím, i přes zástupné znaky a po rozvinutí proměnných."""
        for h in self.rozvin(t):
            if tajny(h, self.cwd) and not self.verzovany(h):
                return h
            if any(z in h for z in "*?[") and not h.startswith("-") and " " not in h:
                try:
                    for c in glob.glob(os.path.join(self.cwd, h))[:200]:
                        if tajny(c, self.cwd) and not self.verzovany(c):
                            return c
                except (OSError, re.error):
                    pass
        return None

    def prikaz(self, s, hloubka=0):
        if hloubka > 6:
            return None
        # \grep obchází funkci Claude Code stejně jako command grep: lexer by zpětné lomítko zahodil
        segs = segmenty(re.sub(r"(^|[\s;|&(])\\(?=grep\b)", r"\1command ", s))
        for i, seg in enumerate(segs):
            prirazeni = True   # slova před příkazem: X=$(…) a export X=$(…)
            for sl in seg.slova + seg.vstupy + seg.vystupy:
                m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)\+?=", sl.text)
                prirazeni = prirazeni and bool(m or sl.text in KLICOVA + ("export", "local", "declare", "typeset", "readonly"))
                for vn in sl.vnorene:
                    v = self.prikaz(vn, hloubka + 1)
                    if v and prirazeni and m and not self.trasa:
                        # Hodnota končí v proměnné, ne ve výstupu (přihlášení do aplikace ji potřebuje); hlídá se její výpis.
                        self.nacteno = True
                        self.zachycene.add(m.group(1))
                    elif v:
                        return v
            v = self.segment(seg, segs, i, hloubka)
            if v:
                return v
        return None

    def segment(self, seg, segs, i, hloubka):
        t = [x.text for x in seg.slova]
        while t and t[0] in KLICOVA:
            t = t[1:]
        # for X in a b c: proměnná nabývá všech hodnot
        if len(t) > 2 and t[0] == "for" and t[2] == "in":
            self.prom[t[1]] = [h for x in t[3:] for h in self.rozvin(x)][:200] or [""]
            self.prom[t[1]] += [c for h in self.prom[t[1]] if any(z in h for z in "*?[") for c in glob.glob(os.path.join(self.cwd, h))][:200]
            return None
        while t and re.match(r"^[A-Za-z_][A-Za-z0-9_]*\+?=", t[0]):
            jm, h = t[0].split("=", 1)
            if "\x01" not in h:
                self.prom[jm.rstrip("+")] = self.rozvin(h)
            t = t[1:]
        t = self.bez_obalu(t)
        vstup = next((c for c in (self.tajne(x.text) for x in seg.vstupy) if c), None)
        prvni = os.path.basename(t[0]) if t else ""
        args = t[1:]

        if prvni in SHELLY or prvni == "eval":
            telo = seg.heredoc if seg.heredoc is not None and prvni != "eval" else None
            if prvni == "eval":
                telo = " ".join(args)
            else:
                for k, a in enumerate(args):
                    if re.match(r"^-[a-z]*[xv][a-z]*$", a):
                        self.trasa = True
                    if re.match(r"^-[a-z]*c$", a) and k + 1 < len(args):
                        telo = args[k + 1]
                        break
            if telo is not None:
                try:
                    v = self.prikaz(telo.replace("\x00", "$"), hloubka + 1)
                except Neurceno:
                    v = None
                if v:
                    return v
                return self.cteni(vstup) if vstup else None

        if prvni in (".", "source"):
            c = args and self.tajne(args[0])
            if c and self.trasa:
                return "Trasování shellu (set -x) při načtení souboru %s by hodnoty zapsalo do přepisu. Vypni ho před načtením (set +x)." % self.kratka(c)
            if c:
                self.klice(c)
            return self.cteni(vstup) if vstup else None

        if prvni == "set":
            for k, a in enumerate(args):
                if re.match(r"^[-+][a-z]*[xv]", a) or (args[k - 1:k] in (["-o"], ["+o"]) and a in ("xtrace", "verbose")):
                    self.trasa = (args[k - 1] if a in ("xtrace", "verbose") else a).startswith("-")
        if self.nacteno:
            v = self.vypis_prostredi(prvni, t, segs, i)
            if v:
                return v

        if prvni == "cd":
            cil = self.rozvin(args[0])[0] if args else DOMOV
            if "$" not in cil and "\x01" not in cil:
                self.cwd = os.path.normpath(os.path.join(self.cwd, cil))
            return None

        for k, a in enumerate(args):
            jm, je, h = a.partition("=")
            if PREPINACE_PREDANI.match(jm):
                self.klice(self.rozvin(h if je else (args[k + 1] if k + 1 < len(args) else ""))[0])
        kod = self.kod_z(prvni, args, seg)
        if kod is not None:
            v = self.kod(kod, prvni in ("node", "bun", "deno"))
            if v:
                return v
        # Data heredocu nejsou příkaz; pomocný skript mimo projekt, který tajemství čte, ale vypíše ho hned po zápisu.
        if seg.heredoc is not None and prvni in ("cat", "tee", "") and not vstup:
            v = self.skript(seg, args)
            if v:
                return v

        if prvni == "git" and "grep" in args and "--no-index" in args:
            # git grep mimo index čte celý strom i s ignorovanými soubory
            prvni, args = "git-grep", args[args.index("grep") + 1:]
        if prvni in HLEDACE:
            h = hledani(prvni, args)
            if prvni == "git-grep":
                h["rek"], h["vse"] = True, "--exclude-standard" not in args
            # grep bez cesty je v Bashi Claude Code funkce nad ugrepem, která ignorované soubory přeskočí; skutečný grep ne.
            if prvni == "grep" and [x.text for x in seg.slova if x.text not in KLICOVA][:1] == ["grep"]:
                h["vse"] = False
            v = self.rekurze(h, prvni in RIPGREP and i > 0 and segs[i - 1].za in ("|", "|&"))
            if v and not (seg.za.startswith("|") and seg.za != "||" and i + 1 < len(segs) and [x.text for x in segs[i + 1].slova][:1] == ["wc"]):
                return v
        zasah = vstup or self.argument(prvni, args)
        if not zasah or self.povoleno(t, segs, i, vstup):
            return None
        return self.cteni(zasah)

    @staticmethod
    def bez_obalu(t):
        while t:
            if t[0] in KLICOVA or t[0] in OBALY:
                if t[0] == "env" and not [x for x in t[1:] if not x.startswith("-") and "=" not in x]:
                    return t
                t = t[1:]
                while t and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", t[0]) or (t[0].startswith("-") and len(t) > 1)):
                    t = t[1:]
            elif re.match(r"^g?timeout$", t[0]):
                t = t[1:]
                while t and t[0].startswith("-"):
                    t = t[2:] if t[0] in ("-k", "-s") else t[1:]
                t = t[1:]
            else:
                break
        return t

    def argument(self, prvni, args):
        """První argument, který je soubor s tajemstvím; vzor hledače, výjimky a text (commit -m) argumentem nejsou."""
        if prvni in HLEDACE:
            h = hledani(prvni, args)
            return next((c for c in (self.tajne(a) for a in h["soubory"] + h["cile"] + (h["plus"] if h["rek"] else [])) if c), None)
        preskoc = False
        # První argument sedu je skript, ne soubor (sed -i "" "s/.env/.env.local/" README.md).
        skript = next((k for k, a in enumerate(args) if a and not a.startswith("-")), None) \
            if prvni in ("sed", "gsed") and not any(re.match(r"^(-[a-zA-Z]*[ef]|--(expression|file)(=.*)?)$", a) for a in args) else None
        for k, a in enumerate(args):
            if k == skript:
                continue
            if preskoc:
                preskoc = False
                continue
            if a.startswith("-") and len(a) > 1:
                jm, _, hodnota = a.partition("=")
                if PREPINACE_VYNECHANI.match(jm) and prvni != "find":
                    # hodnota přepínače vynechání není čtený soubor; find -name naopak soubor vybírá
                    preskoc = not hodnota
                elif (jm in ("-m", "--message", "-t", "--title") and prvni in ("git", "gh")) or (jm in ("-e", "--regexp") and prvni == "sed"):
                    preskoc = not hodnota
                elif hodnota:
                    c = self.tajne(hodnota)
                    if c:
                        return c
                continue
            if prvni == "dd":
                a = a[3:] if a.startswith("if=") else ""
            c = self.tajne(a) or (self.tajne(a.split(":", 1)[1]) if ":" in a and "://" not in a else None)
            if c:
                return c
        return None

    def povoleno(self, t, segs, i, vstup):
        if not t:
            return False
        prvni, args = os.path.basename(t[0]), t[1:]
        if prvni in HLEDACE and hledani(prvni, args)["nic"]:
            return True
        if prvni == "git":
            k = 0
            while k < len(args) and args[k].startswith("-"):
                k += 2 if args[k] in GIT_S_HODNOTOU else 1
            return k < len(args) and args[k] in GIT_BEZ_OBSAHU and not any(a in ("--no-index", "--untracked") for a in args)
        if prvni == "find":
            return not any(a in ("-exec", "-execdir", "-ok") for a in args) and not self.do_xargs(segs, i)
        if prvni in BEZ_OBSAHU:
            return not (vstup and prvni == "read") and not self.do_xargs(segs, i)
        if prvni in ("cp", "mv", "ln", "rsync", "install"):
            cesty = [a for a in args if not a.startswith("-")]
            return not vstup and not any(self.tajne(c) for c in cesty[:-1])
        if prvni == "tee":
            return not vstup
        # Předání nástroji: přepínač souboru s prostředím, wrangler, skript package.json, skript projektu nebo pluginu.
        if not vstup and self.jen_predani(args):
            return True
        if prvni in ("npx", "bunx", "pnpm", "npm", "yarn"):
            k = 0
            while k < len(args) and (args[k].startswith("-") or args[k] in ("exec", "dlx")):
                k += 2 if args[k] in ("--filter", "-F", "-C", "--dir", "--prefix", "-p", "--package") else 1
            if k < len(args) and args[k] == "run" and prvni in ("pnpm", "npm", "yarn"):
                return True
            prvni, args = (args[k].split("@")[0], args[k + 1:]) if k < len(args) else ("", [])
        if prvni == "wrangler":
            return True
        if prvni == "dotenv":
            # dotenv -e soubor -- příkaz: načtení do prostředí příkazu
            zbytek = args[args.index("--") + 1:] if "--" in args else []
            return bool(zbytek) and zbytek[0] not in ("env", "printenv", "export", "set") + SHELLY
        if prvni not in ("awk", "gawk") and (INTERPRETI.match(prvni) or prvni in SHELLY + SPOUSTECE_TS):
            skript = next((a for a in args if not a.startswith("-")), None)
            return bool(skript) and self.nas_skript(skript)
        return "/" in t[0] and self.nas_skript(t[0])

    def jen_predani(self, args):
        """Všechny tajné cesty v argumentech jsou hodnotou přepínače --secrets-file, --env-file a podobných."""
        nalez = False
        for k, a in enumerate(args):
            jm, _, hodnota = a.partition("=")
            if PREPINACE_PREDANI.match(jm):
                nalez = True
                continue
            if self.tajne(hodnota if a.startswith("-") else a) and not (k and PREPINACE_PREDANI.match(args[k - 1])):
                return False
        return nalez

    def nas_skript(self, cesta):
        """Skript projektu nebo pluginu (ne pomocný skript ze scratchpadu); neznámá proměnná v cestě projde."""
        for h in self.rozvin(cesta):
            if "$" in h or "\x01" in h:
                continue
            u = os.path.realpath(os.path.join(self.cwd, h))
            if not os.path.isfile(u) or not any(u.startswith(os.path.realpath(k) + os.sep) for k in (self.projekt, self.plugin) if k):
                return False
            if any(x in u for x in ("/docs/reviews/", "/docs/.")):
                return False
        return True

    @staticmethod
    def do_xargs(segs, i):
        """Za segmentem v téže rouře stojí xargs s příkazem, který obsah vypíše."""
        while i < len(segs) and segs[i].za.startswith("|") and segs[i].za != "||" and i + 1 < len(segs):
            i += 1
            t = [x.text for x in segs[i].slova]
            if t and os.path.basename(t[0]) == "xargs":
                zb = [a for a in t[1:] if not a.startswith("-") and a not in ("{}", "1")]
                return not (zb and os.path.basename(zb[0]) in BEZ_OBSAHU)
        return False

    @staticmethod
    def kod_z(prvni, args, seg):
        """Kód předaný interpretu na příkazové řádce nebo heredocem; None = interpret kód ze vstupu nedostal."""
        if not INTERPRETI.match(prvni):
            return None
        for k, a in enumerate(args):
            if prvni.startswith("python") and a == "-m":
                return None
            tisk = "console.log(%s)" if prvni in ("node", "bun") and a.split("=")[0] in ("-p", "-pe", "--print") else "%s"
            if a in ("-c", "-e", "-p", "-pe", "-ne", "--eval", "--print", "-r") and k + 1 < len(args):
                return tisk % args[k + 1].replace("\x00", "$")
            if re.match(r"^--(eval|print)=", a):
                return tisk % a.split("=", 1)[1].replace("\x00", "$")
        # Heredoc je kód jen bez souboru skriptu: u `python3 skript.py <<EOF` je to vstup skriptu (text hlášení).
        return seg.heredoc if not [a for a in args if a != "-" and not a.startswith("-")] else None

    def kod(self, kod, js):
        """Kód interpretu: řetězec, který je celý cesta k tajemství, a k tomu volání, které čte."""
        if DOTENV.search(kod):
            m = re.search(r"(?:config|load_dotenv|loadEnvFile)\s*\([^)]*?['\"]([^'\"]+)['\"]", kod)
            c = self.tajne(m.group(1) if m else ".env")
            if c:
                self.klice(c)
        if self.nacteno:
            if VYPIS_PROSTREDI_V_KODU.search(kod):
                return "Výpis celého prostředí po načtení souboru s tajemstvím by hodnoty zapsal do přepisu."
            jm = self.vypis_v_kodu(kod)
            if jm:
                return self.vypis_promenne(jm)
        if not CTENI_V_KODU.search(kod):
            return None
        ctene = None
        # Zpětné apostrofy jsou řetězec jen v JavaScriptu; v Pythonu, který píše dokument, jde o značku kódu v textu.
        for m in re.finditer(r"'([^'\n]{1,300})'|\"([^\"\n]{1,300})\"" + (r"|`([^`\n]{1,300})`" if js else ""), kod):
            t = next(g for g in m.groups() if g is not None)
            # `cat ~/.x.env` uvnitř execSync nebo subprocess je příkaz, ne cesta
            if " " in t:
                if re.search(r"(^|[;&|]\s*)(cat|head|tail|sed|awk|grep|rg|jq|less|more|base64|xxd|strings|cut)\s", t):
                    try:
                        v = Rozbor(self.cwd, self.projekt, self.plugin).prikaz(t)
                    except Neurceno:
                        v = None
                    if v:
                        return v
                continue
            c = self.tajne(re.sub(r"\$\{[^}]*\}|\{[^}]*\}", "", t))
            if c:
                ctene = ctene or ctene_promenne(kod)
                if v_cteni(kod, m.start(), m.end(), ctene):
                    return self.cteni(c)
        return None

    def vypis_v_kodu(self, kod):
        """Jméno tajné proměnné prostředí, jejíž hodnotu kód předá výpisu; délka, porovnání a zkouška nastavení ji nevypíšou."""
        for v in VYPIS_V_KODU.finditer(kod):
            try:
                uvnitr = do_zavorky(kod, v.end())[0]
            except Neurceno:
                uvnitr = kod[v.end():].split("\n", 1)[0]
            for m in PROSTREDI_V_KODU.finditer(uvnitr):
                jm = next(g for g in m.groups() if g)
                pred, za = uvnitr[:m.start()], uvnitr[m.end():]
                if re.search(r"(!|\bnot\s|typeof\s|\b(Boolean|len|bool)\s*\(|\bin\s)\s*$", pred) \
                        or re.match(r"\s*(\)\s*)?(\??\.length|\?[^.?]|&&|[!=]=|\bis\b|\bif\b|\bin\b)", za):
                    continue
                nejblizsi = next((j for j, _ in otevrena_volani(uvnitr, m.start()) if j), "")
                if self.je_tajna(jm) and (not nejblizsi or UPRAVA_TEXTU.search(nejblizsi)):
                    return jm
        return None

    def skript(self, seg, args):
        cile = [h for x in seg.vystupy for h in self.rozvin(x.text)] + [h for a in args if not a.startswith("-") for h in self.rozvin(a)]
        for c in cile:
            u = os.path.normpath(os.path.join(self.cwd, c))
            v_projektu = self.projekt and u.startswith(self.projekt + os.sep) and "/docs/reviews/" not in u
            if v_projektu:
                continue
            if re.search(r"\.(sh|zsh|bash)$", c):
                dilci = Rozbor(self.cwd, self.projekt, self.plugin)
                dilci.prom.update(self.prom)
                try:
                    return dilci.prikaz(seg.heredoc)
                except Neurceno:
                    return None
            if re.search(r"\.(py|m?js|cjs|ts|rb|pl|php)$", c):
                return self.kod(seg.heredoc, not c.endswith((".py", ".rb", ".pl", ".php")))
        return None

    def vypis_prostredi(self, prvni, t, segs, i):
        duvod = "Výpis celého prostředí po načtení souboru s tajemstvím by hodnoty zapsal do přepisu."
        holy, seg = len([x for x in t if not x.startswith("-")]) == 1, segs[i]
        if prvni == "printenv" or (prvni in ("env", "set") and holy and len(t) == 1) or (prvni == "env" and holy):
            return duvod
        if prvni in ("export", "declare", "typeset") and holy:
            return duvod
        if prvni == "set" and self.trasa:
            return "Trasování shellu (set -x) po načtení souboru s tajemstvím by hodnoty zapsalo do přepisu."
        # Konec roury: hodnotu vypíše echo samo nebo filtr za ním; shasum, wc, curl nebo soubor ne.
        while segs[i].za.startswith("|") and segs[i].za != "||" and i + 1 < len(segs):
            i += 1
        posledni = os.path.basename(segs[i].slova[0].text) if segs[i].slova else ""
        texty = t[1:] if prvni in ("echo", "printf") else [seg.heredoc] if prvni in ("cat", "tee") and seg.heredoc and not seg.doslovny else []
        if texty and not segs[i].vystupy and posledni in ("echo", "printf") + FILTRY:
            jm = next((n for n in (self.tajna_promenna(x) for x in texty) if n), None)
            if jm:
                return self.vypis_promenne(jm)
        if prvni == "curl" and any(re.match(r"^(-[a-zA-Z]*v[a-zA-Z]*|--verbose|--trace(-ascii)?)$", x) for x in t[1:]) \
                and any(self.tajna_promenna(x) for x in t[1:]):
            return "curl s výpisem hlaviček (-v, --trace) by tajemství z hlavičky zapsal do přepisu. Pusť ho s -sS a kód odpovědi vypiš přes -w."
        return None

    @staticmethod
    def cteni(cesta):
        if cesta == "~":
            return "Hledání obsahu přes celou domovskou složku čte i soubory s tajemstvím. Zúž cestu na složku, kterou potřebuješ."
        return "Soubor %s nese tajemství a jeho obsah by skončil v přepisu session." % Rozbor.kratka(cesta)

    @staticmethod
    def kratka(cesta):
        return "~" + cesta[len(DOMOV):] if cesta.startswith(DOMOV + "/") else cesta

    @staticmethod
    def vypis_promenne(jm):
        return "Výpis proměnné $%s by hodnotu tajemství zapsal do přepisu. Že je nastavená, ověří `[ -n \"$%s\" ]` nebo délka `${#%s}`." % (jm, jm, jm)


def main():
    plugin = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
    try:
        vstup = json.load(sys.stdin)
    except ValueError:
        return
    nastroj, ti = vstup.get("tool_name"), vstup.get("tool_input") or {}
    cwd = vstup.get("cwd") or os.getcwd()
    projekt = os.environ.get("CLAUDE_PROJECT_DIR") or cwd
    r = Rozbor(cwd, os.path.normpath(projekt), plugin)
    duvod = None
    if nastroj == "Read":
        c = r.tajne(str(ti.get("file_path") or ""))
        duvod = c and r.cteni(c)
    elif nastroj == "Grep":
        rezim = ti.get("output_mode") or "files_with_matches"
        if rezim == "content":
            cesta, maska = str(ti.get("path") or ""), str(ti.get("glob") or "")
            c = r.tajne(cesta) or next((x for x in (r.tajne(m) for m in maska.split()) if x), None)
            # Grep prochází i skryté soubory, ignorované ne; glob ignorování i u něj obchází.
            duvod = r.cteni(c) if c else r.rekurze(
                {"rek": True, "nic": False, "cile": [os.path.expanduser(cesta) or cwd], "skryte": True, "vse": False, "typy": [str(ti["type"])] if ti.get("type") else [],
                 "plus": [m for m in maska.split() if not m.startswith("!")], "minus": [m[1:] for m in maska.split() if m.startswith("!")]}, True)
    elif nastroj == "Bash":
        try:
            duvod = r.prikaz(str(ti.get("command") or ""))
        except (Neurceno, RecursionError):
            duvod = None
    if duvod:
        print(duvod)


if __name__ == "__main__":
    try:
        main()
    except Exception:  # noqa: BLE001 — fail-open: chyba rozboru nesmí zastavit agenta
        sys.exit(0)
