// 381 · kolečko · stálé pole kontrola (1.15.0, spec A2): mezi fázemi běží rychlá brána (typecheck a cílené testy, bez markeru) a celá kontrola
// jednou před nasazením, i když po poslední rychlé bráně strom nikdo neměnil. Oprava po E2E jde zase celou kontrolou. Bez pole zůstávají
// plné brány po fázích a před nasazením se neopakují. Závěr ověřuje hash každého commitu kolečka, ne jen bezpečnostních (spec E1).
import { argsKolecko, kontrola, rozhrani, e2ePass, oprava, stub } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const PRIKAZ = 'node provoz/nasad.mjs kontrola'
const VYMYSLENY = 'd3d85ca1a5c0b8d3b2b3f8c4e1a6f0d2c7b9e5a1'
const odpoved = l => {
  if (l === 'thermo:kolečko') return stub(l, { nalezu: 1, blokeru: 1, soubory: ['apps/api/a.ts'], nalezy_soubory: [{ id: 'T1', soubory: ['apps/api/a.ts'] }] })
  if (l === 'fix-thermo:kolečko') return oprava({ zmenena_mista: ['apps/api/a.ts: rozdělení'] })
  if (l === 'deploy:kolečko:1') return stub(l, { commit: VYMYSLENY })
  if (l === 'e2e:kolečko:1') return e2ePass(5, { vysledek: 'fail', pass: 4, fail: 1, fail_kriteria: ['AK3 Export: prázdný řádek'] })
  if (l === 'fix-e2e:kolečko:1') return oprava({ zmenena_mista: ['apps/api/export.ts: radky'] })
  if (l === 'závěr:kolečko') return stub(l, { chybejici_commity: [VYMYSLENY] })
  return null
}
const brany = b => b.filter(x => /^verify:kolečko:/.test(x.label))

export default {
  nazev: 'pole kontrola v kolečku: rychlé brány mezi fázemi, celá před nasazením',
  blok: 'blok-kolecko',
  args: argsKolecko({ kontrola: PRIKAZ }),
  odpoved,
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo' })
    const vsechny = brany(volani)
    const thermo = vsechny.find(x => x.label === 'verify:kolečko:thermo:1')
    k.obsahuje(thermo, 'rychlá brána mezi fázemi', 'po thermu rychlá brána')
    k.obsahuje(thermo, 'plnou suitu nepouštěj', 'rychlá brána bez plné suity')
    k.obsahuje(thermo, 'Marker brány nezapisuj', 'rychlá brána bez markeru')
    k.neobsahuje(thermo, 'verify-marker.sh', 'rychlá brána marker nezná')
    const pred = vsechny.filter(x => /před nasazením/.test(x.label))
    k.ok(pred.length === 1, `celá kontrola před nasazením jednou: ${vsechny.map(x => x.label).join(', ')}`)
    for (const b of [...pred, ...vsechny.filter(x => /oprava po E2E/.test(x.label))]) {
      k.obsahuje(b, `spusť celou kontrolu projektu jediným příkazem \`${PRIKAZ}\``, `${b.label}: celá kontrola`)
      k.obsahuje(b, 'verify-marker.sh', `${b.label}: marker`)
    }
    for (const b of vsechny) k.ok(/typecheck z cache sem nepatří/.test(b.schema.properties.z_cache.description), `${b.label}: z_cache platí jen pro testy`)
    k.ok(vsechny.some(x => /oprava po E2E/.test(x.label)), 'brána po opravě po E2E')
    k.ok(logy.some(l => l.startsWith('rychlá brána po thermo zelená')), 'log rychlé brány')
    for (const d of volani.filter(x => /^deploy:kolečko/.test(x.label))) k.obsahuje(d, 'znovu ji nepouštěj', 'nasazení kontrolu neopakuje')
    // Hash, který git nezná, závěr dostane k ověření a návrat ho mezi commity nenese.
    k.obsahuje(k.jeden('závěr:kolečko'), VYMYSLENY, 'závěr ověřuje commit nasazení')
    k.ok(v && !v.commity.includes(VYMYSLENY) && v.chybejici_commity.includes(VYMYSLENY), `vymyšlený hash: ${JSON.stringify(v && [v.commity, v.chybejici_commity])}`)
    rozhrani(k, volani)

    const bez = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved })
    for (const x of bez.volani) k.ok(!/rychlá brána mezi fázemi|celou kontrolu projektu/i.test(x.prompt), `bez pole kontrola, ${x.label}: zadání ji zmiňuje`)
    // Projekt, který nasazuje uživatel, plnou bránu před nasazením pro doklad nepotřebuje, commity fází ale zůstávají doložené plnou bránou.
    const commitOnly = await spust({ blok: 'blok-kolecko', args: argsKolecko({ kontrola: PRIKAZ, deploy_mode: 'commit-only' }), odpoved })
    for (const b of brany(commitOnly.volani)) k.neobsahuje(b, 'rychlá brána mezi fázemi', `commit-only, ${b.label}: plná brána`)
    return k.chyby
  },
}
