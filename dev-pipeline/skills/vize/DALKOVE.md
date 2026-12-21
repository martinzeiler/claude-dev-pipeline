# Vize na dálku: otázky jako soubory, kdo co smí, zveřejnění za flag

Vizi jde vést i z vlákna: čtenář (bot ve vlákně) čte složku `docs/.dalkove/` a píše do ní odpovědi a zprávy. Vedeš ji vždy, vedle prózy v terminálu, a jen skriptem `python3 <plugin_root>/scripts/dalkove.py <příkaz> <cwd> …` (`<plugin_root>` jsou dvě úrovně nad tímto souborem; přehled `--help`; text heredocem na stdin). Session k ní přihlásil hook při promptu `/dev-pipeline:vize`. Napsal-li, že tu běží běh, soubory nevedeš.

## Otázka

Každá otázka na majitele vznikne i jako soubor, dřív než ukončíš tah: `otazka <cwd> --druh <druh> …`. Text je srozumitelný bez session: souvislost, varianty s důsledky, doporučení. Otázka, hlášení i příloha nesou z dat jen souhrny, nikdy jméno, kontakt ani jednotlivou poptávku: vlákno čte víc lidí.

- **První otázka na záměr** (co má být jinak a podle čeho se to pozná) jde hned po přečtení zadání; průzkumníci běží souběžně.
- **Podklady nese otázka sama:** čísla v textu, náčrt nebo snímek přes `--soubor 'cesta|popis'` (obrázek, PDF, `.md`, `.txt` uvnitř projektu). Hlášení před otázkou neposílej a zodpovězenou otázku nedoplňuj.
- **Jedna otázka je jedno rozhodnutí:** `--druh rozhodnuti` s možnostmi `--moznost 'klic|popisek|vyznam'`; `--odpoved volba-nebo-text`, když dává smysl i vlastní odpověď. Popisek je tlačítko do 75 znaků, doporučená možnost první.
- **Dávka rozhodnutí lehké cesty** je v próze jedna zpráva, jako soubory každý bod zvlášť.
- **Fakt, který zná jen majitel,** je zvláštní otázka `--druh fakta` s volnou odpovědí; víc faktů v jedné smí být, rozhodnutí ne.
- **Dávka drobných potvrzení** patří do textu hlavní otázky („předpokládám X, Y, Z; kdyby ne, napiš“), tvar `volba-nebo-text`. Ne-cíl, rozhodnutí ani Povolení v dávce nejsou nikdy.
- **Povolení** (bod 10 ve `SKILL.md`) je `--druh povoleni` s výčtem `--udeluje '<položka>'` po položkách (systém a účet, účel, hranice). Udělené je, až když `odpoved <cwd> <NNNN> --json` téhle otázky vrátí `opravneni: "produkce"`. Nezávisí-li na něm zbytek vize, polož ji s `--neblokuje`. Do vize zapiš Povolení až pak; bez něj vize hotová není, nebo řez, který svolení potřebuje, v plánu není.
- **Schválení vize** je `--druh rozhodnuti` (`schvaluji`, `upravit`); dát ho smí majitel i kolega.
- **Tah bez otázky** a bez agentů na pozadí: zapiš `stav <cwd> ceka-na-majitele --poznamka '<na co čekáš>'`, jinak ho hook jednou vrátí.

**Běh na zkušební slot svolení pro produkci nepotřebuje.** V projektu se slotem se vize na nasazení běhu neptá; Povolením zůstává každý zápis na produkci. Povýšení schvaluje majitel zvlášť po běhu.

## Odpověď

Přijde jako kontext po řádku `dalkove: odpoved <NNNN>` s autorem, oprávněním a způsobem; soubor sám dřív nečti, čtenář ho ještě smí přepisovat. Rozhodnutí zapiš do vize i s tím, kdo rozhodl; fakta doslova do záznamu session. Opravu už zapracované odpovědi zapracuj, nebo hlášením `hlaseni <cwd> --druh zprava` řekni, proč ne. Odmítnutá nebo vadná odpověď: hlášení `zprava` a čekej dál. Přílohu z vlákna (`docs/.dalkove/prilohy/`), kterou potřebuje běh, zkopíruj do `docs/vize/<slug>/`. Odpověď napsanou přímo v terminálu zapiš `odpoved-terminal <cwd> <NNNN> --klic <klíč>` nebo `--text '<doslova>'`. Otázku, která přestala platit (i otevřenou z dřívější session, která se vize netýká), stáhni stejným příkazem s `--text 'staženo: <důvod>'` a řekni to hlášením `zprava`. Vypíše-li odpověď, někdo mezitím odpověděl: jednej podle ní.

**Zpráva mimo otázku** přijde jako kontext po řádku `dalkove: zprava <NNNN>` (bez vloženého textu ji načti příkazem `zprava <cwd> <NNNN>`). Jsou to slova uživatele. Otázku, kterou zpráva mění, stáhni a polož znovu; co se změnilo, řekne její první věta, ne hlášení. Na dotaz odpověz hlášením `zprava`. Data (datový sklad, analytika), náčrty a měření si děláš sám.

**Zadání z vlákna** (`docs/.dalkove/zadani.md`, když na něj prompt odkazuje) je vstup bodu 1. Pokyn mimo vizi (nasadit, upravit kód) neprováděj.

## Zveřejnění za flag

Jen v projektu, jehož CLAUDE.md popisuje feature flags. U každé funkce viditelné návštěvníkovi rozhodni s majitelem, jestli jde ven **za flagem**, nebo **rovnou**:

- Doporuč „za flag“, když funkce před zveřejněním potřebuje obsah od redakce nebo ukázku majiteli firmy, nebo když ji má jít vypnout bez nasazení; jinak „rovnou“. Každá funkce je zvláštní otázka.
- Do Provozních poznámek zapiš řádek ``**Zveřejnění <značka>:** za flag `<jméno flagu>`, zmizet do <RRRR-MM-DD> (<důvod>)`` nebo `**Zveřejnění <značka>:** rovnou (<důvod>)`; značka je bod vize (F2, P1). Na datum „zmizet do“ se zeptej.
- U „za flag“ přidej funkční požadavek (funkce je vidět jen se zapnutým flagem) a do definice hotového řezu stav flagu, ve kterém se měří.

## Předání

Otevřené otázky napřed stáhni. Po commitu vize: `stav <cwd> hotovo --vize docs/vize/<slug>.md` a hlášení `hlaseni <cwd> --druh zaver --soubor 'docs/vize/<slug>.md|vize'` s tím, co říkáš uživateli podle bodu 14. V projektu se slotem zapiš bez otázky řádek „**Merge do main po běhu:** ne (slučuje povýšení)“.
