# Cesta běhu: volba ve vizi

Běh má lehkou nebo plnou cestu. Stavba řezu je na obou stejná: PRD, implementace, review, brána, nasazení a E2E všech kritérií. Liší se finální fáze. Plná má review nad diffem celé vize, vlnu dluhu vzniklého v běhu, bezpečnost, validátor a mini-řezy. Lehká má jen bezpečnostní čtení (když změna sahá na přihlášení, oprávnění nebo vstupy od návštěvníka), zprávu a merge; nálezy, které řez neopravil, zůstávají ve follow-ups pro údržbový běh.

## Pravidla volby

Lehká cesta platí, jen když platí všechno:

- plán má jeden řez;
- řez nemá migraci databáze;
- změna je mimo kritické cesty projektu (jen když projekt seznam kritických cest má; cestu k němu jmenuje `CLAUDE.md` nebo runbook);
- odhad řádku plánu je do 1 000 řádků;
- řez není lešení a vize nemá krok na pozadí.

Jinak plná. Cestu urči po fact-findingu, řekni ji uživateli jednou větou s důvody a po plánu řezů ji potvrď. Do Provozních poznámek zapiš řádek `**Cesta běhu:** lehká (jeden řez, bez migrace, mimo kritické cesty, odhad ~800 ř.)` nebo `**Cesta běhu:** plná (<důvody slovy>)`. `vize-check.py` řádek vyžaduje a lehkou cestu se dvěma řezy nebo nad prahem odmítne. Orchestrátor cestu po PRD a po stavbě přeměří proti skutečnosti a smí jen přejít z lehké na plnou; řekni to uživateli, ať ho delší běh nepřekvapí.

## Kratší vize na lehké cestě

Definice hotové vize platí celá, kratší je jen postup:

- **Jedna dávka rozhodnutí:** všechna rozhodnutí v jedné zprávě, každé jako číslovaný bod s doporučením, aby šlo odpovědět „1a, 2 ok, 3b“. Fakta k doplnění polož zvlášť od rozhodnutí.
- **Povolení dál samostatně:** zápis na produkci a nasazení je vlastní otázka s výčtem toho, co se uděluje, nikdy bod dávky.
- **Čerstvé oči jedním kolem** se dvěma rolemi (implementátor, orchestrátor). Koš 1 předlož uživateli; po jeho odpovědi další kolo nepouštěj a věty vložené triáží ověř sám podle pravidla posledního kola v `CERSTVE-OCI.md`.

Když se v debatě ukáže, že některé pravidlo volby neplatí, přejdi na plnou cestu a pokračuj běžným postupem.

## Dokument údržbového běhu

Dluh z follow-ups opravuje údržbový běh (`/dev-pipeline:orchestrate udrzba`) podle stálého dokumentu `docs/udrzba.md`. Píše se jednou v této session a má tvar vize bez plánu řezů: **Cíle** (dluh klesá, chování se mimo opravy nemění), **Ne-cíle** (žádná nová funkce, změna kontraktu ani migrace), **Mantinely a Povolení** (nasazení a co smí E2E živě; Povolení je stálé a platí pro všechny údržbové běhy, dokud ho majitel nezmění, proto se na ně ptej samostatně jako u vize) a **Provozní poznámky** s řádkem `**Merge do main po běhu:** ano | ne` a volitelně `**Velikost běhu:** čitelnost <N> várek, opravy <M> várek` (nejvýš 5 a 3, výchozí). Před commitem `python3 <plugin_root>/scripts/vize-check.py --udrzba docs/udrzba.md`.
