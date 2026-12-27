// 322 · stavba · 1.13.0 (spec A5): projekt zkoušku kritických cest nemá. Stav projekt-nema nic nemění: řez doběhne a návrat i soubor
// výsledku stav nesou. Bez stálého pole kriticke_cesty_seznam zadání deploye seznam nejmenuje. Když deploy pole nevrátí vůbec, návrat
// ho nenese; commit-only nasazení zkoušku v zadání nemá. Projekt se seznamem, jehož nasazení zkoušku nedoložilo, blok jen zaloguje.
import { argsStavby, kontrola, stub } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const KC = { stav: 'projekt-nema', detail: '' }
const nema = l => l === 'deploy:řez 05:1' ? stub(l, { kriticke_cesty: { stav: 'projekt-nema' } }) : null

export default {
  nazev: 'kritické cesty: projekt zkoušku nemá',
  blok: 'blok-stavby',
  args: argsStavby(),
  odpoved: nema,
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', pokusy: 1, deploy: 'success', kriticke_cesty: KC })
    const d = k.jeden('deploy:řez 05:1')
    k.obsahuje(d, 'Zkoušku kritických cest pouští nasazovací příkaz projektu sám', 'věta o zkoušce bez seznamu'); k.neobsahuje(d, 'seznam projektu:', 'seznam, který projekt nemá')
    k.obsahuje(d, 'Když projekt zkoušku nemá nebo ji nasazovací příkaz nepustil, vrať stav projekt-nema.', 'projekt bez zkoušky')
    k.obsahuje(k.jeden('uzavření:řez 05'), `"kriticke_cesty":${JSON.stringify(KC)}`, 'stav v JSON souboru výsledku')
    k.ok(!logy.some(l => /zkoušku nedoložilo/.test(l)), 'bez seznamu žádný log o nedoložené zkoušce')

    // Deploy pole nevrátil: návrat ho nenese.
    const bez = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: () => null })
    k.ok(bez.vysledek && bez.vysledek.vysledek === 'hotovo' && !('kriticke_cesty' in bez.vysledek), `návrat bez pole: ${JSON.stringify(bez.vysledek && bez.vysledek.kriticke_cesty)}`)
    // Commit-only: blok nenasazuje, zkouška v zadání není.
    const co = await spust({ blok: 'blok-stavby', args: argsStavby({ deploy_mode: 'commit-only', kriticke_cesty_seznam: 'docs/kriticke-cesty.json' }), odpoved: () => null })
    const m = kontrola(co.volani)
    m.neobsahuje(m.jeden('deploy:řez 05:1'), 'kritických cest', 'zkouška u commit-only')
    k.chyby.push(...m.chyby.map(x => `commit-only: ${x}`))
    // Projekt seznam má, nasazení zkoušku nedoložilo: řez doběhne, log to řekne.
    const sSeznamem = await spust({ blok: 'blok-stavby', args: argsStavby({ kriticke_cesty_seznam: 'docs/kriticke-cesty.json' }), odpoved: l => l === 'deploy:řez 05:1' ? stub(l, { kriticke_cesty: { stav: 'projekt-nema', detail: 'výstup nasazení zkoušku nenese' } }) : null })
    k.navrat(sSeznamem.vysledek, { ok: true, vysledek: 'hotovo', kriticke_cesty: { stav: 'projekt-nema', detail: 'výstup nasazení zkoušku nenese' } })
    k.ok(sSeznamem.logy.some(l => /projekt má seznam kritických cest \(docs\/kriticke-cesty\.json\), nasazení jejich zkoušku nedoložilo \(výstup nasazení zkoušku nenese\)/.test(l)), 'log o nedoložené zkoušce')
    // Projekt zkoušku má, u nasazené aplikace se podle runbooku nepouští (1.17.0): návrat to říká a log o nedoložené zkoušce není.
    const nepousti = await spust({ blok: 'blok-stavby', args: argsStavby({ kriticke_cesty_seznam: 'docs/kriticke-cesty.json' }), odpoved: l => l === 'deploy:řez 05:1' ? stub(l, { kriticke_cesty: { stav: 'nepousti-se', detail: 'admin' } }) : null })
    k.navrat(nepousti.vysledek, { ok: true, vysledek: 'hotovo', kriticke_cesty: { stav: 'nepousti-se', detail: 'admin' } })
    k.ok(!nepousti.logy.some(l => /zkoušku nedoložilo/.test(l)), 'nepousti-se: log o nedoložené zkoušce')
    k.obsahuje(nepousti.volani.find(x => x.label === 'deploy:řez 05:1'), 'u kterých ji nasazovací příkaz podle runbooku nepouští, vrať stav nepousti-se a do detail jejich jména', 'zadání nepousti-se')
    return k.chyby
  },
}
