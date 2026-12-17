// 259 · kolečko · 1.13.0 (spec A4, kontrakt 11): lehké finále pouští kolečko jen s bezpečnostním čtením, args.faze ["bezpecnost"].
// Bez nálezů neběží žádný agent thermo, review, dluhu, nasazení ani E2E; obě bezpečnostní metodiky a závěr proběhnou, review_passed je
// true a návrat nese deploy {stav: "nevztahuje-se"} a e2e.vysledek "nevztahuje-se". Přeskočené fáze jsou v logu a v journalu slovem.
import { argsKolecko, kontrola, rozhrani, CWD, PLUGIN } from '../stuby.mjs'
import { spust } from '../harness.mjs'

export default {
  nazev: 'kolečko: faze ["bezpecnost"] bez nálezů, bez nasazení a E2E',
  blok: 'blok-kolecko',
  args: argsKolecko({ faze: ['bezpecnost'] }),
  odpoved: () => null,
  async over(v, volani, logy, beh) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', review_passed: true, deploy: { stav: 'nevztahuje-se' }, e2e: { vysledek: 'nevztahuje-se' }, thermo: null, review: { kolo1: null } })
    k.ok(v && !('obnova_od' in v), 'hotové kolečko bez obnova_od')
    // Jen dvě bezpečnostní metodiky souběžně, závěr a commit závěru.
    k.rovno(volani.map(x => x.label).sort(), ['commit:kolečko:závěr', 'security:kolečko:security-review', 'security:kolečko:čočka', 'závěr:kolečko'], 'volání kolečka')
    k.nic(/^(thermo|fix-thermo|oblasti|review|dluh|fix|verify|deploy|e2e-scénáře|e2e|kriteria|e2e-stav):/, 'agent přeskočené fáze, nasazení nebo E2E')
    k.soubezne(k.jeden('security:kolečko:čočka'), k.jeden('security:kolečko:security-review'))
    k.pred(k.jeden('security:kolečko:čočka'), k.jeden('závěr:kolečko')); k.pred(k.jeden('závěr:kolečko'), k.jeden('commit:kolečko:závěr'))
    k.rovno(beh.faze, ['Bezpečnost', 'Závěr'], 'fáze ohlášené runtime')
    // Log: co běží a co se přeskočí, každá přeskočená fáze řádkem, nasazení a E2E se nevztahují.
    k.ok(logy.some(l => l === 'args.faze: běží bezpecnost, přeskočí se thermo, kolo 1, dluh; nasazení a E2E jen po opravě, která změnila strom'), `log fází: ${logy.filter(l => /^args\.faze/.test(l)).join(' | ')}`)
    for (const re of [/^thermo: fáze není v args\.faze, přeskočena$/, /^code-review kolo 1: fáze není v args\.faze, přeskočena$/, /^dluh: fáze není v args\.faze, přeskočena$/, /^deploy a E2E: žádná oprava kolečka nezměnila strom, nasazení a E2E se nevztahují; závěr proběhne$/]) k.ok(logy.some(l => re.test(l)), `log ${re}`)
    // Závěr: journal jmenuje přeskočené fáze slovem a E2E „nevztahuje-se“; marker vzniká jako vždy.
    const z = k.jeden('závěr:kolečko')
    k.obsahuje(z, 'nálezy per kolo (thermo přeskočeno; kolo 1 přeskočeno; dluh přeskočen; bezpečnost 0 nálezů, 0 blokujících, commity 0)', 'kola v journalu')
    k.obsahuje(z, 'E2E nevztahuje-se (žádná oprava nezměnila strom, nasazení a E2E neběžely).', 'E2E v journalu')
    k.obsahuje(z, `touch ${CWD}/docs/.review-passed`, 'marker review-passed'); k.obsahuje(z, 'čočka 0 nálezů; security-review 0 nálezů', 'metodiky v journalu')
    rozhrani(k, volani)

    // Ze souboru kolečka: pole faze se opíše jako seznam a platí stejně.
    const SOUBOR = { ...argsKolecko({ faze: ['bezpecnost'] }), rez: 'kolecko' }
    const zeSouboru = { ...SOUBOR, _pole: Object.keys(SOUBOR).sort(), _delky: Object.fromEntries(Object.keys(SOUBOR).map(x => [x, JSON.stringify(SOUBOR[x]).length])) }
    const f = await spust({ blok: 'blok-kolecko', args: { cwd: CWD, plugin_root: PLUGIN, args_file: 'docs/.kolecko.json' }, odpoved: l => l === 'args:kolečko' ? zeSouboru : null })
    const fk = kontrola(f.volani)
    fk.navrat(f.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true, deploy: { stav: 'nevztahuje-se' }, e2e: { vysledek: 'nevztahuje-se' } })
    fk.pole(fk.jeden('args:kolečko'), ['faze'], 'ARGS')
    fk.rovno(f.volani.map(x => x.label).sort(), ['args:kolečko', 'commit:kolečko:závěr', 'security:kolečko:security-review', 'security:kolečko:čočka', 'závěr:kolečko'], 'volání kolečka ze souboru')
    k.chyby.push(...fk.chyby.map(c => `ze souboru: ${c}`))

    // Nálezy bez opravy, která změnila strom (fix nic nezměnil): pořád bez nasazení a E2E.
    const bezZmeny = await spust({ blok: 'blok-kolecko', args: argsKolecko({ faze: ['bezpecnost'] }), odpoved: l => {
      if (l === 'security:kolečko:čočka') return { nalezu: 1, blokujicich: 0, report_path: `${CWD}/docs/reviews/kolecko-security-cocka.md`, balicky: [{ soubory: ['apps/api/auth.ts'], nalezy: ['S1'], security: true }], follow_up_ids: [] }
      if (/^fix:kolečko:bezpečnost:/.test(l)) return { opraveno: 0, opravene_ids: [], zmenena_mista: [], odmitnuto: [{ id: 'S1', duvod: 'kód chybu nemá' }], typecheck: true, testy_zelene: true }
      return null
    } })
    const b = kontrola(bezZmeny.volani)
    b.navrat(bezZmeny.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true, deploy: { stav: 'nevztahuje-se' }, e2e: { vysledek: 'nevztahuje-se' } })
    b.jeden('fix:kolečko:bezpečnost:1'); b.nic(/^(verify|deploy|e2e-scénáře|e2e):/, 'brána, nasazení nebo E2E bez změny stromu')
    k.chyby.push(...b.chyby.map(c => `oprava bez změny: ${c}`))
    return k.chyby
  },
}
