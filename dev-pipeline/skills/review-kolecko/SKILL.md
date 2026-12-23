---
name: review-kolecko
description: Závěrečné review kolečko nad diffem celé vize jako jeden Workflow blok-kolecko (thermo, code-review, dluh z follow-ups, bezpečnost, nasazení a E2E, závěr) a recept na sken claude-security jen na vyžádání. Spouští orchestrátor ve finální fázi, nebo uživatel nad větší sérií změn.
disable-model-invocation: true
---

# Review kolečko: plný závěrečný audit

Patří do finální fáze vize nebo nad větší sérii změn na výslovnou žádost uživatele; na jeden řez jen s `faze` (lehké finále pouští jen bezpečnost, `../orchestrate/CESTA.md`): thermo i code-review proběhly v bloku stavby. Celé kolečko je **jeden Workflow blok** `<plugin_root>/workflows/blok-kolecko.js`: pořadí fází, stropy oprav, brány a commity jsou v jeho kódu (přehled v `../orchestrate/KONTRAKT.md`, sekce Bloky). Ty ho spustíš, počkáš na notifikaci a zpracuješ návrat; žádný report nečteš.

## Jediný krok

Handoff `stav běhu: běží workflow blok-kolecko (task <id>)`, args do souboru a spusť:

```
python3 <plugin_root>/scripts/args-bloku.py kolecko <cwd> --doplnit '{"base": "main"}'
Workflow({ name: "dev-pipeline:blok-kolecko", args: { cwd, plugin_root, args_file: "docs/.kolecko.json" } })
```

Stálá pole načte blok z `docs/.run-args.json`; `base` je `main`, jiný jen na výslovné zadání. V běhu skript přidá `dluh: "beh"` s `od_commitu`: vlna dluhu bere jen položky follow-ups vzniklé v běhu, starší patří údržbovému běhu (`../orchestrate/UDRZBA.md`); bez pole bere blok všechny. `faze` v `--doplnit` vybere fáze z `thermo`, `kolo 1`, `dluh`, `bezpecnost`; s ním se nasazuje a měří E2E jen po opravě, která změnila strom. Mimo běh (bez `docs/.run-args.json`) předej args celé ve volání. Workflow běží na pozadí; tah ukonči.

## Co přijde zpět

Návrat pod 6 000 znaků: `vysledek` (`hotovo` | `selhalo` s `faze`, `detail`, `obnova_od`, u `deploy-infra` navíc `infra: true` | `zastaveno` s `faze: deploy-odklad` a `nejdriv`, s `faze: ceka-na-slot`, `faze: srovnat-main`, nebo `faze: agenti`), `thermo {nalezu, blokeru, opraveno}`, `review.kolo1 {nalezu, blokujicich, fix_agentu}`, `dluh {polozek, opraveno, odmitnuto, uz_vyreseno, varek, bez_testu, citelnost {polozek, opraveno, zbyva}}` (`zbyva` = čitelnost, která zůstala ve follow-ups, `null` = sběr čitelnosti neběžel; `bez_testu` = opravy chování odmítnuté, protože k nim nešel napsat test), `security {nalezu, blokujicich, commity}`, `verify`, `deploy`, `kriticke_cesty`, v projektu se slotem `slot` a `snimky_pocet`, `e2e` (počty a seznamy kritérií jako u stavby), `kontroly_docs`, `commity`, `chybejici_commity`, `rozhodnuti`, `spory`, `kandidati_minirezu` (`[{polozka, duvod}]`), v údržbě `jen_testem`, `review_passed`, `predavky`; seznamy jen počtem s `vysledek_soubor: "docs/.vysledek-kolecko.json"`.

- **Počty do zprávy** jedním blokem: thermo N/B · kolo 1 N nálezů, F fix agentů · dluh N opraveno, čitelnost N z M · bezpečnost N nálezů, C commitů · E2E pass/celkem · commity kolečka. Nálezy nepřevyprávěj; follow-upy a odmítnuté zapsal závěr bloku.
- **`rozhodnuti`** (vadná kritéria, `prostredi`, kritéria, jejichž data Povolení vyrobit nedovoluje) zpracuj podle sekce Otázky pro majitele ve skillu orchestrate: do vize-spory s navrženou odpovědí, běh jede podle návrhu; záznam, který smíš uzavřít, uzavři sám, do dotazníku sekce Rozhodni jde jen to, co mění Cíl, Ne-cíl, Rozhodnutí, Povolení nebo mantinel, a právní či obsahové věci.
- **`review_passed: true`** = marker `docs/.review-passed` existuje. `false` nebo `selhalo`: řekni uživateli fázi a detail; zastavení (d) platí, když v nasazeném kódu zůstal blokující bezpečnostní nález. `faze: deploy` po bezpečnostní opravě z E2E: oprava zůstala necommitnutá a půjde do commitu obnovy, jmenuj ji. `deploy-infra` je zastavení (g), `deploy-odklad` cron na `nejdriv`, `ceka-na-slot` podle `../orchestrate/SLOT.md`, `srovnat-main` podle `../orchestrate/SROVNANI.md`; obnova podle `../orchestrate/OBNOVA.md` (kolečko ve dvou krocích).
- **Přeskočená fáze** vrací `null`; `deploy.stav` a `e2e.vysledek` `nevztahuje-se` znamená, že s `faze` žádná oprava strom nezměnila (při obnově se nasazuje a měří vždy). `selhalo` s `faze: dluh` (oprava dluhu bez testu; v údržbě i blokující nález po review várky, detail „review várky: …“): várka není commitnutá, její opravy blok odložil do patche (`zastavena_varka`) a strom vrátil. Obnova s `od_faze` doslova z `obnova_od` (`dluh`, nebo `dluh:odlozit`, když odložení neprošlo) várku zopakuje nad čistým stromem; planý nález review vyvrať v `obnova.pokyn_orchestratora`. `kontroly_docs` (porušení kontrol projektu nad docs, která závěr neopravil) jmenuj ve zprávě.
- **`chybejici_commity`** neprázdné: závěr nenašel v gitu hlášený bezpečnostní commit; řekni to ve zprávě. `spory` jednou odrážkou do handoffu.

## Fallback

Jen když Workflow tool v session není: projdi fáze ručně ve stejném pořadí přes agenty pluginu (thermo, code-review po balíčcích, dluh přes `scripts/follow-ups.py`, bezpečnost, deploy, E2E, závěr; po každé opravě `verify`), reporty do `docs/reviews/kolecko-*.md`, commity `kolecko: <fáze>` přes `dev-pipeline:deploy` v režimu commit-only, a zapiš záznam `SELHALO` do `~/dev-pipeline-feedback.md`. Tichá ruční náhrada bez záznamu je nejhorší varianta.

## Sken claude-security (jen na vyžádání)

Sken pluginem `claude-security` není součást kolečka. Spouští se výhradně, když hlavička vize nese `bezpecnostni_sken: changes` nebo `codebase`, nebo o něj uživatel výslovně požádá; pouští ho orchestrátor přímo přes `Workflow`, nikdy přes subagenta. Recept je v `SKEN.md` v tomto adresáři, čti ho až při skenu.

## Pravidla

- Žádná fáze review se nepřeskakuje, protože minulá nic nenašla; drží to kód bloku. Fix agenti kolečka necommitují, commitují jen kroky commitu a deploye po zelené bráně.
- Nález je pro fix agenta hypotéza; oprava neobchází podstatu (žádný suppress, ignore, quick fix); sporný nález jde do journalu jako vědomé rozhodnutí, nebo do `rozhodnuti`, když mění vizi.
- Bezpečnostní nálezy se opravují hned, i pre-existing mimo diff. Žádné plošné přestavby na konci vize: co je velké jako řez, je follow-up `[nápad]`.
