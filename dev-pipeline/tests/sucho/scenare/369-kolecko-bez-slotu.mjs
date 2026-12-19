// 369 · kolečko · projekt se zkušebním slotem: žádný slot není volný, agent nasazení nic necommitnul a vrátil stav bez-slotu. Kolečko
// zastaví s fází ceka-na-slot a obnovou od deploye, důvod ze skriptu nese detail; není to infra, odklad ani selhání: návrat nenese infra
// ani nejdriv a scénáře E2E, E2E ani závěr se nespustí. Obnova od deploye přeměří bránu a nasadí. Bez slotu při druhém nasazení (oprava
// po E2E) nese návrat slot z prvního nasazení a snímky kola 1; při nasazení bezpečnostní opravy po E2E jde nález navíc majiteli.
// Mimo projekt se slotem (bez pole slot, nebo když nasazuje uživatel) a u commitu bez nasazení není bez-slotu čekání na slot: nasazení
// selhalo bez infra, kolečko selže ve fázi deploy; commit závěru se stavem bez-slotu je selhaný commit.
import { argsKolecko, kontrola, stub, e2ePass, oprava, deploySeSlotem, deployBezSlotu, snimek, SLOT, SLOT_JMENO, BEZ_SLOTU, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const Z = 'ZNACKA-369', CIZI = 'slot: zk1 nese cizí commit 9f3c2aa · větev vize/jina'
const SNIMKY = [snimek('export', 'pred', 'desktop', 'kolecko'), snimek('export', 'po', 'desktop', 'kolecko')]

export default {
  nazev: 'kolečko se slotem: bez volného slotu zastaví s fází ceka-na-slot',
  blok: 'blok-kolecko',
  args: argsKolecko({ slot: SLOT }),
  odpoved: l => l === 'deploy:kolečko:1' ? deployBezSlotu(l) : null,
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'zastaveno', faze: 'ceka-na-slot', detail: BEZ_SLOTU, obnova_od: 'deploy', review_passed: false, deploy: { stav: 'bez-slotu', commit: '' } })
    k.pole(k.jeden('deploy:kolečko:1'), ['slot'], 'DEPLOY')
    k.obsahuje(k.jeden('deploy:kolečko:1'), 'při jakémkoli jiném kódu, pádu skriptu nebo výstupu bez řádku „slot:“ necommituj, nenasazuj a vrať failed s infra: true, infra_trida: clovek', 'jiný výsledek slot vezmi')
    k.ok(v && !('infra' in v) && !('infra_trida' in v) && !('nejdriv' in v) && !('slot' in v) && !('snimky_pocet' in v), `návrat bez infra, nejdriv, slotu a snímků: ${JSON.stringify(v && [v.infra, v.infra_trida, v.nejdriv, v.slot, v.snimky_pocet])}`)
    k.nic(/^(e2e|e2e-scénáře|závěr|commit):kolečko/, 'bez slotu nic dalšího')
    k.pocet(/^deploy:/, 1, 'jedno nasazení')
    k.ok(logy.some(l => l === `kolečko zastaveno: čeká na slot (${BEZ_SLOTU}); čeká na obnovu od fáze deploy`), `log zastavení: ${JSON.stringify(logy.slice(-1))}`)

    // Obnova od fáze z návratu: fáze oprav z cache, brána před nasazením a nasazení živě se značkou.
    const obnova = await spust({ blok: 'blok-kolecko', args: argsKolecko({ slot: SLOT, obnova: { od_faze: v ? v.obnova_od : 'deploy', znacka: Z } }), odpoved: l => l === 'deploy:kolečko:1' ? deploySeSlotem(l) : null }, { cache: volani })
    const o = kontrola(obnova.volani)
    o.navrat(obnova.vysledek, { ok: true, vysledek: 'hotovo', slot: SLOT_JMENO, snimky_pocet: 0 })
    o.rovno(obnova.volani.filter(x => !x.z_cache).map(x => x.label), ['verify:kolečko:před nasazením:1', 'deploy:kolečko:1', 'e2e-scénáře:kolečko', 'e2e:kolečko:1', 'závěr:kolečko', 'commit:kolečko:závěr'], 'živá volání obnovy')
    const d = o.jeden('deploy:kolečko:1')
    o.obsahuje(d, Z, 'značka obnovy v nasazení'); o.obsahuje(d, `dalkove.py slot vezmi ${CWD}`, 'slot vezmi i po obnově')
    k.chyby.push(...o.chyby.map(c => `obnova: ${c}`))

    // Druhé nasazení (oprava po E2E) slot nedostalo: návrat nese slot z prvního nasazení a snímky kola 1 (soubor výsledku nevznikl).
    const druhe = await spust({ blok: 'blok-kolecko', args: this.args, odpoved: l => {
      if (l === 'deploy:kolečko:1') return deploySeSlotem(l)
      if (l === 'e2e:kolečko:1') return e2ePass(5, { vysledek: 'fail', pass: 4, fail: 1, fail_kriteria: ['AK3 Export: prázdný řádek'], snimky: SNIMKY })
      if (l === 'fix-e2e:kolečko:1') return oprava({ zmenena_mista: ['apps/api/export.ts: radky'] })
      if (l === 'deploy:kolečko:2') return deployBezSlotu(l, { duvod: CIZI })
      return null
    } })
    const m = kontrola(druhe.volani)
    m.navrat(druhe.vysledek, { ok: true, vysledek: 'zastaveno', faze: 'ceka-na-slot', detail: CIZI, obnova_od: 'deploy', slot: SLOT_JMENO, snimky_pocet: 2, snimky: SNIMKY })
    m.nic(/^(e2e:kolečko:2|závěr:kolečko)/, 'po druhém nasazení bez slotu')
    k.chyby.push(...m.chyby.map(c => `druhé nasazení: ${c}`))

    // Nasazení bezpečnostní opravy po E2E slot nedostalo: zastavení s fází ceka-na-slot a neopravený nález jde majiteli s důvodem.
    const treti = await spust({ blok: 'blok-kolecko', args: this.args, odpoved: l => {
      if (l === 'deploy:kolečko:1') return deploySeSlotem(l)
      if (l === 'e2e:kolečko:1') return e2ePass(5, { zavazne_mimo_ak: ['ZAV-369 export bez ověření role'] })
      if (l === 'fix-security:kolečko:e2e') return oprava({ zmenena_mista: ['apps/api/export.ts: role'] })
      if (l === 'deploy:kolečko:3') return deployBezSlotu(l, { duvod: CIZI })
      return null
    } })
    const t = kontrola(treti.volani)
    t.navrat(treti.vysledek, { ok: true, vysledek: 'zastaveno', faze: 'ceka-na-slot', detail: `deploy bezpečnostní opravy po E2E: ${CIZI}`, obnova_od: 'deploy', slot: SLOT_JMENO })
    t.ok(JSON.stringify(treti.vysledek && treti.vysledek.rozhodnuti).includes('ZAV-369 export bez ověření role · nasazení opravy čeká na volný slot'), `rozhodnutí o nenasazené opravě: ${JSON.stringify(treti.vysledek && treti.vysledek.rozhodnuti)}`)
    k.chyby.push(...t.chyby.map(c => `nasazení bezpečnostní opravy: ${c}`))

    // Projekt bez slotu a projekt se slotem, který nasazuje uživatel: bez-slotu z agenta je selhání nasazení bez infra, ne zastavení.
    for (const [jmeno, args] of [['projekt bez slotu', {}], ['commit-only se slotem', { slot: SLOT, deploy_mode: 'commit-only' }]]) {
      const b = await spust({ blok: 'blok-kolecko', args: argsKolecko(args), odpoved: l => l === 'deploy:kolečko:1' ? deployBezSlotu(l, { slot: 'zk9', infra: true, infra_trida: 'clovek' }) : null })
      const n = kontrola(b.volani), r = b.vysledek
      n.navrat(r, { ok: true, vysledek: 'selhalo', faze: 'deploy', obnova_od: 'deploy', detail: `agent nasazení vrátil stav bez-slotu v projektu bez zkušebního slotu: ${BEZ_SLOTU}`, review_passed: false })
      n.ok(r && !['infra', 'infra_trida', 'nejdriv', 'slot', 'snimky_pocet'].some(p => p in r), `selhání bez infra, nejdriv a polí slotu: ${JSON.stringify(r && Object.keys(r))}`)
      n.rovno(r && r.deploy && r.deploy.stav, 'failed', 'návrat.deploy.stav')
      n.nic(/^(e2e-scénáře|e2e|závěr|commit):kolečko/, 'po selhaném nasazení')
      n.ok(b.logy.some(l => l === 'deploy: agent vrátil stav bez-slotu v projektu bez zkušebního slotu; platí failed bez infra'), `log: ${JSON.stringify(b.logy.filter(l => /bez-slotu/.test(l)))}`)
      k.chyby.push(...n.chyby.map(c => `${jmeno}: ${c}`))
    }
    // Commit bez nasazení (závěr) v projektu se slotem slot nebere: bez-slotu z něj je selhaný commit, kolečko doběhne a log to řekne.
    const zaver = await spust({ blok: 'blok-kolecko', args: this.args, odpoved: l => l === 'deploy:kolečko:1' ? deploySeSlotem(l) : l === 'commit:kolečko:závěr' ? stub(l, { stav: 'bez-slotu', commit: '', duvod: BEZ_SLOTU }) : null })
    k.navrat(zaver.vysledek, { ok: true, vysledek: 'hotovo', slot: SLOT_JMENO })
    k.ok(zaver.logy.some(l => l.startsWith('závěr: commit docs selhal (agent nasazení vrátil stav bez-slotu u commitu bez nasazení')), `log selhaného commitu závěru: ${JSON.stringify(zaver.logy.filter(l => /závěr: commit/.test(l)))}`)
    return k.chyby
  },
}
