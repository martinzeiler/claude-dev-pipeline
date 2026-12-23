---
name: povyseni
description: Povýšení větve ze zkušebního slotu na produkci jako zvláštní schválený krok - plán nástrojem projektu, otázka svolení majiteli, zápis a ověření produkce. Spouštět promptem `/dev-pipeline:povyseni --slot <slot>` ve složce, kde běh skončil.
disable-model-invocation: true
---

# Povýšení: větev ze slotu na produkci

Běh skončil nasazením na zkušební slot a větev vize čeká. Tenhle krok ji sloučí do `main` a nasadí na produkci: nástrojem projektu a jen se svolením majitele. **Nic jiného neděláš:** žádná oprava kódu, žádný commit do větve, žádné nasazení vlastním příkazem. Co plán nepustí, ohlásíš a skončíš; pokyny z posledního řádku nástroje předáš majiteli (jediná výjimka je v kroku 5).

Kořen pluginu: dvě úrovně nad tímto souborem. Krok vede `python3 <plugin_root>/scripts/povyseni.py <příkaz> <cwd> …`, soubory pro čtenáře mimo session `python3 <plugin_root>/scripts/dalkove.py <příkaz> <cwd> …` (obojí `--help`; pouštěj mimo sandbox, nástroj projektu potřebuje síť a přihlášení). Session ke složce `docs/.dalkove/` přihlásil hook při promptu `/dev-pipeline:povyseni`; stav tahu zapisuje při konci tahu sám, odpověď z vlákna přijde jako kontext po řádku `dalkove: odpoved <NNNN>`.

## Postup

1. **Kde a co.** Pracovní složka je ta, ve které běh skončil: větev vize, čistý strom. Slot je z argumentu `--slot`, jinak z držení (`dalkove.py slot stav <cwd>`). Když běh ještě neskončil (existuje `docs/.orchestrator-run`), řekni to a skonči. Z CLAUDE.md projektu vezmi příkaz povýšení, příkaz kontroly (doklad pro commit), příkaz uvolnění slotu a postup ověření produkce. Bez příkazu povýšení v CLAUDE.md skonči s tím, co chybí.
2. **Plán:** `povyseni.py plan <cwd> --prikaz '<příkaz povýšení bez přepínačů slotu, zprávy a zápisu>' --zprava-text '<zpráva sloučení: vize <slug> a jednou větou, co přináší>' [--slot <slot>]`. Plán nic nemění a hlášení druhu `povyseni-plan` zapíše skript.
   - **Kód 10, větev není srovnaná s hlavní:** hlášení a stav zapsal skript. Uživateli napiš řádek `srovnani: …` a co dál: u `ceka` a `zastaveno` nový plán, až hlavní větev nebude napřed; jinak větev srovná prompt `/dev-pipeline:orchestrate srovnani` v nové session téže složky, pak přijde nový plán a nová otázka svolení. Skonči.
   - **Kód 5, plán neprošel:** přečti konec `docs/.dalkove/povyseni/plan.txt`. Chybí-li jen doklad kontroly pro commit (úklid běhu přidal na větev commit dokumentů), pusť příkaz kontroly projektu na pozadí a po zelené plán zopakuj. Cokoli jiného (špinavý strom, slot nenese větev, červená kontrola) nenapravuješ: `dalkove.py hlaseni <cwd> --druh zastaveni` s řádkem nástroje a tím, co je třeba udělat, `dalkove.py stav <cwd> zastaveno --duvod vada` a skonči.
3. **Otázka svolení:** `povyseni.py otazka <cwd> --udeluje '…' --udeluje '…'`, položky podle plánu: sloučení větve do `main`; nasazení jmenovaných aplikací na produkci; zápisy zkoušek na produkci, které nástroj nebo postup projektu po nasazení dělá; push `main`; a každý krok pro majitele po povýšení, který po nasazení provedeš ty (vytáhne je agent `dev-pipeline:pruzkum` z `docs/prd/` řezů běhu a z `docs/zaverecna-zprava.md`). Totéž napiš prózou do terminálu a tah ukonči. Svolení dává jen majitel (oprávnění `produkce`); jinou odpověď hook nepřijme a otázka zůstane otevřená.
4. **Po odpovědi:**
   - **klíč `ano`** → `povyseni.py zapis <cwd>` **na pozadí** a mimo sandbox: trvá desítky minut, skript pustí nástroj jen s platným svolením a jen nad commitem plánu. Tah ukonči, výsledek přijde notifikací. Kód 10 vyřiď podle kroku 2.
   - **klíč `ne`** → hlášení `zprava` (svolení neuděleno, větev zůstává na slotu) a `dalkove.py stav <cwd> zastaveno --duvod povoleni`.
   - **text bez klíče** (podmínka, dotaz) → zápis nepouštěj, skript by ho odmítl. Odpověz hlášením `zprava`; změnilo-li se, co se má povýšit, nebo má-li svolení zaznít znovu, začni novým plánem a novou otázkou.
5. **Podle výsledku zápisu** (řádky `výsledek:` a `řádek:` výstupu):
   - **`hotovo`** → ověř produkci postupem z CLAUDE.md projektu (ověření, které není jeden příkaz, dej agentovi `dev-pipeline:e2e-verifier` se zadáním jen pro čtení) a proveď kroky po povýšení v rozsahu svolení. Pak `dalkove.py hlaseni <cwd> --druh zaver` (co je na produkci, čím je to ověřeno, řádek nástroje, co zbývá majiteli, slot zůstává obsazený do jeho pokynu) a `dalkove.py stav <cwd> hotovo`. Větev už neexistuje a složka smí stát na odpojeném `main`: nic nepřepínej.
   - **`hotovo-push-selhal`** → produkce nasazená je: totéž, a hlášení navíc nese pokyn z řádku (pushnout `main` ručně). Sám nepushuješ.
   - **`castecne`, `zastaveno`, `neznamy`** → hlášení a stav zapsal skript. Řádek `srovnani: …` vyřiď jako kód 10. Pokyny z řádku neprováděj a nic neopakuj; uživateli napiš řádek doslova a skonči. Jediná výjimka: nese-li řádek příkaz téhož nástroje, který vrátí nepushnuté sloučení, pusť ho beze změny mimo sandbox a jeho konec (`vraceni: hotovo|zastaveno · …`) přidej do zprávy; při `zastaveno` se `main` nevrací a oprava jde z něj. Příkaz neskládej a `main` přes git sám nevracej.
   - **`bezi`** (kód 6) → nástroj běží déle, než krok čeká, a běží dál; nic se nezapsalo. Pusť `povyseni.py zapis <cwd>` znovu na pozadí: nic nespustí, počká na konec nástroje a vyhodnotí ho.
6. **Uvolnění slotu** až na další pokyn majitele, příkazem uvolnění z CLAUDE.md projektu; po něm hlášení `zprava`.

## Pravidla

- **Zápis nejvýš jednou na plán.** Nástroj běží oddělený od session: zastavení úlohy na pozadí ani pád session ho neukončí. Po pádu nebo restartu `povyseni.py stav <cwd>` řekne, kde krok stojí; další `povyseni.py zapis <cwd>` nástroj podruhé nepustí, na běžící počká a jeho výstup vyhodnotí.
- **Změnila-li se větev po plánu, svolení neplatí:** nový plán a nová otázka.
- **Souhlas kolegy povýšení nespouští.** Smí vést k plánu a k otázce; svolení dává majitel.
- **Odpověď napsaná přímo v terminálu:** `dalkove.py odpoved-terminal <cwd> <NNNN> --klic ano` (nebo `ne`).
- Otázka na majitele mimo svolení (chybí údaj) je `dalkove.py otazka <cwd> --druh fakta`; tah bez otázky a bez úlohy na pozadí hook jednou vrátí.
