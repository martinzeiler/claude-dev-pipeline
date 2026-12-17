// 264 · kolečko · 1.13.0 (spec B2, kontrakt 14): režim údržby. Údržbový běh pouští kolečko nad stálým dokumentem docs/udrzba.md
// s faze ["dluh", "bezpecnost"], dluh „vse“ a rezim „udrzba“. Po každé várce dluhu i čitelnosti, která změnila strom, jde jedno kolo
// code-review nad diffem várky (rozsah opravná várka); bez nálezu pak brána a commit várky. Várka, která nic nezměnila, review nemá.
// Rámec říká, že běh je údržbový a „vize“ je dokument údržby; zadání opravy dluhu neříká, že po várce už review není.
import { argsKolecko, kontrola, rozhrani, oprava, CWD } from '../stuby.mjs'

const UDRZBA = `${CWD}/docs/udrzba.md`
const C1 = '[řez 03 · E2E] [oprava] čitelnost: Přehled: zkratka bez vysvětlení CIT-264-1'
const P1 = '[řez 03 · api] [oprava] apps/a.ts: chybí validace vstupu DLUH-264-1'
const P2 = '[řez 04 · web] [oprava] apps/b.ts: mrtvá větev DLUH-264-2'
const P3 = '[řez 05 · web] [oprava] apps/c.ts: zastaralá položka DLUH-264-3'

export default {
  nazev: 'údržba: po várce dluhu i čitelnosti review várky, bez nálezu brána a commit',
  blok: 'blok-kolecko',
  args: argsKolecko({ vize: UDRZBA, rezim: 'udrzba', faze: ['dluh', 'bezpecnost'], dluh: 'vse' }),
  odpoved(label) {
    if (label === 'dluh:kolečko:čitelnost') return { celkem: 1, balicky: [{ soubory: ['apps/web/prehled.tsx'], polozky: [{ id: 'D1', text: C1, radek: 5 }] }] }
    if (label === 'dluh:kolečko') return { celkem: 3, balicky: [{ soubory: ['apps/a.ts', 'apps/a2.ts'], polozky: [{ id: 'D2', text: P1, radek: 8 }] }, { soubory: ['apps/b.ts'], polozky: [{ id: 'D3', text: P2, radek: 9 }] }] }
    if (label === 'dluh:kolečko:2') return { celkem: 3, balicky: [{ soubory: ['apps/c.ts'], polozky: [{ id: 'D4', text: P3, radek: 12 }] }] }
    if (label === 'fix:kolečko:dluh čitelnost:1') return oprava({ opravene_ids: ['D1'], zmenena_mista: ['apps/web/prehled.tsx: hlavička'] })
    // Druhá várka obecného dluhu nic nezmění (položka už vyřešená): bez review, brány i commitu.
    if (label === 'fix:kolečko:dluh 2:1') return oprava({ opraveno: 0, opravene_ids: [], zmenena_mista: [], uz_vyreseno_ids: ['D4'] })
    return null
  },
  over(v, volani, logy, beh) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', review_passed: true, thermo: null, dluh: { polozek: 3, opraveno: 2, odmitnuto: 0, uz_vyreseno: 1, varek: 2, citelnost: { polozek: 1, opraveno: 1, zbyva: 0 }, bez_testu: 0 } })
    k.ok(v && !('jen_testem' in v), 'návrat bez jen_testem, když žádné není')
    k.rovno(volani.map(x => x.label), ['dluh:kolečko:čitelnost', 'fix:kolečko:dluh čitelnost:1', 'review:kolečko:dluh čitelnost', 'verify:kolečko:dluh čitelnost:1', 'commit:kolečko:dluh čitelnost', 'dluh:kolečko:čitelnost:2',
      'dluh:kolečko', 'fix:kolečko:dluh:1', 'fix:kolečko:dluh:2', 'review:kolečko:dluh', 'verify:kolečko:dluh:1', 'commit:kolečko:dluh', 'dluh:kolečko:2', 'fix:kolečko:dluh 2:1', 'dluh:kolečko:3',
      // Brána před nasazením běží znovu: po poslední zelené bráně ještě pracoval fix agent druhé várky (i když nic nezměnil).
      'security:kolečko:čočka', 'security:kolečko:security-review', 'verify:kolečko:před nasazením:1', 'deploy:kolečko:1', 'e2e-scénáře:kolečko', 'e2e:kolečko:1', 'závěr:kolečko', 'commit:kolečko:závěr'], 'volání údržbového kolečka v pořadí')
    k.rovno(beh.faze, ['Dluh', 'Bezpečnost', 'Deploy a E2E', 'Závěr'], 'fáze ohlášené runtime')
    // Review várky: jeden reviewer na várku, nad změněnými místy várky, rozsah opravná várka, fáze Dluh.
    const rc = k.jeden('review:kolečko:dluh čitelnost'), rd = k.jeden('review:kolečko:dluh')
    k.agent(rd, 'dev-pipeline:code-review', 'opus', 'high'); k.rovno(rd && rd.phase, 'Dluh', 'fáze review várky')
    k.obsahuje(rd, 'Úkol: code-review várky oprav kolečka (dluh). Rozsah: VÝHRADNĚ opravná várka:', 'rozsah opravná várka'); k.obsahuje(rd, '(necommitnuté změny, git diff proti poslednímu commitu)', 'diff várky')
    k.obsahuje(rd, `Report do ${CWD}/docs/reviews/kolecko-code-review-varka-dluh.md`, 'report review várky'); k.obsahuje(rc, `${CWD}/docs/reviews/kolecko-code-review-varka-dluh-čitelnost.md`, 'report review várky čitelnosti')
    k.obsahuje(rc, 'apps/web/prehled.tsx: hlavička', 'změněná místa várky čitelnosti'); k.neobsahuje(rd, 'apps/web/prehled.tsx', 'místa jiné várky v review')
    k.neobsahuje(rd, 'Obnova běhu', 'značka obnovy v běhu bez obnovy')
    k.pred(k.jeden('fix:kolečko:dluh:2'), rd); k.pred(rd, k.jeden('verify:kolečko:dluh:1'))
    k.nic(/^review:kolečko:dluh 2$/, 'review várky, která nic nezměnila'); k.nic(/^fix:kolečko:dluh.* review:/, 'oprava z review bez nálezu')
    k.ok(logy.some(l => l === 'dluh: review várky: 0 nálezů, 0 blokujících') && logy.some(l => l === 'dluh čitelnost: review várky: 0 nálezů, 0 blokujících'), `logy review várek: ${logy.filter(l => /review várky/.test(l)).join(' | ')}`)
    // Rámec a zadání opravy v režimu údržby.
    k.ok(volani.every(x => x.prompt.includes(`Údržbový běh: kolečko nad stálým dokumentem údržby ${UDRZBA} (Cíle, Ne-cíle, Mantinely a Povolení; plán řezů nemá, „vize“ v tomto zadání je tento dokument).`)), 'rámec údržbového běhu u každého agenta')
    k.ok(!volani.some(x => /Závěrečné kolečko vize/.test(x.prompt)), 'rámec závěrečného kolečka vize v údržbě')
    const f = k.jeden('fix:kolečko:dluh:1')
    k.obsahuje(f, 'Po várce jde jedno kolo review jejích oprav. Oprav zúžením.', 'věta o review po várce'); k.neobsahuje(f, 'po ní už review není', 'věta o poslední várce v opravě dluhu')
    k.obsahuje(f, 'Každá oprava jde ven s testem', 'pravidlo testu v údržbě')
    // Journal nese počty review várek; soubor výsledku počty dluhu a prázdné jen_testem.
    const z = k.jeden('závěr:kolečko')
    k.obsahuje(z, 'thermo přeskočeno; kolo 1 přeskočeno; dluh 3 položek ve 2 várkách, opraveno 2, už vyřešeno 1, review várek 2: 0 nálezů, 0 blokujících, čitelnost z follow-ups 1 položek, opraveno 1, zbývá 0; bezpečnost', 'kola v journalu')
    k.obsahuje(z, '"dluh":{"polozek":3,"opraveno":2,"odmitnuto":0,"uz_vyreseno":1,"varek":2,"citelnost":{"polozek":1,"opraveno":1,"zbyva":0},"bez_testu":0},"jen_testem":[]', 'dluh a jen_testem v JSON souboru výsledku')
    k.ok(logy.some(l => /^režim údržby: po každé várce dluhu jedno kolo review, várek čitelnosti nejvýš 5, obecného dluhu nejvýš 3/.test(l)), 'log režimu údržby')
    rozhrani(k, volani)
    return k.chyby
  },
}
