// 311 · stavba · 1.13.0 (spec E5): příkazy nasazení z návratu deploye (prikazy: [{cil, prikaz}]) jdou s historií nasazení do souboru výsledku
// stavby, u hotového i selhaného řezu. Návrat je nese taky, když soubor výsledku nevznikl; zkrácený návrat selhání drží příkaz do 160
// znaků. Záznam bez příkazu blok zahodí.
import { argsStavby, kontrola, stub } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const PRIKAZY = [{ cil: 'api', prikaz: 'pnpm --filter api exec wrangler deploy --env production' }, { cil: 'worker-ulohy', prikaz: 'pnpm --filter ulohy exec wrangler deploy --env production -c apps/ulohy/wrangler.toml' }]
const DLOUHY = `wrangler deploy --env production ${'--var X:1 '.repeat(40)}`.trim()

export default {
  nazev: 'příkazy nasazení v historii a v souboru výsledku',
  blok: 'blok-stavby',
  args: argsStavby(),
  odpoved(label) {
    if (label === 'deploy:řez 05:1') return stub(label, { prikazy: [...PRIKAZY, { cil: 'prázdný', prikaz: '  ' }] })
    return null
  },
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', pokusy: 1 })
    k.rovno(v && v.nasazeni && v.nasazeni[0] && v.nasazeni[0].prikazy, PRIKAZY, 'návrat.nasazeni[0].prikazy (uzavření soubor nezapsalo)')
    k.obsahuje(k.jeden('uzavření:řez 05'), `"prikazy":${JSON.stringify(PRIKAZY)}`, 'příkazy v JSON souboru výsledku')

    // Uzavření soubor zapsalo: návrat nese jen počet nasazení, příkazy jsou v souboru.
    const zapsano = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: l => l === 'uzavření:řez 05' ? stub(l, { vysledek_soubor: 'docs/.vysledek-stavba-05.json' }) : this.odpoved(l) })
    k.ok(zapsano.vysledek && zapsano.vysledek.nasazeni_pocet === 1 && !zapsano.vysledek.nasazeni, `návrat se souborem: ${JSON.stringify(zapsano.vysledek && [zapsano.vysledek.nasazeni_pocet, zapsano.vysledek.nasazeni])}`)

    // Selhaný řez (krok po nasazení selže, jediný pokus): soubor výsledku selhání nese příkazy celé, zkrácený návrat do 160 znaků.
    const sel = await spust({ blok: 'blok-stavby', args: argsStavby({ max_pokusu: 1 }), odpoved: (l) => {
      if (l === 'implement:řez 05:1') return stub(l, { follow_ups: ['FU-311'] })
      if (l === 'deploy:řez 05:1') return stub(l, { prikazy: [{ cil: 'api', prikaz: DLOUHY }], kroky_po_nasazeni: [{ id: 1, krok: 'purge keše', stav: 'selhalo', duvod: '500' }] })
      if (l === 'uzavření:řez 05:selhání') return { ok: false, thermo_nesesouhlaseno: 0, chybejici_doklady: [] }
      return null
    } })
    const m = kontrola(sel.volani)
    m.navrat(sel.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy' })
    m.obsahuje(m.jeden('uzavření:řez 05:selhání'), `"prikazy":[{"cil":"api","prikaz":"${DLOUHY}"}]`, 'příkazy v JSON souboru výsledku selhání')
    const p = sel.vysledek && sel.vysledek.nasazeni && sel.vysledek.nasazeni[0] && sel.vysledek.nasazeni[0].prikazy
    m.ok(Array.isArray(p) && p.length === 1 && p[0].cil === 'api' && p[0].prikaz === DLOUHY.slice(0, 160), `zkrácený návrat selhání: ${JSON.stringify(p)}`)
    k.chyby.push(...m.chyby.map(x => `selhání: ${x}`))
    return k.chyby
  },
}
