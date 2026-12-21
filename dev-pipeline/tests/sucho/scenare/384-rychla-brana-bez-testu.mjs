// 384 · kolečko · pole kontrola: rychlá brána nad změnou bez souvisejících testů (styly, šablony) je zelená, když agent vrátí bez_testu; bez něj
// je nula prošlých testů dál neproběhlé měření a celé kontrole bez_testu nepomůže. Rychlá brána pouští i rychlé kontroly projektu.
import { argsKolecko, kontrola, oprava, stub } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const PRIKAZ = 'node provoz/nasad.mjs kontrola', RK = 'pnpm lint'
const BEZ = { typecheck: true, suity: [], selhalo: 0, exit_kod: 0, kontroly: [], kontroly_ok: true }
const odpoved = (kde, brana) => l => {
  if (l === 'thermo:kolečko') return stub(l, { nalezu: 1, blokeru: 1, soubory: ['apps/web/a.astro'], nalezy_soubory: [{ id: 'T1', soubory: ['apps/web/a.astro'] }] })
  if (l === 'fix-thermo:kolečko') return oprava({ zmenena_mista: ['apps/web/a.astro: rozdělení'] })
  return l.startsWith(`verify:kolečko:${kde}:`) ? brana : null
}

export default {
  nazev: 'rychlá brána bez souvisejících testů je zelená, celá ne',
  blok: 'blok-kolecko',
  args: argsKolecko({ kontrola: PRIKAZ, rychle_kontroly: RK }),
  odpoved: odpoved('thermo', { ...BEZ, bez_testu: true }),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo' })
    k.nic(/^fix-brana:/, 'oprava zelené rychlé brány')
    k.ok(logy.includes('rychlá brána po thermo zelená: žádné související testy'), `log: ${logy.filter(l => /brána/.test(l)).join(' | ')}`)
    const r = k.jeden('verify:kolečko:thermo:1')
    k.obsahuje(r, 'vrať bez_testu: true', 'pokyn pro změnu bez testů'); k.obsahuje(r, `Spusť i rychlé kontroly nad celým stromem: ${RK}`, 'rychlé kontroly')
    k.neobsahuje(r, 'kontroly_ok je true', 'kontroly bez měření')
    const bezRk = await spust({ blok: 'blok-kolecko', args: argsKolecko({ kontrola: PRIKAZ }), odpoved: this.odpoved })
    k.obsahuje(bezRk.volani.find(x => x.label === 'verify:kolečko:thermo:1'), 'kontroly_ok je true, kontroly pre-commitu pustí commit.', 'bez rychlých kontrol')
    const mlci = await spust({ blok: 'blok-kolecko', args: this.args, odpoved: odpoved('thermo', BEZ) })
    k.navrat(mlci.vysledek, { vysledek: 'selhalo', faze: 'thermo' })
    const cela = await spust({ blok: 'blok-kolecko', args: this.args, odpoved: odpoved('před nasazením', { ...BEZ, bez_testu: true }) })
    k.navrat(cela.vysledek, { vysledek: 'selhalo', faze: 'deploy' })
    const bez = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: odpoved('thermo', { ...BEZ, bez_testu: true }) })
    k.navrat(bez.vysledek, { vysledek: 'selhalo', faze: 'thermo' })
    k.ok(!bez.volani.find(x => /^verify:/.test(x.label)).klice.includes('bez_testu'), 'bez pole kontrola: schéma brány nese bez_testu')
    // Okno nasazení se zmiňuje, jen když ho nese deploy_okno; jinak platí obecné pravidlo odkladu.
    const d = volani.find(x => x.label === 'deploy:kolečko:1')
    k.neobsahuje(d, 'Zakázané okno nasazení z runbooku respektuj', 'okno bez deploy_okno'); k.obsahuje(d, 'Nese-li runbook, pokyn majitele nebo zadání zakázané okno', 'pravidlo odkladu')
    return k.chyby
  },
}
