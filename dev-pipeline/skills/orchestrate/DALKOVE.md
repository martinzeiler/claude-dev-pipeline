# Řízení na dálku: stav, otázky, odpovědi a hlášení jako soubory

Běh jde sledovat a řídit i z vlákna: čtenář (bot ve vlákně) čte složku `docs/.dalkove/` a píše do ní odpovědi a zprávy. Vedeš ji vždy, vedle prózy v terminálu, pushe a handoffu, a jen skriptem `python3 <plugin_root>/scripts/dalkove.py <příkaz> <cwd> …` (přehled `--help`; text otázky a hlášení heredocem na stdin). Session k ní přihlásil hook při promptu `/dev-pipeline:orchestrate`.

## Stav tahu

Nezapisuješ ho. Při každém konci tahu ho hook přepíše z řádku `stav běhu:` handoffu: `běží…` čeká na agenty, `zastaveno…` čeká na majitele (je-li otevřená otázka), jinak je zastaveno, `hotovo` je hotovo. Strojový důvod zastavení čte z textu řádku: písmeno `(a)` až `(g)` a slova `čeká na slot`, `limit`, `odklad`, `výpadek`, `připomínk`, `setup`. Řádek proto piš tvarem ze `SKILL.md`, `OBNOVA.md` a `SLOT.md`. Sám deklaruješ jen `stav <cwd> hotovo` při úklidu, po smazání markeru.

## Hlášení

Co má jít do vlákna, zapiš příkazem `hlaseni <cwd> --druh <druh>`. Text je markdown pro člověka, který session nevidí: značky s názvem, žádný odkaz na soubor, který nepřikládáš. Jméno, kontakt ani jednotlivá poptávka do něj nepatří, ani na snímku.

| Druh | Kdy | Text |
|---|---|---|
| `start` | konec Setupu | pět řádků z bodu 8 Setupu |
| `prubezne` | po každém řezu | první řádek je věta pro vlákno: co je nově nasazené a co jde zkusit (jde tam jen on a odkazy), pod ním pevný blok po řezu; se slotem `--adresy-slotu` |
| `zprava` | záznam „Měl bys vědět“; odpověď na zprávu z vlákna; odpověď, kterou jsi nepřijal; oprava odpovědi po zpracování | dvě až čtyři věty |
| `zastaveni` | každé zastavení, i odklad, výpadek, limit účtu a čekání na slot | co se stalo, proč, na co a na koho se čeká; u obnovy cronem čas |
| `slot` | výsledek na zkušebním slotu | podle `SLOT.md` |
| `zaver` | konec běhu, po úklidu a merge | stav Cílů větou na Cíl, co je nasazeno a kde, kolik položek čeká v sekci Rozhodni; `--soubor 'docs/zaverecna-zprava.md|závěrečná zpráva běhu'` |

Kontrola cronem hlášení není. Příloha je soubor uvnitř projektu (obrázek, PDF, `.md`, `.txt`); víc než deset souborů skript rozdělí do navazujících hlášení sám.

## Otázky

Ptáš se jen zastavením z uzavřeného seznamu. Zastavení (a) až (g) čeká na majitele, proto ho zapiš i jako otázku, dřív než ukončíš tah:

- `otazka <cwd> --druh rozhodnuti --odpoved volba-nebo-text --moznost 'klic|popisek|vyznam' …`; text nese, co se stalo, proč a co doporučuješ. **Jedna otázka je jedno rozhodnutí;** fakt, který ti chybí, je zvláštní otázka `--druh fakta`.
- Popisek možnosti je tlačítko: nejvýš 75 znaků, sloveso a předmět („Rozdělit řez 4 na dva“). Co volba spustí, patří do `vyznam`. Doporučená je první.
- **(e) zápis mimo Povolení** je `--druh povoleni` s výčtem `--udeluje '<položka>'` po položkách (systém, účet, operace, účel). Svolení je udělené, až když `odpoved <cwd> <NNNN> --json` téhle otázky vrátí `opravneni: "produkce"` a klíč `ano`; jinak ho dát nejde.
- Zastavení, které nečeká na rozhodnutí (odklad, výpadek, limit účtu, čekání na slot), otázku nemá.

Otázky, kvůli kterým běh nestojí (vize-spory, sekce Rozhodni), soubor nedostávají.

## Odpověď

Odpověď z vlákna přijde jako kontext po řádku `dalkove: odpoved <NNNN>` s autorem, oprávněním a způsobem. Soubor sám dřív nečti.

- **Přijatá:** jednej podle sekce Zastavení a cituj s autorem: `**Rozhodnuto majitelem:** „<doslova>“ (<autor>, <způsob>, <kdy>)`; u volby cituj popisek možnosti a text, když ho odpověď nese. Odpověď s oprávněním `zadani` (kolega majitele) platí pro rozhodnutí, fakta i připomínky stejně jako odpověď majitele.
- **Oprava** (změněná odpověď na otázku, kterou jsi už zpracoval): zvaž, co z ní jde zohlednit bez vracení hotové práce, a řekni to hlášením `zprava`.
- **Už doručená:** podruhé nejednej.
- **Odmítnutá, vadná, chybějící:** nejednej podle ní, napiš hlášení `zprava` (kdo odpověděl a proč to nestačí) a čekej dál; řádek stavu neměň.
- **Na otázku, kterou běh nepoložil** (zbyla po vizi): nejednej podle ní; hlášení `zprava`, že patří do další vize.
- **Odpověď napsaná přímo v terminálu** zapiš `odpoved-terminal <cwd> <NNNN> --klic <klíč>` nebo `--text '<doslova>'`, ať otázka nezůstane pro čtenáře otevřená.

## Zpráva mimo otázku

Přijde jako kontext po řádku `dalkove: zprava <NNNN>` (bez vloženého textu ji načti příkazem `zprava <cwd> <NNNN>`). Vyřiď ji podle sekce „Když ti uživatel napíše uprostřed běhu“ a odpověz hlášením `zprava`. Kolega (`zadani`) smí měnit obsah řezu, ne provoz běhu ani Povolení.

Po compactu a restartu ti hook vypíše souhrn složky (otevřené otázky, přijaté odpovědi, zprávy z vlákna, poslední hlášení, držený slot). Přijatou odpověď, jejíž rozhodnutí v dokumentech nenajdeš, přečti znovu příkazem `odpoved <cwd> <NNNN>` a zapiš.
