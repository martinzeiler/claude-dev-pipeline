// 312 · stavba · 1.13.0 (spec E6): mini-řez (max_pokusu 1) selže krokem po nasazení. Commit i nasazení proběhly, takže návrat selhalo ve fázi
// deploy nese krok_selhal: true. Orchestrátor pak pustí agenta fix bez commitu a blok obnoví s od_faze „review“ a pokus 1: implementace se
// vrátí z cache, review, thermo a brána změří strom s necommitnutou opravou, deploy commitne, co v commitu řezu není, nasadí a provede
// krok znovu, E2E a uzavření doběhnou. Selhání jinde než na kroku (implementace, selhaný deploy bez commitu) pole nenese.
// Nález review A5: pole nese každé selhání ve fázi deploy, které způsobil selhaný krok po nasazení, tedy i krok při nasazení opravy
// po E2E a při dorovnání prostředí po E2E; postup orchestrátora je stejný a obnova od review verdikty kola 1 ze staršího souboru
// zastavení nepřevezme (ty platí jen pro obnovu od deploye). U řezu s více pokusy další pokus jen dorovná deploy.
import { argsStavby, kontrola, stub, hash, e2ePass, oprava } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const Z = 'ZNACKA-312', COMMIT = hash('rez 312')
const KROK = { id: 2, krok: 'KROK-312 úklid starých záznamů', stav: 'selhalo', duvod: 'ověření po úklidu vrátilo 14 zbylých řádků' }
const HOTOVY = { id: 1, krok: 'migrace evidence', stav: 'provedeno' }

export default {
  nazev: 'mini-řez: selhaný krok po nasazení v návratu, obnova od review doběhne nasazením',
  blok: 'blok-stavby',
  args: argsStavby({ max_pokusu: 1, prd_lehke: true }),
  odpoved(label) {
    if (label === 'implement:řez 05:1') return stub(label, { follow_ups: ['FU-312'] })
    if (label === 'deploy:řez 05:1') return stub(label, { commit: COMMIT, kroky_po_nasazeni: [HOTOVY, KROK] })
    return null
  },
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'selhalo', faze: 'deploy', pokusy: 1, krok_selhal: true, commit_hlavni: COMMIT })
    k.ok(v && /^krok po nasazení: selhal 2\. KROK-312/.test(v.detail || ''), `návrat.detail: ${v && v.detail}`)
    k.nic(/^(e2e|diagnose|implement:řez 05:2)/, 'jediný pokus končí na kroku')

    // Obnova od review po opravě bez commitu: cache vrátí jen implementaci, zbytek běží živě se značkou.
    const beh = await spust({ blok: 'blok-stavby', args: argsStavby({ max_pokusu: 1, prd_lehke: true, obnova: { od_faze: 'review', znacka: Z, pokus: 1 } }),
      odpoved: l => l === 'obnova-stav:řez 05' ? { commit_rezu: COMMIT, head_shodny: true, nasazeni_dolozeno: true, provedene_kroky: [HOTOVY] } : null }, { cache: volani })
    const o = kontrola(beh.volani), ov = beh.vysledek
    o.navrat(ov, { ok: true, vysledek: 'hotovo', pokusy: 1, deploy: 'success' })
    o.rovno(beh.volani.filter(x => x.z_cache).map(x => x.label), ['implement:řez 05:1'], 'z cache jen implementace')
    o.rovno(beh.volani.filter(x => !x.z_cache).map(x => x.label), ['obnova-stav:řez 05', 'review:řez 05:1', 'thermo:řez 05', 'verify:řez 05:1', 'deploy:řez 05:1', 'e2e:řez 05:1', 'uzavření:řez 05'], 'živá volání obnovy od review')
    for (const l of ['review:řez 05:1', 'thermo:řez 05', 'verify:řez 05:1', 'deploy:řez 05:1', 'e2e:řez 05:1']) o.obsahuje(o.jeden(l), Z, `značku obnovy ${Z}`)
    const d = o.jeden('deploy:řez 05:1')
    o.obsahuje(d, 'změny pracovního stromu, které v nich nejsou, commitni dalším commitem', 'necommitnutá oprava jde do dalšího commitu')
    o.obsahuje(d, 'Předchozí nasazení tohoto řezu už provedlo: 1. migrace evidence', 'krok provedený před selháním se neopakuje')
    o.neobsahuje(d, 'KROK-312', 'selhaný krok mezi provedenými')
    o.ok(ov && !('krok_selhal' in ov), 'hotový řez krok_selhal nenese')
    k.chyby.push(...o.chyby.map(x => `obnova od review: ${x}`))

    // Krok selže i po obnově: jediný pokus končí znovu s polem (druhé selhání řeší orchestrátor follow-upem).
    const znovu = await spust({ blok: 'blok-stavby', args: argsStavby({ max_pokusu: 1, prd_lehke: true, obnova: { od_faze: 'review', znacka: Z, pokus: 1 } }),
      odpoved: l => l === 'obnova-stav:řez 05' ? { commit_rezu: COMMIT, head_shodny: true, nasazeni_dolozeno: true, provedene_kroky: [HOTOVY] } : this.odpoved(l) }, { cache: volani })
    k.navrat(znovu.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', krok_selhal: true })

    // Selhání mimo krok po nasazení pole nenese.
    const impl = await spust({ blok: 'blok-stavby', args: argsStavby({ max_pokusu: 1 }), odpoved: l => l === 'implement:řez 05:1' ? stub(l, { stav: 'selhalo', souhrn: 'testy červené' }) : null })
    k.ok(impl.vysledek && impl.vysledek.vysledek === 'selhalo' && !('krok_selhal' in impl.vysledek), 'selhání implementace: bez krok_selhal')
    const deploy = await spust({ blok: 'blok-stavby', args: argsStavby({ max_pokusu: 1 }), odpoved: l => l === 'deploy:řez 05:1' ? stub(l, { stav: 'failed', duvod: 'build aplikace spadl', commit: '' }) : null })
    k.ok(deploy.vysledek && deploy.vysledek.faze === 'deploy' && !('krok_selhal' in deploy.vysledek), 'selhaný deploy bez commitu: bez krok_selhal')

    // Krok selže až při nasazení opravy po E2E (druhé nasazení pokusu): návrat nese pole stejně.
    const FAIL = e2ePass(8, { vysledek: 'fail', pass: 7, fail: 1, fail_kriteria: [{ kriterium: 'AK3 Automat výmazu', selhani: '500 na /zbytky' }] })
    const OPRAVA = hash('oprava 312')
    const poE2E = d2 => l => l === 'implement:řez 05:1' ? stub(l, { follow_ups: ['FU-312'] }) : l === 'deploy:řez 05:1' ? stub(l, { commit: COMMIT, kroky_po_nasazeni: [HOTOVY] })
      : l === 'e2e:řez 05:1' ? FAIL : l === 'fix-e2e:řez 05:1' ? oprava({ zmenena_mista: ['apps/sucho/automat.ts: spust'] }) : l === 'deploy:řez 05:2' ? d2(l) : null
    const krokD2 = l => stub(l, { commit: OPRAVA, kroky_po_nasazeni: [KROK] })
    const druhe = await spust({ blok: 'blok-stavby', args: argsStavby({ max_pokusu: 1, prd_lehke: true }), odpoved: poE2E(krokD2) })
    const m = kontrola(druhe.volani)
    m.navrat(druhe.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', pokusy: 1, krok_selhal: true })
    m.ok(druhe.vysledek && /^krok po nasazení: selhal 2\. KROK-312/.test(druhe.vysledek.detail || ''), `detail: ${druhe.vysledek && druhe.vysledek.detail}`)
    m.nic(/^e2e:řez 05:2/, 'kolo 2 po selhaném kroku neběží')
    k.chyby.push(...m.chyby.map(x => `krok při nasazení opravy po E2E: ${x}`))
    // Obnova od review po tomto selhání doběhne celým E2E. Starší soubor zastavení téhož řezu s e2e_kolo1 (dřívější odklad nasazení
    // opravy) obnova od review nepřevezme: verdikty kola 1 platí jen pro obnovu od deploye.
    const STARY = { e2e_kolo1: { pokus: 1, celkem: 8, report_path: '/r/kolo-1.md', pass_kriteria: ['AK1', 'AK2', 'AK4', 'AK5', 'AK6', 'AK7', 'AK8'], fail_kriteria: ['AK3 Automat výmazu: 500 na /zbytky'] }, oprava_po_e2e: { zmenena_mista: ['apps/sucho/automat.ts: spust'] } }
    const odReview = await spust({ blok: 'blok-stavby', args: argsStavby({ max_pokusu: 1, prd_lehke: true, obnova: { od_faze: 'review', znacka: Z, pokus: 1 } }),
      odpoved: l => l === 'obnova-stav:řez 05' ? { commit_rezu: OPRAVA, head_shodny: true, nasazeni_dolozeno: true, provedene_kroky: [HOTOVY], ...STARY } : null }, { cache: druhe.volani })
    const r = kontrola(odReview.volani)
    r.navrat(odReview.vysledek, { ok: true, vysledek: 'hotovo', pokusy: 1 })
    r.rovno(odReview.volani.filter(x => !x.z_cache).map(x => x.label), ['obnova-stav:řez 05', 'review:řez 05:1', 'thermo:řez 05', 'verify:řez 05:1', 'deploy:řez 05:1', 'e2e:řez 05:1', 'uzavření:řez 05'], 'živá volání obnovy od review')
    r.neobsahuje(r.jeden('e2e:řez 05:1'), 'Kolo 2 po opravě', 'zúžení na FAIL ze staršího souboru zastavení')
    r.ok(odReview.vysledek && odReview.vysledek.e2e && odReview.vysledek.e2e.celkem === 8 && !odReview.vysledek.e2e.kolo1_prevzato, `celé E2E po obnově od review: ${JSON.stringify(odReview.vysledek && odReview.vysledek.e2e)}`)
    r.ok(odReview.logy.some(l => /verdikty kola 1 E2E ze souboru zastavení se nepřevezmou \(obnova od fáze review, ne od deploye\)/.test(l)), 'log nepřevzatých verdiktů')
    k.chyby.push(...r.chyby.map(x => `obnova od review po kroku při opravě: ${x}`))
    // Selhané nasazení opravy bez selhaného kroku pole nenese.
    const failD2 = await spust({ blok: 'blok-stavby', args: argsStavby({ max_pokusu: 1 }), odpoved: poE2E(l => stub(l, { stav: 'failed', duvod: 'build aplikace spadl', commit: '' })) })
    k.ok(failD2.vysledek && failD2.vysledek.vysledek === 'selhalo' && failD2.vysledek.faze === 'deploy' && !('krok_selhal' in failD2.vysledek), 'selhané nasazení opravy bez kroku: bez krok_selhal')
    // Krok selže při dorovnání prostředí po E2E (verifikátor hlásí vadu nasazení): pole taky.
    const prostredi = await spust({ blok: 'blok-stavby', args: argsStavby({ max_pokusu: 1 }), odpoved: l => l === 'e2e:řez 05:1' ? e2ePass(0, { prostredi_nasazeni: 'nasazená revize není commit řezu' }) : l === 'deploy:řez 05:2' ? krokD2(l) : null })
    k.navrat(prostredi.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', krok_selhal: true })
    // Řez s více pokusy: po selhaném kroku při nasazení opravy další pokus jen dorovná deploy (strom se nezměnil) a změří celé E2E.
    const vice = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: (l, p, o, st) => l === 'e2e:řez 05:p2:1' ? null : poE2E(krokD2)(l) })
    const v2 = kontrola(vice.volani)
    v2.navrat(vice.vysledek, { ok: true, vysledek: 'hotovo', pokusy: 2 })
    v2.nic(/^(implement:řez 05:2|review:řez 05:p2|verify:řez 05:p2)/, 'dorovnání deploye nepouští implementaci, review ani bránu')
    v2.obsahuje(v2.jeden('deploy:řez 05:p2:1'), 'Dorovnání: minulý pokus selhal jen na krocích po nasazení', 'dorovnání deploye v dalším pokusu')
    v2.obsahuje(v2.jeden('deploy:řez 05:p2:1'), 'KROK-312', 'selhaný krok v zadání dorovnání')
    v2.jeden('e2e:řez 05:p2:1')
    k.chyby.push(...v2.chyby.map(x => `více pokusů: ${x}`))
    return k.chyby
  },
}
