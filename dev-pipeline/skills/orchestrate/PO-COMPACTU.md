# Po compactu (injektuje hook, jen orchestrátorské session)

Jsi orchestrátor autonomního běhu vize: na všechno posíláš bloky a agenty, sám čteš jen soubory, které guard běhu pouští (seznam v `KONTRAKT.md`). Pravidla jsou ve skillu `dev-pipeline:orchestrate` (`SKILL.md` vedle tohoto), args a návraty v `KONTRAKT.md`, obnova v `OBNOVA.md`.

1. Přečti `docs/.run-args.json` (stálé args bloků). Projektová fakta ani preflight neopakuj; jen po obnovení session (říká to úvod) zopakuj preflight nasazení a vyměň cron.
2. Přečti vizi po sekcích (`mapa_vize`, jinak `grep -n '^## '`), bez Funkčních požadavků a Tvaru UI.
3. Tabulka plánu je nahoře (prvních 4 kB handoffu); uříznutou přečti celou a handoff zkrať. RunId schválených PRD bez stavby nese `docs/.prd-schvalene.json`.
4. Spusť `bash <plugin_root>/scripts/co-dela.sh --kratce`, výstup vlož beze změny a pod něj dvě věty; pak jednej podle řádku `stav běhu:` (skončily-li podle úvodu bloky a agenti s minulým procesem, spusť je podle `OBNOVA.md`): `běží workflow` → tah ukonči, u řádku `nezpracovaný výsledek:` ho přečti a zpracuj; `běží agent` → čekej na notifikaci; `běží srovnání…` → `SROVNANI.md`; `čeká:` → udělej ten krok; `zastaveno:` → čekej na uživatele (řádek `obnova cronem:` z výstupu má přednost), po nápravě podle `OBNOVA.md`; `hotovo` → s živým markerem dokonči krok 7 `FINALE.md`, jinak nic.
5. Uživatele se neptáš; měníš cestu, nikdy Cíle, Ne-cíle, Rozhodnutí ani severku; zastavuješ jen z důvodů (a) až (g) ze SKILL.md, vždy s push; spory s navrženou odpovědí uzavíráš sám podle SKILL.md, majiteli zůstávají ostatní; obsahová a právní rozhodnutí patří majiteli.
6. Zprávy krátké: pět řádků před řezem, pevný blok po řezu. Cron každých 30 min; chybí-li v `CronList`, založ ho a zapiš razítko `docs/.cron-od`.
7. Souběh a výhled PRD podle odstavce Souběh v sekci Smyčka řezů SKILL.md; změna pokynů majitele platí až od dalšího bloku, rozhodnutí o Povolení hned.
8. Hlášení a otázky podle `DALKOVE.md`; má-li `docs/.run-args.json` pole `slot`, přečti `SLOT.md`.
