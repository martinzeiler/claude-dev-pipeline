// 261 · kolečko · 1.13.0 (spec A4): pole args.faze. Bez pole běží kolečko jako dřív, volání po volání; s polem jen jmenované fáze
// (v pevném pořadí bloku bez ohledu na pořadí v poli), nasazení a E2E jen po opravě, která změnila strom. Neznámá fáze je chyba vstupu,
// prázdné pole se bere jako chybějící (prázdnou hodnotu ze souboru args blok od chybějící nerozliší). Commity bez review ze staveb,
// které by bez kola 1 zůstaly bez review beze stopy, jdou do follow-ups.
import { argsKolecko, kontrola, oprava, testyDluhu, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const VSE = ['thermo:kolečko', 'oblasti:kolečko', 'review:kolečko:1', 'dluh:kolečko:čitelnost', 'dluh:kolečko', 'security:kolečko:čočka', 'security:kolečko:security-review',
  'verify:kolečko:před nasazením:1', 'deploy:kolečko:1', 'e2e-scénáře:kolečko', 'e2e:kolečko:1', 'závěr:kolečko', 'commit:kolečko:závěr']
const P1 = '[řez 03 · api] [oprava] apps/a.ts: chybí validace vstupu DLUH-261-1'
const sDluhem = l => {
  if (l === 'dluh:kolečko') return { celkem: 1, balicky: [{ soubory: ['apps/a.ts'], polozky: [{ id: 'D1', text: P1, radek: 3 }] }] }
  if (l === 'fix:kolečko:dluh:1') return oprava({ opravene_ids: ['D1'], testy: testyDluhu(['D1']), zmenena_mista: ['apps/a.ts: validuj'] })
  return null
}
const labely = b => b.volani.map(x => x.label)
const beh = (extra, odpoved = () => null) => spust({ blok: 'blok-kolecko', args: argsKolecko(extra), odpoved })

export default {
  nazev: 'kolečko: args.faze, bez pole beze změny, neznámá fáze chyba vstupu',
  blok: 'blok-kolecko',
  args: argsKolecko(),
  odpoved: () => null,
  async over(v, volani, logy) {
    const k = kontrola(volani)
    // Bez pole faze: přesně dnešní volání, nasazení a E2E i bez opravy, bez logů o fázích.
    k.navrat(v, { ok: true, vysledek: 'hotovo', review_passed: true })
    k.rovno(volani.map(x => x.label), VSE, 'bez pole faze: volání kolečka')
    k.rovno(v && v.deploy && v.deploy.stav, 'success', 'bez pole faze: nasazení proběhlo'); k.rovno(v && v.e2e && v.e2e.vysledek, 'pass', 'bez pole faze: E2E proběhlo')
    k.ok(!logy.some(l => /args\.faze|přeskočen|nevztahují/.test(l)), `bez pole faze: logy o fázích: ${logy.filter(l => /args\.faze|přeskočen|nevztahují/.test(l)).join(' | ')}`)

    // Prázdné pole = chybějící: běží všechno, log to řekne.
    const prazdne = await beh({ faze: [] })
    k.rovno(labely(prazdne), VSE, 'prázdné pole: volání kolečka'); k.ok(prazdne.logy.some(l => l === 'args.faze je prázdné pole: běží všechny fáze jako bez pole'), 'prázdné pole: log')

    // Všechny čtyři fáze jmenované a žádná oprava: fáze běží, nasazení a E2E se nevztahují (s polem faze jen po opravě).
    const ctyri = await beh({ faze: ['bezpecnost', 'dluh', 'Kolo 1', 'thermo'] })
    k.rovno(labely(ctyri), VSE.filter(l => !/^(verify|deploy|e2e-scénáře|e2e):/.test(l)), 'čtyři fáze bez opravy: volání')
    k.navrat(ctyri.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true, deploy: { stav: 'nevztahuje-se' }, e2e: { vysledek: 'nevztahuje-se' } })

    // Údržbové složení dluh a bezpečnost (i s diakritikou a jako pořadí v poli naopak): oprava dluhu změní strom, nasazení a E2E běží.
    const udrzba = await beh({ faze: ['bezpečnost', 'dluh'] }, sDluhem)
    const u = kontrola(udrzba.volani)
    u.navrat(udrzba.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true, thermo: null })
    u.rovno(labely(udrzba), ['dluh:kolečko:čitelnost', 'dluh:kolečko', 'fix:kolečko:dluh:1', 'verify:kolečko:dluh:1', 'commit:kolečko:dluh', 'dluh:kolečko:2', 'security:kolečko:čočka', 'security:kolečko:security-review',
      'deploy:kolečko:1', 'e2e-scénáře:kolečko', 'e2e:kolečko:1', 'závěr:kolečko', 'commit:kolečko:závěr'], 'dluh a bezpečnost: volání')
    u.ok(udrzba.logy.some(l => l === 'args.faze: běží dluh, bezpecnost, přeskočí se thermo, kolo 1; nasazení a E2E jen po opravě, která změnila strom'), `log fází: ${udrzba.logy.filter(l => /^args\.faze/.test(l)).join(' | ')}`)
    u.obsahuje(u.jeden('závěr:kolečko'), 'thermo přeskočeno; kolo 1 přeskočeno; dluh 1 položek ve 1 várkách, opraveno 1, už vyřešeno 0; bezpečnost 0 nálezů', 'kola v journalu')
    k.chyby.push(...u.chyby.map(c => `dluh a bezpečnost: ${c}`))

    // Jedna fáze jako řetězec: jen thermo; oprava thermo změní strom a nasazení s E2E běží.
    const thermo = await beh({ faze: 'thermo' }, l => l === 'thermo:kolečko' ? { blokeru: 1, nalezu: 1, report_path: '/sucho/projekt/docs/reviews/kolecko-thermo.md', soubory: ['apps/a.ts'], souhrn: 'stub' } : null)
    k.rovno(labely(thermo), ['thermo:kolečko', 'fix-thermo:kolečko', 'verify:kolečko:thermo:1', 'commit:kolečko:thermo', 'deploy:kolečko:1', 'e2e-scénáře:kolečko', 'e2e:kolečko:1', 'závěr:kolečko', 'commit:kolečko:závěr'], 'jen thermo s opravou: volání')

    // Neznámá fáze a pole, které není seznam: chyba vstupu, nic se nespustí.
    for (const [jmeno, faze, re] of [['neznámá fáze', ['bezpecnost', 'deploy'], /faze: neznámá fáze deploy \(platí thermo, kolo 1, dluh, bezpecnost\)/], ['zrušené kolo 2', ['kolo 2'], /faze: neznámá fáze kolo 2/], ['objekt místo seznamu', { bezpecnost: true }, /faze: čekán seznam fází/]]) {
      const b = await beh({ faze })
      k.ok(b.vysledek && b.vysledek.ok === false && re.test(S(b.vysledek.duvod)), `${jmeno}: návrat ${JSON.stringify(b.vysledek)}`)
      k.rovno(labely(b), [], `${jmeno}: žádné volání`)
    }

    // Bez kola 1 jdou commity bez review ze staveb do follow-ups a do logu; s kolem 1 je prověří reviewer jako dřív.
    const BEZ = [{ rez: '02', commit: 'abc1234def', popis: 'oprava po E2E řezu 02' }]
    const bezKola = await beh({ faze: ['bezpecnost'], bez_review: BEZ })
    const b = kontrola(bezKola.volani)
    b.nic(/^review:/, 'reviewer při přeskočeném kole 1')
    b.obsahuje(b.jeden('závěr:kolečko'), '[kolečko · review] [oprava] commit abc1234def (oprava po E2E řezu 02) šel ve stavbě bez review a kolo 1 kolečka neběželo', 'follow-up za commit bez review')
    b.ok(bezKola.logy.some(l => /^code-review kolo 1 přeskočeno: 1 commitů bez review ze staveb zůstává bez review, jdou do follow-ups$/.test(l)), 'log commitů bez review')
    k.chyby.push(...b.chyby.map(c => `bez kola 1: ${c}`))
    const sKolem = await beh({ faze: ['kolo 1'], bez_review: BEZ })
    k.ok(labely(sKolem).includes('review:kolečko:1:bez-review') && !sKolem.volani.some(x => x.label === 'závěr:kolečko' && /šel ve stavbě bez review/.test(x.prompt)), 's kolem 1: commit bez review jde reviewerovi, ne do follow-ups')
    return k.chyby
  },
}
