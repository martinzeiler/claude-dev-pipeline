// 321 · stavba · 1.13.0 (spec A5): zkouška kritických cest selhala. Pokus končí ve fázi deploy a není to infra: blok nezastaví, ani když
// agent k failed přidal infra: true, a selhání platí i tehdy, když agent vrátil success. Další pokus jde celý (implementace s příčinou),
// ne jen dorovnáním deploye; nasazení vede historie jako failed a commit_hlavni ho nebere za nasazený. Návrat i soubor výsledku
// selhaného řezu nesou kriticke_cesty.
import { argsStavby, kontrola, stub } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const KC = { stav: 'selhaly', detail: '11 cest z 12, selhala „Objednávka do košíku“ (500)' }
const selhani = extra => l => {
  if (l === 'implement:řez 05:1') return stub(l, { follow_ups: ['FU-321'] })
  if (/^deploy:řez 05:(p\d:)?1$/.test(l)) return stub(l, { stav: 'failed', duvod: 'nasazovací příkaz skončil kódem 1', kriticke_cesty: KC, ...extra })
  return null
}

export default {
  nazev: 'kritické cesty selhaly: selhání fáze deploy, ne infra',
  blok: 'blok-stavby',
  args: argsStavby({ kriticke_cesty_seznam: 'docs/kriticke-cesty.json', max_pokusu: 1 }),
  odpoved: selhani({}),
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'selhalo', faze: 'deploy', pokusy: 1, kriticke_cesty: KC, commit_hlavni: '' })
    k.ok(v && !v.infra && !v.nejdriv, `selhání není infra ani odklad: ${JSON.stringify(v && [v.infra, v.nejdriv])}`)
    k.ok(v && /^zkouška kritických cest selhala: 11 cest z 12, selhala „Objednávka do košíku“ \(500\); nasazovací příkaz skončil kódem 1/.test(v.detail || ''), `návrat.detail: ${v && v.detail}`)
    k.nic(/^(e2e:|uzavření:řez 05:zastaveno)/, 'po selhané zkoušce se neměří ani nezastavuje')
    k.obsahuje(k.jeden('uzavření:řez 05:selhání'), `"kriticke_cesty":${JSON.stringify(KC)}`, 'zkouška v JSON souboru výsledku selhání')

    // Agent přidal infra: true: pořád selhání pokusu, žádné zastavení.
    const sInfra = await spust({ blok: 'blok-stavby', args: this.args, odpoved: selhani({ infra: true, infra_trida: 'clovek' }) })
    k.navrat(sInfra.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy' })
    // Agent vrátil success se selhanou zkouškou: selhání pokusu, historie ho vede jako failed.
    const sSuccess = await spust({ blok: 'blok-stavby', args: this.args, odpoved: selhani({ stav: 'success', duvod: '' }) })
    k.navrat(sSuccess.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', commit_hlavni: '' })
    k.rovno(((sSuccess.vysledek && sSuccess.vysledek.nasazeni) || []).map(x => x.stav), ['failed'], 'success se selhanou zkouškou vede historie jako failed')

    // Tři pokusy: další pokus jde celý přes implementaci s příčinou, ne dorovnáním deploye.
    const tri = await spust({ blok: 'blok-stavby', args: argsStavby({ kriticke_cesty_seznam: 'docs/kriticke-cesty.json' }), odpoved: selhani({ stav: 'success', duvod: '' }) })
    const m = kontrola(tri.volani)
    m.navrat(tri.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', pokusy: 3 })
    m.obsahuje(m.jeden('implement:řez 05:2'), 'zkouška kritických cest selhala: 11 cest z 12', 'příčina v zadání dalšího pokusu')
    m.neobsahuje(m.jeden('deploy:řez 05:p2:1'), 'Dorovnání: minulý pokus selhal jen na krocích po nasazení', 'dorovnání deploye po selhané zkoušce')
    m.obsahuje(m.jeden('deploy:řez 05:p2:1'), 'zkouška kritických cest selhala', 'deploy dalšího pokusu zná příčinu')
    m.jeden('diagnose:řez 05')
    k.chyby.push(...m.chyby.map(x => `tři pokusy: ${x}`))
    return k.chyby
  },
}
