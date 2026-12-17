// 326 · stavba · 1.13.0 (spec A6): bezpečnostní dosah určil architekt PRD a review stavby ne. Stavba ho dostává v args jako objekt
// bezpecnostni_dosah {ano, duvod} (ze stavba bloku PRD, přenáší ho args-bloku.py) a její návrat ho nese, i když všechna review
// vrátila „ne“ nebo review nevrátilo výsledek. Platí i pro args načtené ze souboru (schéma ARGS pole zná).
import { argsStavby, kontrola, stub, CWD, PLUGIN, NIC } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const PRD_ANO = { ano: true, duvod: 'DOSAH-326 řez mění přihlášení přes odkaz v e-mailu' }
const bezDosahu = l => /^review:/.test(l) ? stub(l, { bezpecnostni_dosah: false, bezpecnostni_dosah_duvod: '' }) : null

export default {
  nazev: 'bezpečnostní dosah z PRD: návrat stavby ho nese, i když review řeklo ne',
  blok: 'blok-stavby',
  args: argsStavby({ bezpecnostni_dosah: PRD_ANO }),
  odpoved: bezDosahu,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', bezpecnostni_dosah: { ano: true, duvod: 'PRD: DOSAH-326 řez mění přihlášení přes odkaz v e-mailu' } })
    k.jeden('review:řez 05:1')
    // Soubor výsledku (JSON v zadání uzavření) nese totéž pole ve tvaru návratu: orchestrátor ho z něj čte ve finální fázi.
    k.obsahuje(k.jeden('uzavření:řez 05'), '"bezpecnostni_dosah":{"ano":true,"duvod":"PRD: DOSAH-326 řez mění přihlášení přes odkaz v e-mailu"}', 'bezpecnostni_dosah v JSON souboru výsledku')

    // Review nevrátilo výsledek: platí dosah z PRD.
    const bezReview = await spust({ blok: 'blok-stavby', args: argsStavby({ bezpecnostni_dosah: PRD_ANO }), odpoved: l => /^review:/.test(l) ? NIC : null })
    k.navrat(bezReview.vysledek, { ok: true, vysledek: 'hotovo', bezpecnostni_dosah: { ano: true, duvod: 'PRD: DOSAH-326 řez mění přihlášení přes odkaz v e-mailu' } })
    // PRD i review řekly ano: důvody obou zdrojů.
    const oba = await spust({ blok: 'blok-stavby', args: argsStavby({ bezpecnostni_dosah: PRD_ANO }), odpoved: l => l === 'review:řez 05:1' ? stub(l, { bezpecnostni_dosah: true, bezpecnostni_dosah_duvod: 'token v URL' }) : null })
    k.navrat(oba.vysledek, { ok: true, bezpecnostni_dosah: { ano: true, duvod: 'PRD: DOSAH-326 řez mění přihlášení přes odkaz v e-mailu · review: token v URL' } })
    // PRD řeklo ne a review neodpovědělo: návrat nese ne (odpověděl jeden zdroj).
    const jenPrd = await spust({ blok: 'blok-stavby', args: argsStavby({ bezpecnostni_dosah: { ano: false, duvod: 'jen texty' } }), odpoved: () => null })
    k.navrat(jenPrd.vysledek, { ok: true, bezpecnostni_dosah: { ano: false, duvod: 'PRD: jen texty' } })

    // Args ze souboru: pole je v _pole, schéma ARGS ho zná jako objekt a dojde do návratu.
    const soubor = { ...argsStavby({ bezpecnostni_dosah: PRD_ANO }), rez: '05' }
    const zf = await spust({ blok: 'blok-stavby', args: { cwd: CWD, plugin_root: PLUGIN, rez: 5, args_file: 'docs/.stavba-05.json' },
      odpoved: l => l === 'args:řez 05' ? { ...soubor, _pole: Object.keys(soubor), _delky: Object.fromEntries(Object.keys(soubor).map(x => [x, JSON.stringify(soubor[x]).length])) } : bezDosahu(l) })
    const m = kontrola(zf.volani)
    m.navrat(zf.vysledek, { ok: true, vysledek: 'hotovo', bezpecnostni_dosah: { ano: true, duvod: 'PRD: DOSAH-326 řez mění přihlášení přes odkaz v e-mailu' } })
    m.pocet(/^args:/, 1, 'opis args napoprvé sedí'); m.pole(m.jeden('args:řez 05'), ['bezpecnostni_dosah'], 'ARGS')
    k.chyby.push(...m.chyby.map(x => `args_file: ${x}`))
    return k.chyby
  },
}
