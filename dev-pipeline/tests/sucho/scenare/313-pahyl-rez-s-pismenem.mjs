// 313 · stavba · 1.13.0 (spec E2): číslo řezu smí nést písmeno („21a“). Značka pahýlu Kontraktu „neimplementováno: řez 21a část Kx“ se dřív
// nepřiznala nikdy (regex bral jen číslice a porovnání přes Number dávalo NaN) a brána nad pahýlem zůstala zelená. Teď drží bránu
// červenou: jedna oprava, pak selhání pokusu. Pahýl řezu 21 (bez písmene) nebo 21b řez 21a neshodí; velikost písmene nerozhoduje.
// Nález review A2: totéž platí pro řez s úvodní nulou a písmenem („05a“); značka „řez 05a“ i „řez 5a“ je týž řez.
import { argsStavby, casti, kontrola, zelenaBrana, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const ARGS = { rez: '21a', prd_path: `${CWD}/docs/prd/rez-21a-sucho.md`, e2e_path: `${CWD}/docs/e2e/rez-21a.md`, casti: casti([['K1'], ['K2']]), kontrakt_potreba: true }
const PAHYL = 'apps/sucho/k2/modul.ts:12 throw new Error("neimplementováno: řez 21a část K2")'
const brana = pahyly => l => /^verify:/.test(l) ? zelenaBrana({ pahyly }) : null

export default {
  nazev: 'pahýl Kontraktu u řezu s písmenem drží bránu červenou',
  blok: 'blok-stavby',
  args: argsStavby({ ...ARGS, max_pokusu: 1 }),
  odpoved: brana([PAHYL]),
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, rez: '21a', vysledek: 'selhalo', faze: 'brána', pokusy: 1 })
    k.ok(v && /pahýly Kontraktu: apps\/sucho\/k2\/modul\.ts:12/.test(v.detail || ''), `návrat.detail: ${v && v.detail}`)
    const b1 = k.jeden('verify:řez 21a:1')
    k.obsahuje(b1, "rg -n 'neimplementováno: řez 21a část K'", 'hledání značky řezu s písmenem v zadání brány')
    k.obsahuje(k.jeden('implement:řez 21a:kontrakt:1'), 'značkou „neimplementováno: řez 21a část K<číslo>“ doslova', 'značka v zadání Kontraktu')
    k.obsahuje(k.jeden('fix-brana:řez 21a'), 'pahýly Kontraktu: apps/sucho/k2/modul.ts:12', 'pahýl v zadání opravy brány')
    k.jeden('verify:řez 21a:2'); k.nic(/^(deploy|e2e):/, 'nad pahýlem se nenasazuje')

    // Oprava brány pahýl odstraní: řez doběhne.
    const opraveno = await spust({ blok: 'blok-stavby', args: argsStavby(ARGS), odpoved: l => l === 'verify:řez 21a:1' ? zelenaBrana({ pahyly: [PAHYL] }) : null })
    k.navrat(opraveno.vysledek, { ok: true, rez: '21a', vysledek: 'hotovo', pokusy: 1 })
    // Velká písmena a nuly ve značce jsou týž řez.
    const velke = await spust({ blok: 'blok-stavby', args: argsStavby({ ...ARGS, max_pokusu: 1 }), odpoved: brana(['apps/sucho/k1/modul.ts:3 NEIMPLEMENTOVÁNO: řez 021A část k1']) })
    k.navrat(velke.vysledek, { ok: true, vysledek: 'selhalo', faze: 'brána' })
    // Pahýl jiného řezu (21, 21b, 2) řez 21a neshodí.
    const cizi = await spust({ blok: 'blok-stavby', args: argsStavby(ARGS), odpoved: brana(['a.ts:1 neimplementováno: řez 21 část K1', 'b.ts:2 neimplementováno: řez 21b část K2', 'c.ts:3 neimplementováno: řez 2 část K1']) })
    k.ok(cizi.vysledek && cizi.vysledek.vysledek === 'hotovo' && !cizi.volani.some(x => /^fix-brana:/.test(x.label)), `pahýly jiných řezů: ${JSON.stringify(cizi.vysledek && [cizi.vysledek.vysledek, cizi.vysledek.detail])}`)
    // Řez bez písmene: značka s nulou i bez ní platí dál, řez 5a ho neshodí.
    const C5 = { casti: casti([['K1'], ['K2']]), kontrakt_potreba: true, max_pokusu: 1 }
    const pet = await spust({ blok: 'blok-stavby', args: argsStavby(C5), odpoved: brana(['a.ts:1 neimplementováno: řez 5 část K1']) })
    k.navrat(pet.vysledek, { ok: true, vysledek: 'selhalo', faze: 'brána' })
    const petA = await spust({ blok: 'blok-stavby', args: argsStavby(C5), odpoved: brana(['a.ts:1 neimplementováno: řez 5a část K1']) })
    k.navrat(petA.vysledek, { ok: true, vysledek: 'hotovo' })

    // Řez „05a“ (úvodní nula a písmeno): značka, jak ji předepisuje zadání Kontraktu i brány, drží bránu červenou; stejně značka bez nuly.
    const A05 = { ...C5, rez: '05a', prd_path: `${CWD}/docs/prd/rez-05a-sucho.md`, e2e_path: `${CWD}/docs/e2e/rez-05a.md` }
    const nula = await spust({ blok: 'blok-stavby', args: argsStavby(A05), odpoved: brana(['apps/sucho/k2/modul.ts:12 throw new Error("neimplementováno: řez 05a část K2")']) })
    const n = kontrola(nula.volani)
    n.navrat(nula.vysledek, { ok: true, rez: '05a', vysledek: 'selhalo', faze: 'brána', pokusy: 1 })
    n.obsahuje(n.jeden('verify:řez 05a:1'), "rg -n 'neimplementováno: řez 05a část K'", 'značka řezu 05a v zadání brány')
    n.jeden('fix-brana:řez 05a'); n.nic(/^(deploy|e2e):/, 'nad pahýlem řezu 05a se nenasazuje')
    k.chyby.push(...n.chyby.map(x => `řez 05a: ${x}`))
    const bezNuly = await spust({ blok: 'blok-stavby', args: argsStavby(A05), odpoved: brana(['a.ts:1 neimplementováno: řez 5a část K1']) })
    k.navrat(bezNuly.vysledek, { ok: true, vysledek: 'selhalo', faze: 'brána' })
    // Pahýl řezu 05 (bez písmene) ani 05b řez 05a neshodí.
    const jine = await spust({ blok: 'blok-stavby', args: argsStavby(A05), odpoved: brana(['a.ts:1 neimplementováno: řez 05 část K1', 'b.ts:2 neimplementováno: řez 05b část K2']) })
    k.navrat(jine.vysledek, { ok: true, vysledek: 'hotovo' })
    // Soubor args řezu „05a“ proti volání „5a“ je týž řez (stejná normalizace jako u značky).
    const soubor = { ...argsStavby({ rez: '05a', prd_path: A05.prd_path }) }
    const zf = await spust({ blok: 'blok-stavby', args: { cwd: CWD, plugin_root: '/sucho/plugin', rez: '5a', args_file: 'docs/.stavba-05a.json' }, odpoved: l => l === 'args:řez 5a' ? { ...soubor, _pole: Object.keys(soubor) } : null })
    k.navrat(zf.vysledek, { ok: true, vysledek: 'hotovo' })
    return k.chyby
  },
}
