# Projekt se zkušebním slotem

Projekt se slotem má zkušební prostředí (slot) a nasazovací nástroje s bránou. Běh v něm nasazuje na slot, na produkci nesahá a větev vize do `main` neslučuje: na produkci jde větev až krokem povýšení (skill `povyseni`), zvlášť a jen se svolením majitele. Projekt bez slotu se tímto souborem neřídí; stejně tak projekt s `deploy_mode: "commit-only"`, kde běh nenasazuje nikam.

## Setup

- **Rozpoznání (bod 5):** z CLAUDE.md projektu vezmi navíc cestu k tabulce slotů (soubor JSON, jméno slotu → adresy), příkaz stavu slotu (jméno slotu se připojí za něj; poslední řádek výstupu `slot: volny|obsazeny · …`), vzor cesty dokladů nasazení slotu se zástupkou `<slot>`, příkazy rezervace slotu, příkaz přečíslování migrací a příkaz obnovy databáze slotu, má-li je. Bez tabulky nebo bez příkazu stavu projekt slot nemá.
- **Stálé pole (bod 6):** do `docs/.run-args.json` přidej `"slot": {"tabulka": "…", "stav": "…", "doklad": "…", "jmeno": "…", "rezervuj": "…", "pust": "…"}`. `jmeno` jen tehdy, když prompt běhu nese `slot=<jméno>` (slot určil ten, kdo běh spouští); bez něj vezme běh první volný v pořadí tabulky. `rezervuj` a `pust` jsou příkazy projektu bez jména slotu a větve (`node …/slot.mjs rezervuj`); projekt bez rezervace je nemá. Pro srovnání s hlavní větví (`SROVNANI.md`) přidej `"srovnani": {"precislovani": "…", "obnova_slotu": "…"}`, příkazy bez `--zapis` a bez jména slotu. Jména slotů ani nástrojů si nedomýšlej. `app_pristup` nese i přístup za přístupovou bránu slotu podle CLAUDE.md projektu.
- **Preflight** slot jen čte příkazem stavu; obsazený slot řekni uživateli jednou větou, běh nestojí. S klíčem `rezervuj` ber slot hned po preflightu sám (`python3 <plugin_root>/scripts/dalkove.py slot vezmi <cwd>` mimo sandbox): kód 4 znamená, že volný není, uživateli řekni, kdo je drží, a pokračuj, kód 2 mu řekni taky. Jinak a po neúspěchu ho bere agent nasazení před prvním nasazením, u řezu s dokladem před migrací už agent dokladu (týž příkaz; doklad je z dat slotu, ne z produkce). Běh ho drží do povýšení nebo do zahození větve; mezi řezy ho nevrací. Držený slot a jeho adresy vypíše `python3 <plugin_root>/scripts/dalkove.py slot stav <cwd>`.

## Smyčka řezů

- **Výhled PRD běží jako jinde** (SKILL.md, Souběh). Blok PRD píše dokumenty řezu do gitignorované složky `docs/.vyhled/`, protože nasazení na slot chce čistý strom; `args-bloku.py stavba` je před stavbou přesune do `docs/`, starší verzi odloží a cesty v args srovná; rukou nic nepřesouvej. Kód 6: běží jiná stavba; kód 2 řekne, který dokument nesedí. Spory řezu do té doby čti a uzavírej v `docs/.vyhled/vize-spory.md`.
- **Dokud blok stavby nebo kolečka běží, nepiš do sledovaných souborů** (handoff po zápisu stavu bloku, vize-spory, follow-ups): odlož to na návrat. Rozhodnutí majitele, které odklad nesnese, zapiš přes `args-bloku.py rozhodnuti` (soubor sledovaný není) a citaci do vize-spory doplň po návratu.
- **Kroky na pozadí** smějí psát jen do gitignorovaných složek.
- **Agentům, kterým dáváš přístup do běžící aplikace sám** (validátor, ruční `e2e-verifier`, doměření), jmenuj adresy slotu a přístup podle `app_pristup`; produkce slouží jen ke čtení jako srovnání.
- **Čekání na slot:** návrat `zastaveno` s `faze: "ceka-na-slot"` → `stav běhu: zastaveno: čeká na slot (řez NN)`, do Poznámek pro navázání run ID, `pokusy`, `obnova_od` a `args_file`, hlášení `zastaveni` s důvodem z `detail`, push; bez otázky a bez cronu. Na pokyn uživatele nebo na řádek `dalkove: pokracuj` od čtenáře (slot je volný) obnova s `od_faze` z `obnova_od` návratu (`deploy`, u řezu s dokladem `doklad`); odpovědí na otázku ten řádek není.
- **Krok jen pro produkci** vede PRD jako krok pro majitele po povýšení: běh ho neprovádí, zpráva a hlášení ho jmenují.

## Finále na slotu

Kroky podle cesty (`FINALE.md`, `CESTA.md`) až po závěrečnou zprávu. **Krok Merge do main se neprovádí** a úklid přijde až po kole připomínek:

1. **Hlášení `slot`** po závěrečné zprávě: `hlaseni <cwd> --druh slot --snimky-z-vysledku --adresy-slotu --soubor 'docs/zaverecna-zprava.md|závěrečná zpráva běhu'` (druhé kolo nese jen nové snímky). Text: co je na slotu nasazeno a **co zkusit**, tedy kritéria řezů lidskou řečí jako kroky („otevři…, klikni…, má se stát…“) bez značek; pak co běh neudělal a kroky pro majitele po povýšení.
2. **Otázka `pripominky`:** `otazka <cwd> --druh pripominky`, text „Připomínky k výsledku na slotu <slot>. Bez připomínek běh skončí a čeká se na povýšení.“ Handoff `stav běhu: zastaveno: čeká na připomínky ke slotu <slot>`, push a tah ukonči.
3. **Odpověď s připomínkami** (smí nést bloky `[jméno, čas]` od víc lidí): každou připomínku zařaď. Oprava uvnitř vize je mini-řez (PRD `prd_lehke: true`, stavba `max_pokusu: 1`, `hypotezy` nesou připomínku doslova i s autorem; připomínky jedné oblasti spolu) a na slot ji nasadí blok. Připomínka, která mění Cíl, Ne-cíl nebo Rozhodnutí, je zastavení (a). Připomínka nad rámec vize jde do follow-ups jako `[nápad]` a hlášení řekne, že patří do další vize. Po mini-řezech pusť znovu `zprava.py`, commitni a pokračuj bodem 1 (nové hlášení jmenuje, co se z připomínek zapracovalo a co ne) a bodem 2.
4. **Konec kola:** odpověď s klíčem `bez-pripominek`, nebo text, který žádnou připomínku nenese. Pusť `python3 <plugin_root>/scripts/srovnani.py stav <cwd>` mimo sandbox: cokoli jiného než `nic` → `SROVNANI.md`. Po `nic` krok 7 `FINALE.md`; hlášení `zaver` navíc řekne větev, commit a že slot drží výsledek do povýšení (spouští ho prompt `/dev-pipeline:povyseni --slot <slot>` v nové session téže složky, kde leží doklady slotu, a potřebuje svolení majitele).

Údržbový běh a argument `final` se řídí stejně.

## Zahození běhu

Jen na pokyn uživatele: `dalkove.py slot pust <cwd>` vrátí slot i jeho rezervaci (řádek `pozor:` řekne, co zrušit ručně), pak úklid z kroku 7 `FINALE.md` bez závěrečné kontroly. V hlášení `zaver` řekni, že nasazený kód větve drží slot obsazený, dokud ho majitel neuvolní nástrojem projektu.
