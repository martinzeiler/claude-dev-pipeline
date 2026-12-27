# Srovnání s hlavní větví

Mezitím se povýšil jiný běh a bez jeho commitu brána projektu větev nikam nepustí. Srovnáváš sám bez ptaní, když `args-bloku.py` skončí kódem 7, blok vrátí `faze: "srovnat-main"`, skončí kolo připomínek nebo přijde prompt `srovnani`. Dokud běh na připomínky čeká, nesrovnávej: lidem by se výsledek na slotu změnil pod rukama.

Skript `python3 <plugin_root>/scripts/srovnani.py <stav|zacni|dokonci|zahod> <cwd>` (mimo sandbox, `--help`) složí `docs/` a přes nástroj projektu přečísluje migrace; ručně na ně nesahá nikdo, jen na místa, která vypíše k posouzení. `zacni` a `dokonci` commitují přes bránu projektu, pouštěj je na pozadí (`stav běhu: běží srovnání s hlavní větví`); dokud `zacni` běží, do `docs/` nepiš. Kde srovnání stojí, řekne `stav`, i po compactu.

## Prompt `srovnani` po konci běhu

Místo Setupu skillu: `bash <plugin_root>/scripts/orchestrate-setup.sh --srovnani` samotný na pozadí, pak přečti handoff a z vize Cíle a Rozhodnutí, založ cron a ověř hlídač limitu (bod 7). Stálé args zůstaly na disku. Pak `stav`: `nic` → krok 7 `FINALE.md`, `neovereno` → ověření, jinak Postup.

## Postup

1. **`zacni`.** `nic` = větev je srovnaná. `ceka` = hlavní větev nese nepushnutý kód (běží povýšení, nebo oprava čeká na nasazení): `stav běhu: zastaveno: hlavní větev není pushnutá (obnova cronem)` a jednorázový `CronCreate` na nový pokus za ~10 min; nese-li řádek pokyn pro majitele, jednou hlášení `zastaveni` a push s celým řádkem a dál pokus po 30 min. `zastaveno` kvůli kolizi migrací bez příkazu projektu je zastavení (g), jinak jednej podle řádku.
2. **`konflikty`** a místa k posouzení řeší `dev-pipeline:slouceni` bez commitu, `stav běhu: běží agent slouceni <role> (task <id>)`. Zadání: role, `<cwd>`, `<plugin_root>`, cesta k `TVAR-DOKUMENTU.md`, u nástupce předávka. Kdo je na řadě, říká řádek `postup:`; po každém návratu, compactu, restartu i pádu agenta pusť `stav` a spusť jen to, co jmenuje a co ještě neběží:
   - **jeden agent**, nebo jen místa k posouzení → role `vše`;
   - **rozbor** (i s vadami) → role `rozbor`;
   - **na řadě <id, …>** → každé id svého agenta, všechny jednou zprávou;
   - **střet s vizí**, i vrácený agentem → ostatní běžící agenty `slouceni` nejdřív zastav (`TaskStop`), pak `zahod` a zastavení (a) s oběma záměry a otázkou. Po odpovědi `zacni` a rozhodnutí do zadání.
3. **Kontrola** jen před stavbou nebo finále a jen při konfliktu, kolizi migrací nebo souborech změněných oběma stranami: `dokonci --bez-commitu`, agent `dev-pipeline:verify` s příkazem `kontrola` ze stálých args (bez něj testy a typecheck projektu) nad necommitnutým stromem; červenou opraví `fix`. Jinde ji změří brána ověření.
4. **`dokonci`** commitne a po kolizi migrací obnoví databázi slotu. Co selhalo, řekne řádek; opakované volání to dodělá.
5. **Dál podle toho, kde běh stál:**
   - kód 7 → args slož znovu a spusť blok, výsledek změří běh sám;
   - `srovnat-main` → obnova bloku s `od_faze` z `obnova_od` (`OBNOVA.md`);
   - konec kola připomínek nebo prompt `srovnani` → ověření.

   Krok 7 `FINALE.md` smí začít, až `stav` vrátí `nic`; `neovereno` vede na ověření i po obnoveném kolečku.

**Ověření:** `args-bloku.py kolecko <cwd> --srovnani` a blok kolečka: review jen souborů v konfliktu a změněných oběma stranami, brána, nasazení na slot a E2E řezů, na které změny z hlavní větve dosáhly. Návrat, zastavení a obnova jako u kolečka, seznamy v `docs/.dalkove/vysledek-srovnani.json` (když ho závěr nezapsal, `stav` dál vrací `neovereno`: obnov blok od fáze `zaver`). Po `hotovo`: byl-li konflikt v kódu, znovu hlášení `slot` a otázka `pripominky` (`SLOT.md`), jinak krok 7 `FINALE.md`.

**Zpráva:** nejbližší hlášení, zpráva uživateli a sekce Zastavení a obnovy řeknou, který běh z hlavní větve přišel, co bylo v konfliktu a co se znovu měřilo. Svolení k povýšení dané před srovnáním neplatí.
