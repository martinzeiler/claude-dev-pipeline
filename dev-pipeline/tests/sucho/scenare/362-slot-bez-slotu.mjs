// 362 · stavba · projekt se zkušebním slotem: žádný slot není volný (dalkove.py slot vezmi skončil kódem 4), agent nasazení nic
// necommitnul a vrátil stav bez-slotu. Blok zastaví s fází ceka-na-slot a důvodem z výstupu skriptu v detail; pokus se nepočítá, návrat
// nenese infra ani nejdriv (kdy se slot uvolní, blok neví) a E2E, další pokus ani diagnóza neběží. Soubor zastavení vzniká jako u odkladu
// a slot nenese, dokud ho běh nevzal. Návrat nese obnova_od deploy a obnova od něj (i od_faze ceka-na-slot) před nasazením nic nepouští
// živě. Infra selhání nasazení po vzatém slotu nese slot v návratu i v souboru zastavení. Mimo zadání, které slot bere (projekt bez
// slotu, projekt, který nasazuje uživatel, commit bez nasazení), není bez-slotu čekání na slot: je to selhání nasazení bez infra,
// pokus se počítá a další pokus nasazuje znovu.
import { argsStavby, kontrola, stub, e2ePass, oprava, deploySeSlotem, deployBezSlotu, souborZastaveni, SLOT, SLOT_JMENO, BEZ_SLOTU, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const Z = 'ZNACKA-362'
const prvni = l => l === 'implement:řez 05:1' ? { ...stub(l), follow_ups: ['FU-362 z přerušeného běhu'] } : null

export default {
  nazev: 'slot: bez volného slotu blok zastaví s fází ceka-na-slot',
  blok: 'blok-stavby',
  args: argsStavby({ slot: SLOT }),
  odpoved: l => l === 'deploy:řez 05:1' ? deployBezSlotu(l) : prvni(l),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'zastaveno', faze: 'ceka-na-slot', obnova_od: 'deploy', detail: BEZ_SLOTU, pokusy: 1, commit: '', commit_hlavni: '' })
    k.ok(v && !('infra' in v) && !('infra_trida' in v) && !('nejdriv' in v) && !('slot' in v), `návrat bez infra, nejdriv a slotu: ${JSON.stringify(v && [v.infra, v.infra_trida, v.nejdriv, v.slot])}`)
    k.rovno(v && v.nasazeni && v.nasazeni.map(x => [x.stav, x.commit]), [['bez-slotu', '']], 'historie nasazení')
    k.pocet(/^deploy:/, 1, 'jedno nasazení, pokus se nespotřeboval')
    k.nic(/^(e2e|implement:řez 05:2|diagnose|uzavření:řez 05$)/, 'bez slotu se neměří, neopakuje ani neuzavírá')
    k.ok(/docs\/\.vysledek-stavba-05-zastaveno\.json$/.test((v && v.zastaveno_soubor) || ''), `zastaveno_soubor: ${v && v.zastaveno_soubor}`)
    const soubor = souborZastaveni(volani)
    k.ok(!!soubor && soubor.faze === 'ceka-na-slot' && !('slot' in soubor) && soubor.follow_ups.some(x => /FU-362/.test(x)), `soubor zastavení: ${JSON.stringify(soubor && [soubor.faze, soubor.slot, soubor.follow_ups])}`)
    k.obsahuje(k.jeden('uzavření:řez 05:zastaveno'), `blok se zastavil ve fázi ceka-na-slot (${BEZ_SLOTU})`, 'uzavření zastaveného bloku jmenuje fázi a důvod')
    k.ok(logy.some(l => l.startsWith(`řez 05 zastaven v pokusu 1: čeká na slot (žádný volný) (${BEZ_SLOTU}); pokus se nepočítá, blok čeká na obnovu od fáze deploy`)), `log zastavení: ${JSON.stringify(logy.slice(-2))}`)

    // Obnova od fáze, kterou návrat nese v obnova_od (u řezu bez dokladu je i ceka-na-slot deploy): z cache se vrátí všechno před
    // nasazením, živě běží nasazení se značkou.
    for (const odFaze of ['ceka-na-slot', v ? v.obnova_od : 'deploy']) {
      const obnova = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT, obnova: { od_faze: odFaze, znacka: Z, pokus: 1 } }), odpoved: l => l === 'deploy:řez 05:1' ? deploySeSlotem(l) : prvni(l) }, { cache: volani })
      const o = kontrola(obnova.volani)
      o.navrat(obnova.vysledek, { ok: true, vysledek: 'hotovo', pokusy: 1, slot: SLOT_JMENO })
      o.rovno(obnova.volani.filter(x => x.z_cache).map(x => x.label), ['implement:řez 05:1', 'review:řez 05:1', 'thermo:řez 05', 'verify:řez 05:1'], 'volání z cache')
      o.rovno(obnova.volani.filter(x => !x.z_cache).map(x => x.label), ['obnova-stav:řez 05', 'deploy:řez 05:1', 'e2e:řez 05:1', 'uzavření:řez 05'], 'živá volání obnovy')
      const d = o.jeden('deploy:řez 05:1')
      o.obsahuje(d, Z, 'značka obnovy v nasazení'); o.obsahuje(d, `dalkove.py slot vezmi ${CWD}`, 'slot vezmi i po obnově')
      o.ok(!obnova.logy.some(l => /neznámá fáze/.test(l)), 'fáze ceka-na-slot je pro obnovu známá')
      k.chyby.push(...o.chyby.map(c => `obnova od ${odFaze}: ${c}`))
    }

    // Slot vzatý, nasazení pak padlo mimo kód (infra): zastavení jako dřív, návrat i soubor zastavení nesou slot.
    const infra = await spust({ blok: 'blok-stavby', args: this.args, odpoved: l => l === 'deploy:řez 05:1' ? deploySeSlotem(l, { stav: 'failed', infra: true, infra_trida: 'clovek', duvod: 'CLI není přihlášené', commit: 'a'.repeat(40) }) : prvni(l) })
    k.navrat(infra.vysledek, { ok: true, vysledek: 'zastaveno', faze: 'deploy-infra', infra: true, slot: SLOT_JMENO })
    k.rovno((souborZastaveni(infra.volani) || {}).slot, SLOT_JMENO, 'soubor zastavení nese vzatý slot')

    // Projekt bez slotu a projekt se slotem, který nasazuje uživatel: zadání slot nebere, bez-slotu z agenta je selhání nasazení bez
    // infra. Blok nezastavuje, pokus se počítá, historie ho vede jako failed a slot z návratu agenta se nebere.
    const vsechnaNasazeni = l => /^deploy:řez 05:(p\d:)?1$/.test(l) ? deployBezSlotu(l, { slot: 'zk9', infra: true, infra_trida: 'clovek' }) : null
    for (const [jmeno, args] of [['projekt bez slotu', {}], ['commit-only se slotem', { slot: SLOT, deploy_mode: 'commit-only' }]]) {
      const b = await spust({ blok: 'blok-stavby', args: argsStavby({ ...args, max_pokusu: 1 }), odpoved: vsechnaNasazeni })
      const m = kontrola(b.volani), r = b.vysledek
      m.navrat(r, { ok: true, vysledek: 'selhalo', faze: 'deploy', pokusy: 1, detail: `agent nasazení vrátil stav bez-slotu v projektu bez zkušebního slotu: ${BEZ_SLOTU}`, commit_hlavni: '' })
      m.ok(r && !['infra', 'infra_trida', 'nejdriv', 'slot', 'obnova_od'].some(p => p in r), `selhání bez infra, nejdriv, slotu a obnova_od: ${JSON.stringify(r && Object.keys(r))}`)
      m.rovno(r && r.nasazeni && r.nasazeni.map(x => x.stav), ['failed'], 'historie nasazení vede bez-slotu jako failed')
      m.nic(/^(e2e:|uzavření:řez 05:zastaveno)/, 'bez-slotu mimo projekt se slotem nezastavuje')
      m.ok(b.logy.some(l => l === 'deploy běh 1: agent vrátil stav bez-slotu v projektu bez zkušebního slotu; platí failed bez infra'), `log: ${JSON.stringify(b.logy.filter(l => /bez-slotu/.test(l)))}`)
      k.chyby.push(...m.chyby.map(c => `${jmeno}: ${c}`))
    }
    // Tři pokusy v projektu bez slotu: selhání nasazení spotřebuje pokus a další pokus běží celý, s diagnózou před třetím.
    const tri = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: vsechnaNasazeni })
    const t = kontrola(tri.volani)
    t.navrat(tri.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', pokusy: 3 })
    t.jeden('implement:řez 05:2'); t.jeden('diagnose:řez 05'); t.pocet(/^deploy:/, 3, 'nasazení v každém pokusu')
    k.chyby.push(...t.chyby.map(c => `tři pokusy bez slotu: ${c}`))

    // Projekt se slotem, commit opravy po E2E mimo kód aplikace (zadání slot nebere): bez-slotu je i tady selhání, ne čekání na slot.
    const commit = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT, max_pokusu: 1 }), odpoved: l => {
      if (l === 'deploy:řez 05:1') return deploySeSlotem(l)
      if (l === 'e2e:řez 05:1') return e2ePass(8, { vysledek: 'fail', pass: 7, fail: 1, fail_kriteria: ['AK3: scénář zastaral'] })
      if (l === 'fix-e2e:řez 05:1') return oprava({ zmenena_mista: ['docs/e2e/rez-05.md: AK3'] })
      if (l === 'deploy:řez 05:2') return deployBezSlotu(l)
      return null
    } })
    k.navrat(commit.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', detail: `agent nasazení vrátil stav bez-slotu u commitu bez nasazení: ${BEZ_SLOTU}`, slot: SLOT_JMENO })
    k.ok(commit.vysledek && !('obnova_od' in commit.vysledek) && !commit.volani.some(x => x.label === 'uzavření:řez 05:zastaveno'), 'commit bez nasazení s bez-slotu blok nezastavuje')
    return k.chyby
  },
}
