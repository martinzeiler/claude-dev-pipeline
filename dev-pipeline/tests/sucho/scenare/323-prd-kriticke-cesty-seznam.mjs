// 323 · PRD · 1.13.0 (spec A5): stálé pole běhu kriticke_cesty_seznam (cesta k seznamu kritických cest) vkládá args-bloku.py do souboru
// každého bloku. Blok PRD ho při načtení args zná: pole ze _pole agent opíše (vynechané si blok vyžádá druhým načtením) a pole doplněné
// po složení souboru (mimo _pole) není „navíc“.
import { argsPrd, kontrola, CWD, PLUGIN } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const SOUBOR = { ...argsPrd({ rez: '05', kriticke_cesty_seznam: 'docs/kriticke-cesty.json' }) }
const POLE = Object.keys(SOUBOR).sort()
const VOLANI = { cwd: CWD, plugin_root: PLUGIN, rez: 5, args_file: 'docs/.prd-05.json' }

export default {
  nazev: 'PRD: stálé pole kriticke_cesty_seznam v souboru args',
  blok: 'blok-prd',
  args: VOLANI,
  odpoved(label, prompt, opts, stav) {
    if (label === 'args:řez 05') { if (stav.pocty[label] === 1) { const { kriticke_cesty_seznam, ...bez } = SOUBOR; return { ...bez, _pole: POLE } } return { ...SOUBOR, _pole: POLE } }
    return null
  },
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, rez: '05' })
    const a = k.pocet(/^args:/, 2, 'vynechané stálé pole si blok vyžádá znovu')
    k.pole(a[0], ['kriticke_cesty_seznam'], 'schéma načtení args')
    k.obsahuje(a[1], 'Minule chybělo: kriticke_cesty_seznam', 'druhé načtení jmenuje chybějící pole')

    // Pole doplněné po složení souboru: v _pole není, „navíc“ taky ne.
    const { kriticke_cesty_seznam: _, ...bezPole } = SOUBOR
    const mimo = await spust({ blok: 'blok-prd', args: VOLANI, odpoved: l => l === 'args:řez 05' ? { ...SOUBOR, _pole: Object.keys(bezPole).sort() } : null })
    k.ok(mimo.vysledek && mimo.vysledek.ok === true && mimo.volani.filter(x => /^args:/.test(x.label)).length === 1, `stálé pole mimo _pole: ${JSON.stringify(mimo.vysledek && (mimo.vysledek.ok || mimo.vysledek.duvod))}`)
    return k.chyby
  },
}
