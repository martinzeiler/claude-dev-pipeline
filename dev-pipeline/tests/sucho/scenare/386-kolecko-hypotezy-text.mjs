// 386 · kolečko · 1.16.0 (spec A3): přednostní nález orchestrátora (hypotezy.text) jde do zadání code-review a E2E a do ničeho jiného. Dřív ho
// kolečko převzít neumělo a hypotezy v jiném tvaru skončily až na „opis nesedí“. Bez textu zůstávají zadání beze změny.
import { argsKolecko, kontrola, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const TEXT = 'přepočet ceny u dětské slevy dává v poptávce jinou částku než v ceníku. TEXT-386'
const jde = l => /^(review:kolečko:1|e2e:kolečko:)/.test(l)
export default {
  nazev: 'kolečko: přednostní nález orchestrátora v zadání code-review a E2E',
  blok: 'blok-kolecko',
  args: argsKolecko({ hypotezy: { text: TEXT } }),
  odpoved: () => null,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo' })
    const s = volani.filter(x => x.prompt.includes('TEXT-386'))
    k.ok(s.some(x => /^review:/.test(x.label)) && s.some(x => /^e2e:/.test(x.label)), `text dostali: ${s.map(x => x.label).join(', ') || 'nikdo'}`)
    k.rovno(s.filter(x => !jde(x.label)).map(x => x.label), [], 'text mimo code-review a E2E')
    k.obsahuje(k.jeden('review:kolečko:1'), `Hypotézy orchestrátora, ne fakta: ověř je v kódu jako první: „${TEXT}“.`, 'zadání code-review')
    // Ze souboru kolečka: text projde opisem podle _pole a _delky.
    const SOUBOR = { ...argsKolecko({ hypotezy: { text: TEXT } }), rez: 'kolecko' }
    const _delky = Object.fromEntries(Object.keys(SOUBOR).map(p => [p, JSON.stringify(SOUBOR[p]).length]))
    const zeSouboru = { ...SOUBOR, _pole: Object.keys(SOUBOR), _delky }
    const so = await spust({ blok: 'blok-kolecko', args: { cwd: CWD, plugin_root: SOUBOR.plugin_root, args_file: 'docs/.kolecko.json' }, odpoved: l => /^args:/.test(l) ? zeSouboru : null })
    k.ok(so.vysledek && so.vysledek.ok, `ze souboru: ${JSON.stringify(so.vysledek && so.vysledek.duvod)}`)
    k.ok(so.volani.some(x => /^e2e:/.test(x.label) && x.prompt.includes('TEXT-386')), 'ze souboru: text v zadání E2E')
    const nacteni = so.volani.find(x => /^args:/.test(x.label))
    k.ok(/"?text"?/.test(JSON.stringify((nacteni.schema || {}).properties.hypotezy)), 'schéma args zná hypotezy.text')
    const bez = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: () => null })
    k.ok(!bez.volani.some(x => /Hypotézy orchestrátora/.test(x.prompt)), 'bez textu se zadání nemění')
    const dlouhe = await spust({ blok: 'blok-kolecko', args: argsKolecko({ hypotezy: { text: 'x'.repeat(2001) } }), odpoved: () => null })
    k.ok(dlouhe.vysledek && dlouhe.vysledek.ok === false && /hypotezy\.text nad 2 000 znaků/.test(dlouhe.vysledek.duvod || ''), `nad mez: ${JSON.stringify(dlouhe.vysledek)}`)
    return k.chyby
  },
}
