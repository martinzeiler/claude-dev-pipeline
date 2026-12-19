// 370 · kolečko · zkouška kritických cest má tři výsledky: prosly, selhaly a neuplne. Neúplná zkouška (nástroj neprošel všechny cesty)
// není průchod: kolečko s ní zachází jako se selhanou, nasazení je failed bez infra, ať agent vrátil success, failed, nebo failed s infra.
// Kolečko selže ve fázi deploy (ne deploy-infra) s hláškou „zkouška kritických cest neúplná: …“, obnova jde od deploye, E2E ani závěr
// neběží. Návrat nese kriticke_cesty se stavem neuplne. Zadání nasazení jmenuje všechny tři výsledky.
import { argsKolecko, kontrola, stub, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const NEUPLNE = { stav: 'neuplne', detail: 'kritické cesty: 4/6, e-mail redakci a uložení poptávky se nezměřily' }
const deploy = extra => l => l === 'deploy:kolečko:1' ? stub(l, extra) : null

export default {
  nazev: 'kolečko: neúplná zkouška kritických cest je selhání nasazení',
  blok: 'blok-kolecko',
  args: argsKolecko({ kriticke_cesty_seznam: 'provoz/kriticke-cesty.json' }),
  odpoved: deploy({ stav: 'success', kriticke_cesty: NEUPLNE }),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'selhalo', faze: 'deploy', obnova_od: 'deploy', kriticke_cesty: NEUPLNE, review_passed: false })
    k.ok(v && !('infra' in v) && !('infra_trida' in v), `bez infra: ${JSON.stringify(v && [v.infra, v.infra_trida])}`)
    k.ok(S(v && v.detail).startsWith('zkouška kritických cest neúplná: kritické cesty: 4/6, e-mail redakci a uložení poptávky se nezměřily'), `návrat.detail: ${JSON.stringify(v && v.detail)}`)
    k.rovno(v && v.deploy && v.deploy.stav, 'failed', 'návrat.deploy.stav')
    k.nic(/^(e2e-scénáře|e2e|závěr|commit):/, 'po neúplné zkoušce kritických cest')
    k.ok(logy.some(l => l.startsWith('deploy: zkouška kritických cest neúplná (kritické cesty: 4/6')), 'log neúplné zkoušky při stavu success')
    const d = k.jeden('deploy:kolečko:1')
    k.obsahuje(d, '(stav prosly, selhaly nebo neuplne, v detail počet cest a první selhaná nebo nezměřená)', 'zadání jmenuje všechny tři výsledky')
    k.obsahuje(d, 'Stav prosly vrať jen tehdy, když ho řádek zkoušky ve výstupu příkazu uvádí; neuplne znamená, že zkouška neprošla všechny cesty.', 'prosly jen podle řádku nástroje')

    // Agent vrátil failed s infra, nebo failed s vlastním důvodem: výsledek je stejný, původní důvod zůstává v závorce.
    for (const [jmeno, extra] of [['agent vrátil infra', { stav: 'failed', infra: true, infra_trida: 'platforma', duvod: 'příkaz skončil kódem 1', kriticke_cesty: NEUPLNE }], ['agent vrátil failed', { stav: 'failed', duvod: 'nasazovací příkaz skončil kódem 1', kriticke_cesty: NEUPLNE }]]) {
      const b = await spust({ blok: 'blok-kolecko', args: this.args, odpoved: deploy(extra) })
      const m = kontrola(b.volani)
      m.navrat(b.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', obnova_od: 'deploy', kriticke_cesty: NEUPLNE })
      m.ok(b.vysledek && !('infra' in b.vysledek) && !('infra_trida' in b.vysledek), `bez infra: ${JSON.stringify(b.vysledek && [b.vysledek.infra, b.vysledek.infra_trida])}`)
      m.ok(/^zkouška kritických cest neúplná: kritické cesty: 4\/6.* \((příkaz|nasazovací příkaz) skončil kódem 1\)$/.test(S(b.vysledek && b.vysledek.detail)), `detail s původním důvodem: ${JSON.stringify(b.vysledek && b.vysledek.detail)}`)
      m.nic(/^(e2e-scénáře|e2e|závěr|commit):/, 'po neúplné zkoušce kritických cest')
      k.chyby.push(...m.chyby.map(c => `${jmeno}: ${c}`))
    }
    return k.chyby
  },
}
