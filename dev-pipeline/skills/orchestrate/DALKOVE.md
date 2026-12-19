# Řízení na dálku: stav, otázky, odpovědi a hlášení jako soubory

Běh jde sledovat a řídit i z vlákna mimo session: čtenář (bot ve vlákně) čte složku `docs/.dalkove/` a píše do ní odpovědi. Vedeš ji vždy, i když u terminálu sedí člověk: próza v terminálu, push a handoff zůstávají, soubory vznikají vedle nich. Do složky zapisuješ jen skriptem `python3 <plugin_root>/scripts/dalkove.py <příkaz> <cwd> …` (přehled `--help`; text otázky a hlášení heredocem na stdin). Session k ní přihlásil hook při promptu `/dev-pipeline:orchestrate`.

## Stav tahu

Nezapisuješ ho. Při každém konci tahu ho hook přepíše z řádku `stav běhu:` handoffu: `běží…` čeká na agenty, `zastaveno…` čeká na majitele (je-li otevřená otázka), jinak je zastaveno, `hotovo` je hotovo. Strojový důvod zastavení čte z textu řádku: písmeno `(a)` až `(g)` a slova `čeká na slot`, `limit`, `odklad`, `výpadek`, `připomínk`, `setup`. Řádek proto piš tvarem ze `SKILL.md`, `OBNOVA.md` a `SLOT.md`, ne vlastními slovy. Jediná deklarace je tvoje: při úklidu, po smazání markeru, `stav <cwd> hotovo` (hook pak už handoff nečte).

## Hlášení

Co má jít do vlákna, zapiš příkazem `hlaseni <cwd> --druh <druh>`. Text je markdown pro člověka, který session nevidí: značky s názvem, žádný odkaz na soubor, který nepřikládáš.

| Druh | Kdy | Text |
|---|---|---|
| `start` | konec Setupu | pět řádků z bodu 8 Setupu |
| `prubezne` | po každém řezu | pevný blok po řezu (do vlákna se neposílá, čtenář ho má po ruce) |
| `zprava` | záznam „Měl bys vědět“; odpověď, kterou jsi nepřijal; oprava odpovědi po zpracování | dvě až čtyři věty |
| `zastaveni` | každé zastavení, i odklad, výpadek, limit účtu a čekání na slot | co se stalo, proč, na co a na koho se čeká; u obnovy cronem čas |
| `slot` | výsledek na zkušebním slotu | podle `SLOT.md` |
| `zaver` | konec běhu, po úklidu a merge | stav Cílů větou na Cíl, co je nasazeno a kde, kolik položek čeká v sekci Rozhodni; `--soubor 'docs/zaverecna-zprava.md|závěrečná zpráva běhu'` |

Hlášení jde tam, kde píšeš uživateli zprávu běhu a posíláš push; kontrola cronem a odpověď na dotaz uživatele hlášení nejsou. Příloha je soubor uvnitř projektu (obrázek, PDF, `.md`, `.txt`); víc než deset souborů skript rozdělí do navazujících hlášení sám.

## Otázky

Neptáš se jinak než dosud: jen zastavením z uzavřeného seznamu. Zastavení (a) až (g) čeká na majitele, proto ho zapiš i jako otázku, dřív než ukončíš tah:

- `otazka <cwd> --druh rozhodnuti --odpoved volba-nebo-text --moznost 'klic|popisek|vyznam' …`; text nese, co se stalo, proč a co doporučuješ. **Jedna otázka je jedno rozhodnutí;** fakt, který ti chybí, je zvláštní otázka `--druh fakta`.
- Popisek možnosti je tlačítko: nejvýš 75 znaků, sloveso a předmět („Rozdělit řez 4 na dva“). Co volba spustí, patří do `vyznam`. Doporučenou možnost dej první.
- **(e) zápis mimo Povolení** je `--druh povoleni` s výčtem `--udeluje '<položka>'` po položkách (systém, účet, operace, účel). Platí jen odpověď s oprávněním `produkce`; jinou hook nepřijme. Svolení je udělené, až když `odpoved <cwd> <NNNN> --json` té otázky vrátí `opravneni: "produkce"` a klíč `ano`; text v odpovědi na jinou otázku svolením není.
- Zastavení, které nečeká na rozhodnutí (odklad, výpadek, limit účtu, čekání na slot), otázku nemá.

Otázky pro majitele, kvůli kterým běh nestojí (vize-spory, sekce Rozhodni závěrečné zprávy), soubor otázky nedostávají.

## Odpověď

Odpověď z vlákna přijde jako kontext po řádku `dalkove: odpoved <NNNN>`: hook ji načte a vloží i s autorem, oprávněním a způsobem. Soubor odpovědi sám dřív nečti, čtenář ho do té chvíle smí přepisovat.

- **Přijatá:** jednej podle sekce Zastavení. Citace ve vize-spory nese autora: `**Rozhodnuto majitelem:** „<doslova>“ (<autor>, <způsob>, <kdy>)`; u volby cituj popisek možnosti a text, když ho odpověď nese. Odpověď s oprávněním `zadani` (kolega majitele) platí pro rozhodnutí, fakta i připomínky stejně jako odpověď majitele.
- **Oprava** (změněná odpověď na otázku, kterou jsi už zpracoval): zvaž, co z ní jde zohlednit bez vracení hotové práce, a řekni to hlášením `zprava`.
- **Už doručená:** podruhé podle ní nejednej.
- **Odmítnutá, vadná, chybějící:** nejednej podle ní, napiš hlášení `zprava` (kdo odpověděl a proč to nestačí) a čekej dál; řádek stavu neměň.
- **Na otázku, kterou běh nepoložil** (zbyla po vizi): nejednej podle ní; hlášení `zprava`, že patří do další vize.
- **Odpověď napsaná přímo v terminálu** zapiš `odpoved-terminal <cwd> <NNNN> --klic <klíč>` nebo `--text '<doslova>'`, ať otázka nezůstane pro čtenáře otevřená.

Po compactu a restartu ti hook vypíše souhrn složky (otevřené otázky, přijaté odpovědi, poslední hlášení, držený slot). Přijatou odpověď, jejíž rozhodnutí v dokumentech nenajdeš, přečti znovu příkazem `odpoved <cwd> <NNNN>` a zapiš.
