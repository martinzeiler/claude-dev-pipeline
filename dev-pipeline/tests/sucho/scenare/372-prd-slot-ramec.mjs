// 372 · PRD · projekt se zkušebním slotem (args nesou stálé pole slot): rámec bloku PRD říká architektovi i autorům částí, že běh
// nasazuje na zkušební slot, ne na produkci, že sekce „Nasazení a kroky po něm“ a scénáře E2E míří na slot a že krok, který smí proběhnout
// až na produkci, se vede jako krok pro majitele po povýšení, ne jako krok po nasazení. Rámec je společný, větu nesou i kontroly PRD a
// zapracování nálezů. Projekt bez pole slot (i s polem bez tabulka) má rámec beze změny a slot nezmiňuje žádné zadání bloku. Stejně
// projekt se slotem, který nasazuje uživatel (deploy_mode commit-only, jako ve stavbě a v kolečku): běh v něm nenasazuje nikam. Dokumenty
// řezu jdou v projektu se slotem do gitignorované složky docs/.vyhled/ (scénář 382). Režim
// nasazení čte blok i ze souboru args; kontrola opisu ho žádá jen v projektu se slotem, jinde chybějící deploy_mode rozdílem není.
import { argsPrd, kontrola, rozhrani, stub, SLOT, VETY_SLOTU, CWD, PLUGIN } from '../stuby.mjs'
import { spust } from '../harness.mjs'
import { CASTI3 } from './17-prd-tri-casti.mjs'

const VETA = 'Běh nasazuje na zkušební slot projektu, ne na produkci: sekce „Nasazení a kroky po něm“ a scénáře E2E míří na slot. Krok, který smí proběhnout až na produkci, veď jako krok pro majitele po povýšení, ne jako krok po nasazení.'
const VETA_VYHLED = 'Vedle tebe se staví předchozí řez a jeho kontrola i nasazení chtějí strom beze změny: do sledovaných souborů nepiš. PRD, scénáře a nové záznamy sporů tohoto řezu patří do docs/.vyhled/ (stejná struktura jako docs/, git ji nevidí; na místo je přesune skript před stavbou). V textu dokumentů cituj konečné cesty docs/prd/… a docs/e2e/…. Dosavadní spory čti v docs/vize-spory.md.'
// Zadání bez věty o složce a s cestami složky vrácenými na docs/: kromě slotu se nic jiného lišit nesmí.
const bezVyhledu = p => p.split('\n').filter(r => r !== VETA && r !== VETA_VYHLED).join('\n').replaceAll('docs/.vyhled/', 'docs/')
// Řez s částmi a s jedním nálezem kontroly kostry: architekt, autoři částí, kontroly a zapracování.
const odpoved = l => {
  if (l === 'prd:řez 05') return stub(l, { kriteria: 14, casti: CASTI3, odhad_radku: 3500, kontrakt_potreba: true })
  if (l === 'prd-check:řez 05:1') return stub(l, { verdikt: 'needs-fixes', nalezu: 1, blokujicich: 0, nalezy_ids: ['N1'], report_path: `${CWD}/docs/reviews/rez-05-prd-check.md` })
  return null
}

export default {
  nazev: 'PRD se slotem: rámec říká, že běh nasazuje na slot',
  blok: 'blok-prd',
  args: argsPrd({ slot: SLOT }),
  odpoved,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, rez: '05' })
    k.obsahuje(k.jeden('prd:řez 05'), VETA, 'větu o slotu v rámci architekta')
    const autori = k.pocet(/^prd-část:řez 05:K\d$/, 3, 'autoři částí')
    for (const a of autori) k.obsahuje(a, VETA, 'větu o slotu v rámci autora části')
    k.ok(volani.some(x => /^prd-check:/.test(x.label)) && volani.some(x => /^prd-fix:/.test(x.label)), `kontrola a zapracování v běhu: ${volani.map(x => x.label).join(', ')}`)
    for (const x of volani) k.obsahuje(x, VETA, 'větu o slotu ve společném rámci')
    // Věta je řádek rámce před úkolem, ne součást úkolu.
    const ar = volani.find(x => x.label === 'prd:řez 05')
    if (ar) k.ok(ar.prompt.split('\n').includes(VETA), 'věta o slotu není samostatný řádek rámce')
    rozhrani(k, volani)

    // Projekt bez slotu a pole slot bez tabulka: rámec beze změny, žádné zadání slot nezmiňuje.
    const zadani = b => b.volani.map(x => `${x.label}\n${x.prompt}`)
    const bez = await spust({ blok: 'blok-prd', args: argsPrd(), odpoved })
    k.navrat(bez.vysledek, { ok: true, rez: '05' })
    for (const x of bez.volani) k.ok(!VETY_SLOTU.test(x.prompt), `bez slotu, ${x.label}: zadání zmiňuje slot`)
    k.rovno(bez.volani.map(x => x.label), volani.map(x => x.label), 'bez slotu: stejná volání')
    k.rovno(zadani(bez), volani.map(x => `${x.label}\n${bezVyhledu(x.prompt)}`), 'zadání se slotem se od zadání bez slotu liší jen větami rámce a složkou dokumentů')
    for (const [jmeno, slot] of [['prázdný objekt', {}], ['objekt bez tabulka', { stav: SLOT.stav }], ['řetězec', 'zk1']]) {
      const b = await spust({ blok: 'blok-prd', args: argsPrd({ slot }), odpoved })
      k.rovno(zadani(b), zadani(bez), `slot jako ${jmeno}: zadání`)
    }
    // Projekt se slotem, který nasazuje uživatel: rámec beze změny. Režim config (i bez pole deploy_mode) větu nese.
    const commitOnly = await spust({ blok: 'blok-prd', args: argsPrd({ slot: SLOT, deploy_mode: 'commit-only' }), odpoved })
    k.rovno(zadani(commitOnly), zadani(bez), 'slot a commit-only: zadání jako bez slotu')
    const config = await spust({ blok: 'blok-prd', args: argsPrd({ slot: SLOT, deploy_mode: 'config' }), odpoved })
    k.rovno(zadani(config), zadani({ volani }), 'slot a config: zadání jako se slotem')

    // Ze souboru args: deploy_mode je v _pole souboru (stálé pole běhu) a schéma načítacího agenta ho zná.
    const VOLANI = { cwd: CWD, plugin_root: PLUGIN, rez: 5, args_file: 'docs/.prd-05.json' }
    const soubor = (extra, vynech = []) => { const data = { ...argsPrd({ rez: '05', ...extra }) }; return { ...Object.fromEntries(Object.entries(data).filter(([kl]) => !vynech.includes(kl))), _pole: Object.keys(data).sort() } }
    const zeSouboru = (prvni, druhe) => spust({ blok: 'blok-prd', args: VOLANI, odpoved: (l, p, o, st) => {
      if (l !== 'args:řez 05') return odpoved(l)
      st.data.n = (st.data.n || 0) + 1
      return st.data.n === 1 ? prvni : druhe
    } })
    const architekt = b => b.volani.find(x => x.label === 'prd:řez 05')
    const nacteni = b => b.volani.filter(x => x.label === 'args:řez 05')
    // Slot a commit-only v souboru: jedno načtení, věta v rámci není.
    const fCommit = await zeSouboru(soubor({ slot: SLOT, deploy_mode: 'commit-only' }), null)
    k.ok(nacteni(fCommit).length === 1 && !!architekt(fCommit) && !architekt(fCommit).prompt.includes(VETA), `soubor se slotem a commit-only: ${nacteni(fCommit).length} načtení, věta ${architekt(fCommit) && architekt(fCommit).prompt.includes(VETA)}`)
    k.pole(nacteni(fCommit)[0], ['slot', 'deploy_mode'], 'ARGS')
    // Agent deploy_mode v projektu se slotem vynechal: nové načtení ho jmenuje a věta v rámci pak není.
    const fVynechal = await zeSouboru(soubor({ slot: SLOT, deploy_mode: 'commit-only' }, ['deploy_mode']), soubor({ slot: SLOT, deploy_mode: 'commit-only' }))
    k.ok(nacteni(fVynechal).length === 2 && nacteni(fVynechal)[1].prompt.includes('Minule chybělo: deploy_mode') && !!architekt(fVynechal) && !architekt(fVynechal).prompt.includes(VETA), `vynechaný deploy_mode se slotem: ${nacteni(fVynechal).length} načtení`)
    // Slot a config v souboru: věta v rámci je.
    const fConfig = await zeSouboru(soubor({ slot: SLOT, deploy_mode: 'config' }), null)
    k.ok(nacteni(fConfig).length === 1 && !!architekt(fConfig) && architekt(fConfig).prompt.includes(VETA), 'soubor se slotem a config: věta v rámci')
    // Projekt bez slotu: chybějící deploy_mode v opisu rozdílem není (jako dřív), i když ho _pole souboru jmenuje.
    const fBez = await zeSouboru(soubor({ deploy_mode: 'config' }, ['deploy_mode']), null)
    k.ok(nacteni(fBez).length === 1 && fBez.vysledek && fBez.vysledek.ok === true, `bez slotu se deploy_mode nežádá: ${nacteni(fBez).length} načtení, ${JSON.stringify(fBez.vysledek && fBez.vysledek.duvod)}`)
    return k.chyby
  },
}
