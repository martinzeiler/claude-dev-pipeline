// 265 · kolečko · 1.13.0 (spec B2): review várky v režimu údržby najde blokující nález. Opraví ho jedna vlna oprav po balíčcích
// review (label fix:kolečko:<várka> review:<i>), druhé kolo review se nekoná; pak brána a commit várky. Zadání opravy nese pravidlo
// testu u opravy, která mění chování, a je to poslední várka. Nález FOLLOW-UP mimo balíčky jde do follow-ups, bezpečnostní oprava
// z review várky jde kroku commitu jako fix(security).
import { argsKolecko, kontrola, oprava, testyDluhu, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const P1 = '[řez 03 · api] [oprava] apps/a.ts: chybí validace vstupu DLUH-265-1'
const P2 = '[řez 04 · web] [oprava] apps/b.ts: mrtvá větev DLUH-265-2'
const REPORT = `${CWD}/docs/reviews/kolecko-code-review-varka-dluh.md`

export default {
  nazev: 'údržba: review várky s blokujícím nálezem, oprava, brána a commit',
  blok: 'blok-kolecko',
  args: argsKolecko({ vize: `${CWD}/docs/udrzba.md`, rezim: 'udrzba', faze: ['dluh', 'bezpecnost'], dluh: 'vse', varky_dluhu: 1 }),
  odpoved(label) {
    if (label === 'dluh:kolečko') return { celkem: 2, balicky: [{ soubory: ['apps/a.ts'], polozky: [{ id: 'D1', text: P1, radek: 8 }] }, { soubory: ['apps/b.ts'], polozky: [{ id: 'D2', text: P2, radek: 9 }] }] }
    if (label === 'fix:kolečko:dluh:1') return oprava({ opravene_ids: ['D1'], testy: testyDluhu(['D1']), zmenena_mista: ['apps/a.ts: validuj', 'apps/a.test.ts'] })
    // Review várky: N1 blokující v apps/a.ts (bezpečnostní), N2 blokující v apps/b.ts, N3 FOLLOW-UP v balíčku, N4 FOLLOW-UP mimo balíčky.
    if (label === 'review:kolečko:dluh') return { nalezu: 4, blokujicich: 2, report_path: REPORT, follow_up_ids: ['N3', 'N4'],
      balicky: [{ soubory: ['apps/a.ts', 'apps/a.test.ts'], nalezy: ['N1', 'N3'], security: true }, { soubory: ['apps/b.ts'], nalezy: ['N2'] }] }
    if (label === 'fix:kolečko:dluh review:1') return oprava({ opravene_ids: ['N1'], testy: testyDluhu(['N1']), zmenena_mista: ['apps/a.ts: validuj'], security: true })
    if (label === 'fix:kolečko:dluh review:2') return oprava({ opravene_ids: ['N2'], zmenena_mista: ['apps/b.ts: vetev'] })
    return null
  },
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', review_passed: true, dluh: { polozek: 2, opraveno: 2, odmitnuto: 0, uz_vyreseno: 0, varek: 1, citelnost: { polozek: 0, opraveno: 0, zbyva: 0 }, bez_testu: 0 } })
    // Pořadí: opravy várky, review, opravy z review souběžně po balíčcích, brána, commit; druhé review není.
    const re = k.jeden('review:kolečko:dluh'), f1 = k.jeden('fix:kolečko:dluh review:1'), f2 = k.jeden('fix:kolečko:dluh review:2'), br = k.jeden('verify:kolečko:dluh:1'), c = k.jeden('commit:kolečko:dluh')
    k.pred(k.jeden('fix:kolečko:dluh:2'), re); k.pred(re, f1); k.soubezne(f1, f2); k.pred(f1, br); k.pred(f2, br); k.pred(br, c)
    k.pocet(/^review:kolečko:dluh/, 1, 'jedno kolo review várky')
    k.agent(f1, 'dev-pipeline:fix', 'opus', 'medium'); k.rovno(f1 && f1.phase, 'Dluh', 'fáze opravy z review várky')
    // Zadání opravy z review várky: nálezy z reportu review, soubory balíčku, test u změny chování, poslední várka.
    k.obsahuje(f1, `Report ${REPORT}: nálezy N1, N3`, 'nálezy balíčku review'); k.obsahuje(f1, 'Sahej jen do souborů: apps/a.ts, apps/a.test.ts', 'soubory balíčku review')
    k.obsahuje(f2, `Report ${REPORT}: nálezy N2`, 'nálezy druhého balíčku')
    for (const t of ['Oprava nálezu, která mění chování, jde ven s testem: nejdřív test, který bez opravy padá (červený běh), pak oprava (zelený běh)', 'Nález, jehož opravu chování testem doložit nejde, neopravuj a odmítni ho s druhem „bez testu“.',
      'Oprava, která chování nemění (text, popisek, rozložení, úklid), test nepotřebuje.', 'Poslední várka, po ní už review není.']) k.obsahuje(f1, t)
    k.pole(f1, ['testy', 'opravene_ids', 'odmitnuto'], 'FIX opravy z review')
    // Oprava nálezů review mimo údržbu (kolo 1) větu o testu nenese: je jen u oprav z review várky.
    k.neobsahuje(k.jeden('fix:kolečko:dluh:1'), 'Oprava nálezu, která mění chování', 'věta oprav z review v opravě dluhu')
    // Bezpečnostní oprava z review várky jde commitu várky jako fix(security).
    k.obsahuje(c, 'Bezpečnostní opravy: N1, N3: apps/a.ts: validuj (apps/a.ts, apps/a.test.ts)', 'bezpečnostní oprava z review v commitu várky'); k.obsahuje(c, 'fix(security)')
    // FOLLOW-UP: N4 mimo balíčky a N3 neopravený v balíčku jdou do follow-ups; blokující opravené ne.
    const z = k.jeden('závěr:kolečko')
    k.obsahuje(z, `N4 (FOLLOW-UP z ${REPORT})`, 'FOLLOW-UP mimo balíčky'); k.obsahuje(z, `N3 (FOLLOW-UP z ${REPORT}; fix ho neopravil)`, 'FOLLOW-UP neopravený v balíčku')
    k.obsahuje(z, 'review várek 1: 4 nálezů, 2 blokujících', 'počty review várek v journalu')
    k.obsahuje(z, `VYŘEŠENO <dnešní datum>: kolečko (hledej je podle textu): ${JSON.stringify([P1, P2])}`, 'položky várky opravené')
    k.ok(v && v.reports.includes(REPORT), `report review várky mezi reporty: ${JSON.stringify(v && v.reports)}`)
    k.ok(logy.some(l => l === 'dluh: review várky: 4 nálezů, 2 blokujících') && logy.some(l => /^dluh: 4 fix agentů, commit /.test(l)), `logy: ${logy.filter(l => /^dluh: /.test(l)).join(' | ')}`)
    // Strop várek dluhu 1: druhý sběr se nekoná.
    k.nic(/^dluh:kolečko:2$/, 'druhá várka nad strop varky_dluhu 1')

    // Pořadí kontrol po opravách várky: nejdřív doplnění testu (spec B3), pak review várky; oprava bez testu ani napodruhé várku
    // zastaví dřív, než by šla do review.
    const ARGS = argsKolecko({ vize: `${CWD}/docs/udrzba.md`, rezim: 'udrzba', faze: ['dluh', 'bezpecnost'], dluh: 'vse', varky_dluhu: 1 })
    const jedna = l => l === 'dluh:kolečko' ? { celkem: 1, balicky: [{ soubory: ['apps/a.ts'], polozky: [{ id: 'D1', text: P1, radek: 8 }] }] } : l === 'fix:kolečko:dluh:1' ? oprava({ opravene_ids: ['D1'], zmenena_mista: ['apps/a.ts: validuj'] }) : null
    const doplneno = await spust({ blok: 'blok-kolecko', args: ARGS, odpoved: jedna })
    const d = kontrola(doplneno.volani)
    d.navrat(doplneno.vysledek, { ok: true, vysledek: 'hotovo' })
    d.pred(d.jeden('fix:kolečko:dluh:1:test'), d.jeden('review:kolečko:dluh')); d.pred(d.jeden('review:kolečko:dluh'), d.jeden('verify:kolečko:dluh:1'))
    k.chyby.push(...d.chyby.map(x => `doplnění testu před review: ${x}`))
    const bezTestu = await spust({ blok: 'blok-kolecko', args: ARGS, odpoved: l => jedna(l) || (l === 'fix:kolečko:dluh:1:test' ? oprava({ opraveno: 0, opravene_ids: ['D1'], testy: [], zmenena_mista: [] }) : l === 'odložení:kolečko:dluh' ? { ok: true, patch: `${CWD}/docs/e2e/rez-00-zbytek.patch`, soubory: ['apps/a.ts'] } : null) })
    const b = kontrola(bezTestu.volani)
    b.navrat(bezTestu.vysledek, { ok: true, vysledek: 'selhalo', faze: 'dluh' })
    b.nic(/^review:kolečko:dluh/, 'review várky s opravou bez testu'); b.nic(/^(verify|commit):kolečko:dluh/, 'brána a commit')
    b.pred(b.jeden('fix:kolečko:dluh:1:test'), b.jeden('odložení:kolečko:dluh'))
    k.chyby.push(...b.chyby.map(x => `bez testu ani napodruhé: ${x}`))
    return k.chyby
  },
}
