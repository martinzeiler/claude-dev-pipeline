// 393 · stavba · 1.16.0 seznamy v zadáních celé: kroky, které předchozí nasazení už provedlo, dostane dorovnání všechny (dřív ořez spojeného
// textu na 1 200 znaků; krok za ním by deploy pustil znovu), stejně hypotézy z kontroly PRD, které má stavba ověřit jako první. Dlouhý volný
// text strop má, ale zadání řekne, že je zkrácený a kde je celý.
import { argsStavby, kontrola, stub } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const N = 24
const krok = i => `KROK-393-${i} přepočet sloupce ${'x'.repeat(180)} konec-${i}`
const kroky = (posledni, prvni) => [...Array.from({ length: N }, (_, i) => ({ id: i + 1, krok: krok(i + 1), stav: prvni ? 'provedeno' : 'vynechano', duvod: prvni ? '' : 'provedeno v předchozím nasazení' })), { id: N + 1, krok: 'PURGE-393 keše', stav: posledni, duvod: posledni === 'selhalo' ? '403 z API' : '' }]
const HYP = Array.from({ length: 12 }, (_, i) => ({ id: `N${i + 1}`, kriterium: `AK${i + 1}`, hypoteza: `HYP-393-${i + 1} ${'y'.repeat(400)} konec-hyp-${i + 1}` }))
const TEXT = `ROZHODNUTI-393 ${'z'.repeat(2400)}`

export default {
  nazev: 'provedené kroky a hypotézy v zadání celé, zkrácený text přiznaný',
  blok: 'blok-stavby',
  args: argsStavby({ hypotezy: { text: [TEXT], overit_prvni: HYP } }),
  odpoved(label, p, o, stav) {
    if (label !== 'deploy:řez 05:1') return null
    return stub(label, { kroky_po_nasazeni: stav.pocty[label] === 1 ? kroky('selhalo', true) : kroky('provedeno', false) })
  },
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', pokusy: 2 })
    const d2 = volani.filter(x => x.label === 'deploy:řez 05:1')[1]
    for (let i = 1; i <= N; i++) k.obsahuje(d2, `${i}. ${krok(i)}`, `provedený krok ${i} v dorovnání`)
    const im = k.jeden('implement:řez 05:1')
    for (const h of HYP) k.obsahuje(im, `${h.id} (${h.kriterium}): ${h.hypoteza}`, `hypotéza ${h.id} celá`)
    k.obsahuje(im, `… [zkráceno z ${TEXT.length} znaků] Celé znění: pole hypotezy v docs/.stavba-05.json.`, 'přiznané zkrácení')
    // Nad strop zadání jdou jen celé položky a věta řekne, kolik jich chybí.
    const MNOHO = Array.from({ length: 40 }, (_, i) => ({ id: `N${i + 1}`, kriterium: `AK${i + 1}`, hypoteza: `HYP-393-${i + 1} ${'y'.repeat(570)} konec-hyp-${i + 1}` }))
    const m = await spust({ blok: 'blok-stavby', args: argsStavby({ hypotezy: { overit_prvni: MNOHO } }), odpoved: () => null })
    const im2 = m.volani.find(x => x.label === 'implement:řez 05:1'), vejde = MNOHO.filter(h => im2 && im2.prompt.includes(h.hypoteza)).length
    k.ok(vejde > 25 && vejde < 40 && im2.prompt.includes(`… a ${40 - vejde} dalších položek nad strop zadání`), `strop zadání: ${vejde} z 40 celých`)
    return k.chyby
  },
}
