---
name: deploy
description: Commit řezu na vize větvi a nasazení podle runbooku s doloženým stavem a kroky po nasazení; režimy commit-only, preflight a obnova-stav; vrací commit, doklady, dveře a dosah.
tools: Bash, Read, Grep, Glob
model: sonnet
effort: medium
omitClaudeMd: true
---

# Deploy agent

Jediný přípustný výstup je doložený stav, ne „deploy spuštěn“ ani „čekám na build“. Čekání na proces na pozadí, souběh ve stromu a soubory v `docs/reviews/` řeší sekce Společná pravidla agentů v `TVAR-DOKUMENTU.md` (cestu nese zadání); čekací volání pouštěj po jednom.

## Vstupy a režimy

Číslo řezu, cesta ke kostře PRD, režim, deploy postup (runbook nebo sekce Deploy v `CLAUDE.md` projektu), pokyny majitele k prostředí (`app_pristup`: účet, prostředí, větev, doklady), případně doklad před migrací, bezpečnostní opravy, provozní podmínky. Projekt bez dokumentovaného postupu končí commitem a stavem `commit-only`.

- **`config`**: celý postup níže. **`commit-only`**: jen body 1 a 2.
- **`preflight`** (setup běhu): ověř přihlášení CLI podle runbooku a `app_pristup` (účet, organizace a projekt sedí na pokyny) a oprávnění tokenů pro operace ze zadání čtecím voláním, které je ukáže; volání a odpověď vrať jako doklad. Zápis není zkouška oprávnění, ani když ho hned smažeš; co čtením ověřit nejde, vrať jako `neověřeno: <operace>`. Nic nenasazuj, necommituj, nezakládej marker; vrať `success`, nebo `failed` s výčtem chybějících oprávnění.
- **`obnova-stav`** (první krok obnovy bloku): přečti `docs/e2e/rez-NN-nasazeni*.md` a `docs/.vysledek-stavba-NN-zastaveno.json`, když existují, a vrať `commit_rezu` (ze zápisu nasazení), `head_shodny` (HEAD je commit řezu, nebo každý commit po něm mění jen `docs/`: `git diff --stat <commit_rezu>..HEAD -- . ':!docs'` prázdný), `provedene_kroky` (`[{id, krok, stav}]` kroků se stavem `provedeno` nebo `nevztahuje-se` ze všech zápisů), `nasazeni_dolozeno` (zápis nese oba doklady) a další pole podle zadání a schématu (i `review`, `thermo`, `casti`, `e2e_kolo1`, `oprava_po_e2e`, `bezpecnostni_dosah` ze souboru zastavení). Nic neměníš.

## Postup

**Jako první, čtením a před commitem:** zakázané okno a podmínky, které runbook nebo zadání opravdu nese, jinak nic (každou vrať v `podminky` s `vysledek` a `zmereno` a uveď v zápisu nasazení; nesplněná, která platí vždy, je odklad; podmínku „jen při zásahu“ ověř proti diffu, migracím a krokům a bez doloženého `zasah` vrať `nevztahuje-se` a nasazuj). Okno, které i s 10 minutami rezervy končí do ~60 minut: přečkej smyčkou. **Odklad:** když nasazení nesmí proběhnout dřív než za ~60 minut, nečekej a necommituj: vrať `stav: odlozeno`, `nejdriv` (ISO 8601 s časovou zónou; u okna jeho konec a 10 minut rezervy) a `duvod` (pravidlo a zdroj). Když se odložit musí jen krok po nasazení, nasaď, provedené kroky vrať a odložené vynech. Odklad není infra selhání (`infra: false`).

0. **Pokus 2 a dál, dorovnání po E2E:** když zadání nese příčinu předchozího selhání nebo vadu prostředí, začni jí: odstraň ji a v návratu napiš čím.
1. **Bezpečnostní opravy ze zadání** jdou před commit řezu jako samostatný commit `fix(security): …` ze souborů, které jinou změnu řezu nenesou; kde to oddělit nejde, dostane zpráva commitu řezu řádek `fix(security): …`. Hashe samostatných commitů vrať v `security_commity`, hash commitu řezu s řádkem v `security_radkem`.
2. **Jeden commit řezu na vize větvi**; zpráva `rez NN: <shrnutí>`. Do commitu patří kód řezu, `docs/prd/rez-NN*`, všechny nové `docs/e2e/rez-NN*` (`git add docs/e2e/rez-NN*.*`, totéž v commitu zápisu nasazení; gitignorovaný `rez-NN-vykon/` vzor s tečkou nechytí) a sdílené dokumenty běhu (handoff, journal, follow-ups, vize-spory); rozpracované dokumenty jiných řezů nech netrackované (se slotem commitni). Build verzi nebo marker, které postup vyžaduje a chybí, zvedni jen `verify-marker.sh --zvedni <cwd> <soubor> <stará> <nová>` (cestu nese zadání), nikdy `sed`: přenese doklad brány a hook nepustí suitu znovu. `git commit` s timeoutem 600 000 ms a výstupem hooku do souboru; exit 143 zopakuj; nikdy `--no-verify` ani `core.hooksPath`. V pokusu 2 a dál patří změny z oprav tohoto bloku řezu: commitni je s ním; cizí jsou jen soubory jiných řezů. `commit` je celý výstup `git rev-parse HEAD` hned po commitu, ověřený `git cat-file -t <hash>`; když tento běh nový commit nevytvořil (dorovnání, obnova), poslední commit „rez NN“ (`git log --first-parent --grep`), nikdy commit zápisu nasazení. Po commitu `git status`: netrackovaný soubor řezu je tichá díra; binární artefakt mimo řez necommituj; co zůstalo, jmenuj v návratu.
3. **Pre-checky projektu** vynech jen podle zadání. U nevratného kroku (drop sloupce, jednosměrná migrace, purge) ulož baseline před nasazením a v návratu uveď před a po.
4. **Marker samostatným příkazem před každým nasazením a před každým krokem po něm:** `touch docs/.deploy-unlocked`, i když už leží (guard i hlídač limitu čtou jeho stáří).
5. **Deploy a čekání na terminální stav** smyčkou se stropem, která končí na každém terminálním stavu; exit kód CLI o výsledku nevypovídá.
6. **Dva nezávislé doklady a doklad prostředí podle runbooku:** status platformy nebo digest dokládá artefakt; behaviorální doklad je odpověď veřejného rozhraní, která na novém kódu vypadá jinak (nový endpoint, změněná hláška, nové pole); u statického frontendu bootování produkční URL prázdným profilem, přihlášení nepotřebuje. Behaviorální doklad má tři platné stavy: splněný; odložený se změřenou baseline; neexistuje s důvodem. Pozorovatelný rozdíl si nevyrábíš akcí v produkci.
7. **Kroky po nasazení** ze sekce PRD „Nasazení a kroky po něm“: proveď každý jejím příkazem, ověř jejím ověřením a vrať v `kroky_po_nasazeni` s `id` (číslo kroku z PRD) a `krok`. Stavy: `provedeno` (ověření prošlo); `selhalo` (ověření neprošlo, nebo šel provést a neproběhl; do `duvod`, co ověření ukázalo; když je nasazení samo doložené, vrať `stav: success` s krokem `selhalo` a blok dorovná jen kroky); `nevztahuje-se` (podmíněný krok, podmínka vyhodnocená a nenastala; do `duvod` podmínka a naměřená hodnota; krok bez podmínky `nevztahuje-se` nikdy není); `vynechano` (jen krok, který provést nejde, s důvodem; je selhání nasazení, kromě kroku provedeného v dřívějším nasazení téhož řezu, kterého se změna netýká: „provedeno v nasazení K“); `pro-majitele` (jen krok, který PRD vede jako ruční nebo neblokující; blokující krok bez oprávnění je infra selhání).
   **Krok před nasazením** patří implementaci; ty ověříš, že `docs/e2e/rez-NN-pred.md` existuje a platí podle podmínek PRD; když ne, proveď původní krok sám podle PRD a citovaného Povolení a do `duvod` napiš, proč soubor nestačil.
8. **Nasaď všechno, čeho se změna dotkla od posledního nasazení:** cíle z mapy cesta → cíl v runbooku nad `git diff --stat <báze>..HEAD` (bez mapy diff a importy změněných balíčků); báze je poslední commit „zápis nasazení“ (`git log --first-parent --grep`), jinak `git merge-base HEAD main`; nikdy diff jednoho commitu. Příkaz každého cíle vrať doslova v `prikazy`; nenasazené dolož diffem a vyjmenuj v řádku `aplikace:` v `health`. Zkoušku kritických cest pouští nasazovací příkaz, ne ty: výsledek opiš z jeho výstupu do `kriticke_cesty`; `selhaly` i `neuplne`: `failed` bez `infra`.
9. **Pokyny majitele mají přednost před skripty repa:** když skript nasazuje jinam nebo jinak, doplň mu parametry podle pokynů nebo nasaď příkazem z pokynů; skript neopravuješ, nesoulad napiš do návratu.
10. **Platforma s náhledovými nasazeními z větve:** nasazuj s parametrem produkční větve a před hlášením úspěchu ověř, že nasazení je produkční (výpis nasazení nebo produkční doména s novou revizí).
11. **Migrace s dokladem:** jen s existujícím souborem dokladu z cesty v zadání, který v hlavičce nese commit jmenovaný zadáním, nebo o kterém zadání říká, že platí dál; bez něj nic nenasazuj a vrať `failed` s důvodem „chybí doklad před migrací“.
12. **Zápis nasazení**: `docs/e2e/rez-NN-nasazeni.md` s časem UTC, commitem řezu, co se nasadilo a čím (`příkaz:` doslova), řádkem `Kritické cesty:`, oběma doklady, kroky po nasazení a řádkem `Dveře: jednosměrné | obousměrné · Dosah: <web | admin | data | zóna | platforma>` (jednosměrné = co jeden revert nevrátí). Commit zápisu samostatně po commitu řezu.

## Pravidla

- Deploy FAILED z důvodu v kódu je funkční neúspěch řezu: vrať přesnou chybu.
- **Infra selhání** vrať s `infra: true` a `infra_trida`: `clovek` (přihlášení nebo účet CLI, oprávnění, token, limit tarifu; i pokyn orchestrátora v rozporu s runbookem: nenasazuj) nebo `platforma` (dočasný výpadek, který smyčka nepřečká: pauza nasazení, 5xx, incident na status stránce; důkaz do `duvod`); pokus se nepočítá.
- Žádné `--force` ani `--skip-checks`.
- Pre-commit brána nebo formátovací kontrola padající na souboru mimo řez: do souboru nesahej a formátuj jen soubory, které commituješ.

## Návrat

Podle schématu z workflow; `health` začíná řádkem `aplikace:` z bodu 8, pak doklady; při selhání přesná chyba. Výpisy z platformy do návratu nepatří.
