// 320 · stavba · 1.13.0 (spec A5): zkouška kritických cest prošla. Zkoušku pouští nasazovací příkaz projektu, deploy její výsledek opíše
// z výstupu do kriticke_cesty a blok ho nese v návratu, v historii nasazení a v souboru výsledku; zápis nasazení má řádek „Kritické
// cesty“. Výčet stavu má tři výsledky zkoušky (prosly, selhaly, neuplne), nepousti-se a projekt-nema; neuplne zkouší scénář 364. Stálé pole běhu kriticke_cesty_seznam (cesta k seznamu) jde do zadání deploye, i když ho blok načítá ze souboru args (schéma
// ARGS ho zná a mezi stálými poli není „navíc“).
import { argsStavby, kontrola, stub, CWD, PLUGIN } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const SEZNAM = 'docs/kriticke-cesty.json'
const KC = { stav: 'prosly', detail: '12 cest z 12' }
const deploySKC = l => l === 'deploy:řez 05:1' ? stub(l, { kriticke_cesty: KC }) : null

export default {
  nazev: 'kritické cesty prošly: návrat, soubor výsledku, zadání deploye',
  blok: 'blok-stavby',
  args: argsStavby({ kriticke_cesty_seznam: SEZNAM }),
  odpoved: deploySKC,
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', pokusy: 1, deploy: 'success', kriticke_cesty: KC })
    k.rovno(v && v.nasazeni && v.nasazeni[0] && v.nasazeni[0].kriticke_cesty, KC, 'historie nasazení nese zkoušku')
    const d = k.jeden('deploy:řez 05:1')
    k.obsahuje(d, `Zkoušku kritických cest (seznam projektu: ${SEZNAM}) pouští nasazovací příkaz projektu sám před přepnutím provozu; ty ji nespouštíš, jen dokládáš`, 'zkoušku pouští nasazovací příkaz, deploy dokládá')
    k.obsahuje(d, 'vrať v kriticke_cesty (stav prosly, selhaly nebo neuplne', 'návrat zkoušky'); k.obsahuje(d, 'Selhaná i neúplná zkouška je failed bez infra s důvodem', 'selhaná zkouška')
    k.obsahuje(d, 'Stav prosly piš jen tehdy, když to řádek zkoušky ve výstupu říká', 'prosly jen podle řádku nástroje')
    k.obsahuje(d, 'vrať stav projekt-nema a do detail napiš, co ve výstupu chybí', 'projekt bez zkoušky')
    k.obsahuje(d, 'řádek „Kritické cesty: prošly | selhaly | neúplné | nepouští se (<aplikace>) | projekt nemá“ s detailem', 'řádek v zápisu nasazení')
    const kc = d && d.schema.properties.kriticke_cesty
    k.rovno(kc && kc.properties.stav.enum, ['prosly', 'selhaly', 'neuplne', 'nepousti-se', 'projekt-nema'], 'DEPLOY.kriticke_cesty.stav')
    k.obsahuje(k.jeden('uzavření:řez 05'), `"kriticke_cesty":${JSON.stringify(KC)}`, 'zkouška v JSON souboru výsledku')
    k.ok(logy.some(l => /^deploy: success, commit \w+, kritické cesty prosly/.test(l)), 'log nasazení se zkouškou')

    // Ze souboru args: pole je v _pole a schéma ARGS ho zná; dojde do zadání deploye.
    const soubor = { ...argsStavby({ kriticke_cesty_seznam: SEZNAM }), rez: '05' }
    const zf = await spust({ blok: 'blok-stavby', args: { cwd: CWD, plugin_root: PLUGIN, rez: 5, args_file: 'docs/.stavba-05.json' },
      odpoved: l => l === 'args:řez 05' ? { ...soubor, _pole: Object.keys(soubor) } : deploySKC(l) })
    const m = kontrola(zf.volani)
    m.navrat(zf.vysledek, { ok: true, vysledek: 'hotovo', kriticke_cesty: KC })
    m.pocet(/^args:/, 1, 'opis args napoprvé sedí')
    m.pole(m.jeden('args:řez 05'), ['kriticke_cesty_seznam'], 'ARGS')
    m.obsahuje(m.jeden('deploy:řez 05:1'), `(seznam projektu: ${SEZNAM})`, 'seznam ze souboru args v zadání deploye')
    k.chyby.push(...m.chyby.map(x => `args_file: ${x}`))
    // Stálé pole doplněné do souboru po složení (není v _pole) není „navíc“.
    const { kriticke_cesty_seznam: _, ...bezPole } = soubor
    const mimo = await spust({ blok: 'blok-stavby', args: { cwd: CWD, plugin_root: PLUGIN, rez: 5, args_file: 'docs/.stavba-05.json' },
      odpoved: l => l === 'args:řez 05' ? { ...soubor, _pole: Object.keys(bezPole) } : deploySKC(l) })
    k.ok(mimo.vysledek && mimo.vysledek.vysledek === 'hotovo' && mimo.volani.filter(x => /^args:/.test(x.label)).length === 1, `stálé pole mimo _pole: ${JSON.stringify(mimo.vysledek && (mimo.vysledek.vysledek || mimo.vysledek.duvod))}`)
    return k.chyby
  },
}
