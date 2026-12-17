# Cesta běhu: lehká a plná

Cesta je vlastnost celého běhu a určuje složení finální fáze. Nese ji řádek `cesta:` v handoffu hned pod `stav běhu:`; setup ho vzal z řádku „Cesta běhu“ ve vizi a vize bez řádku je plná. Stavba řezu je na obou cestách stejná. Lehká cesta dává bloku PRD `prd_lehke: true` a zkracuje finále. Neplést s `profil: lehký`, který zkracuje stavbu řezu bez runtime dopadu.

## Přeměření

Cestu navrhla vize z odhadu. Ty ji dvakrát přeměříš skriptem a výsledek neodhaduješ:

- **Po schválení souhrnu PRD:** `python3 <plugin_root>/scripts/cesta-behu.py prd <cwd> NN --prd-run <runId>`.
- **Po návratu stavby `hotovo`:** `python3 <plugin_root>/scripts/cesta-behu.py diff <cwd>`.

Výstup je řádek `cesta: lehká|plná · <důvody>`; kód 0 = lehká drží, 10 = plná, 2 = chyba vstupu (oprav volání; když to nejde, ber plnou a důvod zapiš). Důvod `kritické cesty: projekt seznam nemá, podmínka se neuplatní` řekni uživateli jednou za běh. Režim `diff` měří jen commitnuté změny proti `base`.

## Přechod na plnou

Na plnou přejdeš, když skript vrátí 10, a bez měření vždy, když má běh po změně plánu víc než jeden řez (dělení, řez „oprava“, mini-řez) nebo když blok PRD vrátí `lesen: true`. Přepiš řádek v handoffu na `cesta: plná (od <datum>: <důvod>)`, zapiš změnu do Změn plánu a řekni ji v nejbližší zprávě.

**Zpět na lehkou nepřecházíš nikdy;** skript nad handoffem s plnou vrací 10 bez měření. Majitel smí cestu změnit oběma směry: jeho rozhodnutí zapiš citací jako každé jiné a řádek v handoffu podle něj přepiš.

## Lehké finále

Stav `čeká: finální fáze`, pak:

1. **Kolečko jen z důvodu,** každý důvod přidá svou fázi. Bezpečnostní dosah (`bezpecnostni_dosah.ano: true` z návratu stavby, po compactu nebo s argumentem `final` z `docs/.vysledek-stavba-NN.json`; dosah určil architekt PRD nebo code-review stavby, důvod „nezjištěno“ znamená, že ho neurčil nikdo, a čtení se pouští také) přidá `"bezpecnost"`. Neprázdné `bez_review` stavby (oprava po E2E, jejíž review nevrátilo výsledek) přidá `"kolo 1"`: commit bez review nesmí odejít do main. `args-bloku.py kolecko <cwd> --doplnit '{"base": "main", "faze": [<fáze>]}'` a blok kolečka; návrat a obnova podle skillu `review-kolecko` a `OBNOVA.md`. Blokující nález, který blok neopravil, je zastavení (d). Bez obou důvodů se kolečko nepouští; bez dosahu nese zpráva „bezpečnostní čtení: bez dosahu“.
2. **Doměření:** kritéria s řádkem `**Doměří validátor:**` ve vize-spory změří ruční `e2e-verifier` jako u `k_domereni` (zadání jmenuje kritérium, běh a Povolení). Validátor se nepouští: jediný řez pokrývá všechny Cíle a pokrytí jsi ověřil při schválení PRD. FAIL doměření je mini-řez, tedy přechod na plnou: zapiš ho a pokračuj podle `FINALE.md` od kroku 1; fáze kolečka, které už proběhly v kroku 1 výše, vynech polem `faze` a FAIL kritérium oprav mini-řezem v jeho kroku 3.
3. **Sklizeň:** dopiš do `~/dev-pipeline-feedback.md` vady pipeline z návratů bloků. Agenta `dev-pipeline:pruzkum` pusť jen tehdy, když blok PRD vrátil `nove_pojmy`: připíše je do `docs/pojmy.md`. Agenti nad follow-ups, feedbackem a `CLAUDE.md` se nepouštějí. Commitni `docs/`.
4. **Zpráva, úklid a merge** podle kroků 6 až 8 ve `FINALE.md`, včetně zelené brány před merge.

Vady čitelnosti z E2E a nálezy review řezu se na lehké cestě neopravují a mini-řez nezakládají: zůstávají ve follow-ups, zpráva vypíše položky vzniklé v běhu a vezme je údržbový běh. Sken `claude-security` jen podle hlavičky vize nebo na žádost, jako v plném finále.
