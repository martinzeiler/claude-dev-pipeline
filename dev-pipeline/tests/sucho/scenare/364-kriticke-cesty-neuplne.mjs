// 364 · stavba · zkouška kritických cest má tři výsledky: prosly, selhaly a neuplne (nástroj neprošel všechny cesty). Neúplná zkouška
// není průchod a blok s ní zachází jako se selhanou: pokus končí ve fázi deploy s hláškou „zkouška kritických cest neúplná: …“, nikdy
// jako infra (ani když agent k failed přidal infra: true), a platí i tehdy, když agent vrátil success; historie nasazení ji vede jako
// failed a commit_hlavni ho nebere za nasazený. Další pokus jde celý s příčinou, ne dorovnáním deploye. V projektu se slotem nese selhaný
// návrat i soubor výsledku selhání slot, který běh při nasazení vzal.
import { argsStavby, kontrola, stub, deploySeSlotem, souborVysledku, SLOT, SLOT_JMENO } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const KC = { stav: 'neuplne', detail: '4 cesty z 6, „E-mail redakci“ a „Uložení poptávky“ se nezměřily' }
const neuplna = (extra, slot) => l => {
  if (l === 'implement:řez 05:1') return stub(l, { follow_ups: ['FU-364'] })
  if (/^deploy:řez 05:(p\d:)?1$/.test(l)) return (slot ? deploySeSlotem : stub)(l, { stav: 'failed', duvod: 'nasazovací příkaz skončil kódem 1', kriticke_cesty: KC, ...extra })
  return null
}

export default {
  nazev: 'kritické cesty neúplné: selhání fáze deploy, ne průchod ani infra',
  blok: 'blok-stavby',
  args: argsStavby({ kriticke_cesty_seznam: 'docs/kriticke-cesty.json', max_pokusu: 1 }),
  odpoved: neuplna({}),
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'selhalo', faze: 'deploy', pokusy: 1, kriticke_cesty: KC, commit_hlavni: '' })
    k.ok(v && !v.infra && !v.nejdriv, `selhání není infra ani odklad: ${JSON.stringify(v && [v.infra, v.nejdriv])}`)
    k.ok(v && (v.detail || '').startsWith('zkouška kritických cest neúplná: 4 cesty z 6, „E-mail redakci“ a „Uložení poptávky“ se nezměřily; nasazovací příkaz skončil kódem 1'), `návrat.detail: ${v && v.detail}`)
    k.nic(/^(e2e:|uzavření:řez 05:zastaveno)/, 'po neúplné zkoušce se neměří ani nezastavuje')
    k.obsahuje(k.jeden('uzavření:řez 05:selhání'), `"kriticke_cesty":${JSON.stringify(KC)}`, 'zkouška v JSON souboru výsledku selhání')
    const d = k.jeden('deploy:řez 05:1')
    k.obsahuje(d, '(stav prosly, selhaly nebo neuplne, do detail počet cest a první selhanou nebo nezměřenou)', 'zadání jmenuje všechny tři výsledky')
    k.obsahuje(d, 'Stav prosly piš jen tehdy, když to řádek zkoušky ve výstupu říká; zkouška, která neprošla všechny cesty, je neuplne.', 'prosly jen podle řádku nástroje')

    // Agent přidal infra: true: pořád selhání pokusu, žádné zastavení.
    const sInfra = await spust({ blok: 'blok-stavby', args: this.args, odpoved: neuplna({ infra: true, infra_trida: 'clovek' }) })
    k.navrat(sInfra.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy' })
    // Agent vrátil success s neúplnou zkouškou: selhání pokusu, historie ho vede jako failed.
    const sSuccess = await spust({ blok: 'blok-stavby', args: this.args, odpoved: neuplna({ stav: 'success', duvod: '' }) })
    k.navrat(sSuccess.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', commit_hlavni: '' })
    k.rovno(((sSuccess.vysledek && sSuccess.vysledek.nasazeni) || []).map(x => x.stav), ['failed'], 'success s neúplnou zkouškou vede historie jako failed')
    k.ok(sSuccess.vysledek && (sSuccess.vysledek.detail || '').startsWith('zkouška kritických cest neúplná: 4 cesty z 6'), `detail při success: ${sSuccess.vysledek && sSuccess.vysledek.detail}`)

    // Tři pokusy: další pokus jde celý přes implementaci s příčinou, ne dorovnáním deploye.
    const tri = await spust({ blok: 'blok-stavby', args: argsStavby({ kriticke_cesty_seznam: 'docs/kriticke-cesty.json' }), odpoved: neuplna({ stav: 'success', duvod: '' }) })
    const m = kontrola(tri.volani)
    m.navrat(tri.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', pokusy: 3 })
    m.obsahuje(m.jeden('implement:řez 05:2'), 'zkouška kritických cest neúplná: 4 cesty z 6', 'příčina v zadání dalšího pokusu')
    m.neobsahuje(m.jeden('deploy:řez 05:p2:1'), 'Dorovnání: minulý pokus selhal jen na krocích po nasazení', 'dorovnání deploye po neúplné zkoušce')
    m.jeden('diagnose:řez 05')
    k.chyby.push(...m.chyby.map(x => `tři pokusy: ${x}`))

    // Projekt se slotem: slot je vzatý, i když nasazení neprošlo; selhaný návrat i soubor výsledku selhání ho nesou.
    const seSlotem = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT, max_pokusu: 1 }), odpoved: neuplna({}, true) })
    k.navrat(seSlotem.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', slot: SLOT_JMENO, kriticke_cesty: KC })
    k.rovno((souborVysledku(seSlotem.volani, 'uzavření:řez 05:selhání') || {}).slot, SLOT_JMENO, 'soubor výsledku selhání nese slot')
    return k.chyby
  },
}
