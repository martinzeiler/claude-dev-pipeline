// 377 · stavba · projekt se zkušebním slotem: slot může běhu chybět i u pozdějších nasazení řezu, kdy ho už jednou vzal (držený slot
// nese cizí commit, kód 4). Dorovnání prostředí po E2E (nasazení 2) i nasazení bezpečnostní opravy po E2E (nasazení 3) pak vracejí
// bez-slotu a blok zastaví stejně jako u prvního nasazení: fáze ceka-na-slot, obnova_od deploy, bez infra a nejdriv, pokus se nepočítá.
// Návrat i soubor zastavení nesou slot z prvního nasazení a soubor i snímky, které E2E do té doby pořídilo.
import { argsStavby, kontrola, e2ePass, oprava, deploySeSlotem, deployBezSlotu, snimek, souborZastaveni, SLOT, SLOT_JMENO } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const CIZI = 'slot: zk1 nese cizí commit 9f3c2aa · větev vize/jina'
const SNIMKY = [snimek('detail', 'pred'), snimek('detail', 'po')]
const STOP = { ok: true, vysledek: 'zastaveno', faze: 'ceka-na-slot', obnova_od: 'deploy', detail: CIZI, pokusy: 1, slot: SLOT_JMENO }
const bezInfra = v => !!v && !['infra', 'infra_trida', 'nejdriv'].some(p => p in v)

export default {
  nazev: 'slot: bez slotu u dorovnání prostředí a u bezpečnostní opravy po E2E',
  blok: 'blok-stavby',
  args: argsStavby({ slot: SLOT }),
  // E2E hlásí vadu nasazení (na slotu neběží commit řezu): dorovnání prostředí je nasazení 2 a to slot nedostane.
  odpoved(label) {
    if (label === 'deploy:řez 05:1') return deploySeSlotem(label)
    if (label === 'e2e:řez 05:1') return e2ePass(8, { prostredi_nasazeni: 'na slotu neběží commit řezu' })
    if (label === 'deploy:řez 05:2') return deployBezSlotu(label, { duvod: CIZI })
    return null
  },
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, STOP)
    k.ok(bezInfra(v), `zastavení bez infra a nejdriv: ${JSON.stringify(v && [v.infra, v.infra_trida, v.nejdriv])}`)
    k.rovno(v && v.nasazeni && v.nasazeni.map(x => x.stav), ['success', 'bez-slotu'], 'historie nasazení')
    const d2 = k.jeden('deploy:řez 05:2')
    k.obsahuje(d2, '(dorovnání prostředí po E2E)', 'druhé nasazení je dorovnání prostředí'); k.obsahuje(d2, 'dalkove.py slot vezmi', 'dorovnání si bere slot')
    k.pocet(/^e2e:/, 1, 'po dorovnání bez slotu se neměří znovu'); k.nic(/^(implement:řez 05:2|uzavření:řez 05$)/, 'pokus se nespotřeboval')
    k.rovno((souborZastaveni(volani) || {}).slot, SLOT_JMENO, 'soubor zastavení nese slot z prvního nasazení')

    // E2E prošlo se snímky a našlo závažný nález mimo kritéria: nasazení bezpečnostní opravy (nasazení 3) slot nedostane.
    const sec = await spust({ blok: 'blok-stavby', args: this.args, odpoved: l => {
      if (l === 'deploy:řez 05:1') return deploySeSlotem(l)
      if (l === 'e2e:řez 05:1') return e2ePass(8, { zavazne_mimo_ak: ['ZAV-377 export bez ověření role'], snimky: SNIMKY })
      if (l === 'fix-security:řez 05') return oprava({ zmenena_mista: ['apps/sucho/export.ts: role'] })
      if (l === 'deploy:řez 05:3') return deployBezSlotu(l, { duvod: CIZI })
      return null
    } })
    const m = kontrola(sec.volani)
    m.navrat(sec.vysledek, STOP)
    m.ok(bezInfra(sec.vysledek), `zastavení bez infra a nejdriv: ${JSON.stringify(sec.vysledek && [sec.vysledek.infra, sec.vysledek.nejdriv])}`)
    m.obsahuje(m.jeden('deploy:řez 05:3'), 'dalkove.py slot vezmi', 'nasazení bezpečnostní opravy si bere slot')
    m.nic(/^uzavření:řez 05$/, 'řez se bez nasazené bezpečnostní opravy neuzavírá')
    const soubor = souborZastaveni(sec.volani)
    m.rovno(soubor && [soubor.faze, soubor.slot, soubor.snimky], ['ceka-na-slot', SLOT_JMENO, SNIMKY], 'soubor zastavení: fáze, slot a snímky E2E')
    k.chyby.push(...m.chyby.map(c => `bezpečnostní oprava: ${c}`))
    return k.chyby
  },
}
