// 301 · stavba · 1.13.0 (spec E14): totéž po deploy-infra u řezu s částmi a třemi skupinami sekcí E2E. FAIL jen ve skupině Admin, oprava
// sáhla do apps/web, nasazení opravy padlo na přihlášení CLI (infra): soubor zastavení nese e2e_kolo1 i se zelenými sekcemi (Web, Účet).
// Obnova podle stavu nad zelenou bránou jde rovnou na druhé nasazení a kolo 2: jeden verifikátor dostane kritérium FAIL a celou sekci
// dotčenou opravou (Web: její oblast je adresář změněného souboru), sekce Účet se přenese (prenesene_sekce) a počty jsou z obou kol.
// Bez doloženého stavu běží přerušený pokus celý a E2E měří všechno.
import { argsStavby, casti, kontrola, stub, e2ePass, oprava, souborZastaveni, obnovaStavZeSouboru, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const Z = 'ZNACKA-301'
const SEKCE = [{ nazev: 'Admin', kriterii: 4, doba_min: 15, oblasti: ['admin'] }, { nazev: 'Web', kriterii: 4, doba_min: 15, oblasti: ['web'] }, { nazev: 'Účet', kriterii: 4, doba_min: 15, oblasti: ['ucet'] }]
const ARGS = { casti: casti([['K1'], ['K2']]), kontrakt_potreba: true, e2e_sekce: SEKCE, kriteria: 12 }
const RA = `${CWD}/docs/reviews/rez-05-p1-e2e-a-kolo-1.md`
const FAIL_A = e2ePass(4, { vysledek: 'fail', pass: 3, fail: 1, fail_kriteria: [{ kriterium: 'AK1 Seznam v adminu', selhani: 'prázdný' }], report_path: RA })
const KOLO2 = e2ePass(5, { pass_kriteria: ['AK1', 'AK21', 'AK22', 'AK23', 'AK24'] })

export default {
  nazev: 'infra při nasazení opravy po E2E: obnova podle stavu měří kolo 2 a dotčenou sekci',
  blok: 'blok-stavby',
  args: argsStavby(ARGS),
  odpoved(label) {
    if (label === 'e2e:řez 05:1:a') return FAIL_A
    if (label === 'fix-e2e:řez 05:1') return oprava({ zmenena_mista: ['apps/web/kosik.ts: secti'] })
    if (label === 'deploy:řez 05:2') return stub(label, { stav: 'failed', infra: true, infra_trida: 'clovek', duvod: 'wrangler: přihlášení vypršelo', commit: '' })
    return null
  },
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'zastaveno', faze: 'deploy-infra', infra: true, pokusy: 1 })
    const soubor = souborZastaveni(volani)
    k.ok(!!soubor, 'zadání uzavření zastaveno nenese JSON souboru zastavení')
    if (!soubor) return k.chyby
    const k1 = soubor.e2e_kolo1 || {}
    k.rovno([k1.pokus, k1.celkem, k1.fail_kriteria, k1.zelene_sekce], [1, 12, ['AK1 Seznam v adminu: prázdný'], ['Web', 'Účet']], 'soubor zastavení: e2e_kolo1')
    k.rovno((k1.pass_kriteria || []).length, 11, 'soubor zastavení: PASS kritéria všech skupin')
    k.rovno(soubor.oprava_po_e2e, { zmenena_mista: ['apps/web/kosik.ts: secti'] }, 'soubor zastavení: oprava_po_e2e')

    const args = argsStavby({ ...ARGS, obnova: { od_faze: 'deploy-infra', znacka: Z, pokus: 1 } })
    const beh = await spust({ blok: 'blok-stavby', args, odpoved: l => l === 'obnova-stav:řez 05' ? obnovaStavZeSouboru(soubor, { brana_nad_head: true, strom_cisty: false }) : l === 'e2e:řez 05:2' ? KOLO2 : null })
    const o = kontrola(beh.volani), ov = beh.vysledek
    o.navrat(ov, { ok: true, vysledek: 'hotovo', pokusy: 1, prenesene_sekce: ['Účet'] })
    o.rovno(beh.volani.map(x => x.label), ['obnova-stav:řez 05', 'deploy:řez 05:2', 'e2e:řez 05:2', 'uzavření:řez 05'], 'volání obnovy podle stavu')
    const e2 = o.jeden('e2e:řez 05:2')
    o.obsahuje(e2, 'která v kole 1 selhala: AK1 Seznam v adminu: prázdný, a celé sekce scénářů, kterých se oprava dotkla: Web; u ostatních kritérií jen ověř', 'kolo 2: FAIL a dotčená sekce')
    o.neobsahuje(e2, 'VÝHRADNĚ sekce:', 'kolo 2 jde jedním verifikátorem, ne skupinami')
    o.obsahuje(e2, `report ${RA} + `, 'reporty kola 1 ve větě obnovy')
    o.rovno(ov && ov.e2e && [ov.e2e.vysledek, ov.e2e.celkem, ov.e2e.pass, ov.e2e.fail, ov.e2e.kolo1_prevzato], ['pass', 12, 12, 0, true], 'návrat.e2e složený z obou kol')
    const c = o.jeden('uzavření:řez 05')
    o.obsahuje(c, 'přenesené z dřívějšího kola bez přeměření (oprava se jich netýkala): ["Účet"]', 'přenesená sekce v uzavření')
    o.ok(beh.logy.some(l => /včetně sekcí dotčených opravou \(Web\)/.test(l)), 'log dotčených sekcí')
    k.chyby.push(...o.chyby.map(x => `obnova podle stavu: ${x}`))

    // Bez doloženého stavu (brána nad dnešním stromem nedoložená) běží přerušený pokus celý a živě: verdikty kola 1 se nepoužijí.
    const cely = await spust({ blok: 'blok-stavby', args, odpoved: l => l === 'obnova-stav:řez 05' ? obnovaStavZeSouboru(soubor) : null })
    const m = kontrola(cely.volani)
    m.navrat(cely.vysledek, { ok: true, vysledek: 'hotovo' })
    m.pocet(/^e2e:řez 05:1:[abc]$/, 3, 'celé kolo 1 třemi verifikátory'); m.nic(/^e2e:řez 05:2/, 'kolo 2 bez FAIL')
    m.ok(cely.vysledek && cely.vysledek.e2e && !cely.vysledek.e2e.kolo1_prevzato, 'návrat bez kolo1_prevzato')
    m.ok(cely.logy.some(l => /verdikty kola 1 E2E ze souboru zastavení se nepoužijí \(pokus běží celý/.test(l)), 'log nepoužitých verdiktů')
    k.chyby.push(...m.chyby.map(x => `bez doloženého stavu: ${x}`))
    return k.chyby
  },
}
