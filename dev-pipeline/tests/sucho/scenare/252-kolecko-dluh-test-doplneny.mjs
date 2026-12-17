// 252 · kolečko · 1.13.0 (spec B3): oprava obecného dluhu bez testu dostane jedno doplňovací volání svého balíčku (label …:test), jen nad
// položkami bez testu. Když volání test doplní, várka projde bránou a commitem a položky jsou opravené. Záznam bez řádku červeného běhu se
// jako test nepočítá. Balíček, jehož opravy testy nesou, doplňovací volání nedostane; doplnění dvou balíčků běží souběžně.
import { argsKolecko, kontrola, oprava, testyDluhu } from '../stuby.mjs'

const P1 = '[řez 03 · api] [oprava] apps/a.ts: chybí validace vstupu DLUH-252-1'
const P2 = '[řez 04 · api] [oprava] apps/a.ts: součet přes půlnoc DLUH-252-2'
const P3 = '[řez 04 · web] [oprava] apps/b.ts: mrtvá větev DLUH-252-3'
const P4 = '[řez 05 · web] [oprava] apps/c.ts: zaokrouhlení DLUH-252-4'
const P5 = '[řez 05 · web] [oprava] apps/c.ts: prázdný stav DLUH-252-5'

export default {
  nazev: 'kolečko: oprava dluhu bez testu doplněná druhým voláním',
  blok: 'blok-kolecko',
  args: argsKolecko(),
  odpoved(label) {
    if (label === 'dluh:kolečko') return { celkem: 5, balicky: [
      { soubory: ['apps/a.ts', 'apps/a2.ts', 'apps/a3.ts'], polozky: [{ id: 'D1', text: P1, radek: 3 }, { id: 'D2', text: P2, radek: 4 }] },
      { soubory: ['apps/b.ts', 'apps/b2.ts'], polozky: [{ id: 'D3', text: P3, radek: 5 }] },
      { soubory: ['apps/c.ts'], polozky: [{ id: 'D4', text: P4, radek: 6 }, { id: 'D5', text: P5, radek: 7 }] }] }
    // Balíček 1: D1 s testem, D2 bez testu. Balíček 2: test úplný. Balíček 3: D4 se záznamem bez červeného běhu, D5 bez záznamu.
    if (label === 'fix:kolečko:dluh:1') return oprava({ opraveno: 2, opravene_ids: ['D1', 'D2'], testy: testyDluhu(['D1']), zmenena_mista: ['apps/a.ts: validuj'] })
    if (label === 'fix:kolečko:dluh:2') return oprava({ opravene_ids: ['D3'], testy: testyDluhu(['D3']), zmenena_mista: ['apps/b.ts: vetev'] })
    if (label === 'fix:kolečko:dluh:3') return oprava({ opraveno: 2, opravene_ids: ['D4', 'D5'], testy: [{ id: 'D4', test: 'apps/c.test.ts', cervena: '' }], zmenena_mista: ['apps/c.ts: zaokrouhli'] })
    if (label === 'fix:kolečko:dluh:1:test') return oprava({ opravene_ids: ['D2'], testy: testyDluhu(['D2']), zmenena_mista: ['apps/a.test.ts: pulnoc'], follow_ups: ['FU-252 z doplnění'] })
    if (label === 'fix:kolečko:dluh:3:test') return oprava({ opraveno: 2, opravene_ids: ['D4', 'D5'], testy: testyDluhu(['D4', 'D5']), zmenena_mista: ['apps/c.test.ts'] })
    return null
  },
  over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', dluh: { polozek: 5, opraveno: 5, odmitnuto: 0, uz_vyreseno: 0, varek: 1, citelnost: { polozek: 0, opraveno: 0, zbyva: 0 }, bez_testu: 0 } })
    // Doplňovací volání: jedno na balíček s opravou bez testu, jen nad položkami bez testu, tímtéž agentem opravy.
    const t1 = k.jeden('fix:kolečko:dluh:1:test'), t3 = k.jeden('fix:kolečko:dluh:3:test')
    k.pocet(/^fix:kolečko:dluh:\d+:test$/, 2, 'jedno doplňovací volání na balíček bez testu'); k.nic(/^fix:kolečko:dluh:2:test$/, 'doplnění balíčku s úplnými testy')
    k.agent(t1, 'dev-pipeline:fix', 'opus', 'medium'); k.soubezne(t1, t3)
    k.obsahuje(t1, 'tvoje nálezy: D2.', 'jen položka bez testu'); k.obsahuje(t1, `D2: ${P2}`, 'text položky'); k.neobsahuje(t1, 'DLUH-252-1', 'položka s testem v doplnění')
    k.obsahuje(t3, 'tvoje nálezy: D4, D5.', 'záznam bez červeného běhu není test')
    for (const t of ['doplň testy k opravám dluhu', 'Pracovní strom jejich opravy nese', 'napiš test, který bez opravy padá', 'její opravu ze stromu odstraň ručně (jen změny této položky) a odmítni ji s druhem „bez testu“', 'Sahej jen do souborů: apps/a.ts, apps/a2.ts, apps/a3.ts a do souborů testů, které k nim patří', 'Necommituj']) k.obsahuje(t1, t)
    k.pole(t1, ['testy', 'opravene_ids', 'odmitnuto'], 'FIX doplnění')
    k.neobsahuje(t1, 'Obnova běhu', 'značka obnovy v běhu bez obnovy')
    // Pořadí: opravy várky, doplnění, pak teprve brána a commit.
    const f1 = k.jeden('fix:kolečko:dluh:1'), br = k.jeden('verify:kolečko:dluh:1')
    k.pred(f1, t1); k.pred(k.jeden('fix:kolečko:dluh:3'), t1); k.pred(t1, br); k.pred(t3, br); k.pred(br, k.jeden('commit:kolečko:dluh'))
    k.ok(logy.some(l => /^dluh: 3 oprav bez testu v 2 balíčcích \(D2, D4, D5\), každý balíček dostane jedno doplňovací volání$/.test(l)), `log doplnění: ${logy.filter(l => /bez testu/.test(l)).join(' | ')}`)
    // Všech pět položek je opravených a závěr je přeškrtne; follow-up z doplňovacího volání se neztratí.
    const z = k.jeden('závěr:kolečko')
    k.obsahuje(z, `VYŘEŠENO <dnešní datum>: kolečko (hledej je podle textu): ${JSON.stringify([P1, P2, P3, P4, P5])}`, 'opravené položky v závěru')
    k.obsahuje(z, 'FU-252 z doplnění', 'follow-up z doplňovacího volání')
    return k.chyby
  },
}
