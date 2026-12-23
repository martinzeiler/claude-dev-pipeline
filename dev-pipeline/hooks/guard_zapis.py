#!/usr/bin/env python3
"""dev-pipeline: kam příkaz subagenta zapíše (pro hook guard-run.sh).

Vstup: JSON hooku PreToolUse (Bash) na stdin, projekt v CLAUDE_PROJECT_DIR. Výstup: důvod zamítnutí na stdout, nebo nic.

1. `cd <složka>` do neexistující složky a po středníku nebo novém řádku relativní zápis: cd selže, příkaz jede dál a soubor
   dopadne do projektu. V běhu hotel-poptavka tak agent PRD zapsal run.sh do kořene: složku založil v sandboxu a vrátil se
   do ní mimo něj, kde má $TMPDIR jinou hodnotu. Platí pro všechny subagenty.
2. Agent PRD a jeho kontrola píšou v projektu jen dokumenty (POVOLENE); vedle nich se staví předchozí řez a jeho kontrola
   i nasazení chtějí strom beze změny.

Příkaz rozebírá lexer z guard_tajemstvi.py. Fail-open: nerozvinutelná složka, cyklus nebo chyba rozboru projde. Známá mez:
interpret, který cestu skládá v proměnné, a pomocný skript, který do projektu píše sám.
"""
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import guard_tajemstvi as gt  # noqa: E402

POVOLENE = ("docs/.vyhled", "docs/prd", "docs/e2e", "docs/reviews", "docs/vize-spory.md")
AGENTI_PRD = ("dev-pipeline:prd", "dev-pipeline:prd-check")
KONEC = ("exit", "return", "continue", "break")
# Příkazy, které složku založí i bez jejího jména v argumentech (kopie stromu, rozbalení, klon).
ZAKLADAJI = ("git", "tar", "unzip", "cp", "rsync", "mv", "ditto")
ZAPIS_V_KODU = re.compile(r"open\(\s*['\"]([^'\"]+)['\"]\s*,\s*['\"][wax]|Path\(\s*['\"]([^'\"]+)['\"]\s*\)\.write_|"
                          r"(?:writeFile|appendFile)(?:Sync)?\(\s*['\"]([^'\"]+)['\"]")


def pod(cesta, koren):
    return cesta == koren or cesta.startswith(koren.rstrip("/") + "/")


def skutecna(cesta):
    """Cesta bez symlinků v existující části (/tmp je na macOS /private/tmp)."""
    return os.path.realpath(cesta)


class Zapisy(object):
    def __init__(self, vstup, projekt):
        ti = vstup.get("tool_input") or {}
        self.cwd = vstup.get("cwd") or projekt
        self.projekt = skutecna(projekt)
        self.prd = vstup.get("agent_type") in AGENTI_PRD
        self.r = gt.Rozbor(self.cwd, projekt, "")
        # Hodnota $TMPDIR je v sandboxu jiná než mimo něj; hook běží mimo něj. Bez jistoty platí složka z kterékoli z nich.
        tmp = [os.environ.get("TMPDIR") or "/tmp"]
        if not ti.get("dangerouslyDisableSandbox"):
            tmp += ["/tmp/claude-%d" % os.getuid(), "/private/tmp/claude-%d" % os.getuid(), "/tmp/claude"]
        self.r.prom["TMPDIR"] = tmp
        self.zalozene = []

    def cesty(self, text, slozka):
        """Absolutní cesty slova; prázdné, když ho rozvinout nejde nebo je relativní a složka není známá."""
        ven = []
        for h in self.r.rozvin(text):
            if "$" in h or "\x01" in h or not h:
                return []
            if not os.path.isabs(h):
                if slozka is None:
                    return []
                h = os.path.join(slozka, h)
            ven.append(os.path.normpath(h))
        return ven

    def existuje(self, cil):
        if os.path.isdir(cil):
            return True
        c = skutecna(cil)
        return any(pod(z, c) or (kopie and pod(c, z)) for z, kopie in self.zalozene)

    def cile(self, seg, t, slozka):
        """Slova, do kterých segment zapisuje."""
        ven = [x.text for x in seg.vystupy]
        prvni, args = (os.path.basename(t[0]), t[1:]) if t else ("", [])
        hole = [a for a in args if not a.startswith("-")]
        if prvni in ("tee", "touch", "mkdir"):
            ven += hole
        elif prvni in ("cp", "mv", "ln", "install", "rsync", "ditto") and len(hole) > 1:
            ven.append(hole[-1])
        elif prvni in ("sed", "perl") and any(re.match(r"^-[a-zA-Z]*i", a) for a in args):
            ven += [a for a in hole if any(os.path.isfile(c) for c in self.cesty(a, slozka))]
        elif prvni == "dd":
            ven += [a[3:] for a in args if a.startswith("of=")]
        kod = seg.heredoc if seg.heredoc is not None else " ".join(args)
        if gt.INTERPRETI.match(prvni) and prvni not in ("awk", "gawk"):
            ven += [next(g for g in m.groups() if g) for m in ZAPIS_V_KODU.finditer(kod)]
        return ven

    def zakaz_prd(self, cesta):
        """Cesta v projektu mimo dokumenty, které agent PRD smí psát (relativně ke kořeni), jinak None."""
        c = skutecna(cesta)
        if not pod(c, self.projekt) or c == self.projekt:
            return None
        rel = os.path.relpath(c, self.projekt)
        return None if any(pod(rel, p) for p in POVOLENE) else rel

    @staticmethod
    def slova(seg):
        t = [x.text for x in seg.slova]
        while t and t[0] in gt.KLICOVA:
            t = t[1:]
        return t

    def chraneno(self, segs, i):
        """Selhání cd příkaz ukončí: `cd x || exit 1`, i přes řetěz && a blok { …; exit 1; }."""
        while segs[i].za in ("&&", "|", "|&"):
            i += 1
            if i >= len(segs):
                return False
        return segs[i].za == "||" and any((self.slova(s) or [""])[0] in KONEC for s in segs[i + 1:i + 4])

    def rozeber(self, prikaz, slozka, hloubka=0):
        """Důvod zamítnutí, nebo None. slozka = kam dopadne relativní zápis (None = nevíme)."""
        segs = gt.segmenty(prikaz)
        chybi = None    # neexistující složka, do které míří poslední cd: relativní zápis zůstal ve staré
        retez = None    # tatáž složka, dokud trvá řetěz &&: jeho zápisy se bez ní neprovedou
        prisne = False  # set -e: selhané cd příkaz ukončí
        for i, seg in enumerate(segs):
            if retez and segs[i - 1].za not in ("&&", "|", "|&"):
                retez = None
            t = self.slova(seg)
            if len(t) > 2 and t[0] == "for" and t[2] == "in":
                self.r.prom[t[1]] = ["$" + t[1]]   # hodnota se v cyklu mění
                continue
            while t and re.match(r"^[A-Za-z_][A-Za-z0-9_]*\+?=", t[0]):
                jm, h = t[0].split("=", 1)
                self.r.prom[jm.rstrip("+")] = self.r.rozvin(h) if "\x01" not in h else ["$" + jm]
                t = t[1:]
            t = gt.Rozbor.bez_obalu(t)
            prvni = os.path.basename(t[0]) if t else ""
            if prvni == "set" and any(re.match(r"^-[a-zA-Z]*e", a) for a in t[1:]):
                prisne = True
            if prvni in gt.SHELLY and hloubka < 3:
                telo = seg.heredoc if seg.heredoc is not None else next((t[k + 1] for k, a in enumerate(t[:-1]) if re.match(r"^-[a-z]*c$", a)), None)
                v = self.rozeber(telo.replace("\x00", "$"), retez or slozka, hloubka + 1) if telo else None
                if v:
                    return v
            if prvni == "cd":
                cile = [c for a in t[1:2] if a != "-" for c in self.cesty(a, slozka)]
                je = [c for c in cile if self.existuje(c)]
                chybi = retez = None
                if je or not cile:
                    slozka = je[0] if je else None
                elif prisne or self.chraneno(segs, i):
                    slozka = cile[0]
                elif seg.za == "||":
                    slozka = None
                else:
                    chybi = cile[0]
                    retez = chybi if seg.za == "&&" else None
                if seg.za == ")":
                    slozka, chybi, retez = None, None, None
                continue
            kde = retez or slozka
            for cil in self.cile(seg, t, kde):
                relativni = not cil.startswith(("/", "~", "$")) and "\x01" not in cil
                if chybi and not retez and relativni and slozka and pod(skutecna(slozka), self.projekt):
                    return ("Složka %s neexistuje, `cd` tedy selže a zápis do „%s“ skončí v projektu (%s). Založ ji a po `cd` dej `|| exit 1`; "
                            "$TMPDIR má mimo sandbox jinou hodnotu než v něm, složku ze sandboxu piš absolutní cestou." % (chybi, cil[:80], slozka))
                if self.prd:
                    for c in self.cesty(cil, kde):
                        rel = self.zakaz_prd(c)
                        if rel:
                            return PRD % rel[:120]
            for a in t[1:]:
                self.zalozene += [(skutecna(c), prvni in ZAKLADAJI) for c in self.cesty(a, kde) if prvni not in ("ls", "rm", "echo", "test", "[", "cat")]
            if seg.za == ")":
                slozka, chybi, retez = None, None, None
        return None


PRD = ("Agent PRD píše v projektu jen do " + ", ".join(p if p.endswith(".md") else p + "/" for p in POVOLENE) +
       " (cesta: %s). Vedle něj se staví jiný řez a jeho kontrola i nasazení chtějí strom beze změny; pomocný soubor patří do scratchpadu.")


def main():
    vstup = json.load(sys.stdin)
    projekt = os.environ.get("CLAUDE_PROJECT_DIR") or vstup.get("cwd") or ""
    prikaz = (vstup.get("tool_input") or {}).get("command") or ""
    if not projekt or not prikaz:
        return
    z = Zapisy(vstup, projekt)
    v = z.rozeber(prikaz, z.cwd)
    if v:
        print(v)


if __name__ == "__main__":
    try:
        main()
    except (gt.Neurceno, ValueError, KeyError, IndexError, OSError, RecursionError):
        pass
