// 331 · PRD · 1.13.0 (spec E7): totéž v bloku PRD. Text „belongs to another account“ při spuštění agenta znamená čekat 60 s a zkusit totéž
// zadání znovu, nejvýš třikrát, bez sondy; pak blok končí ok: false s fází agenti jako u limitu účtu. Kontrolu jedné části blok jinak
// oželí (kontrola.bez_kontroly): cizí účet ji tiše nepřeskočí.
import { argsPrd, kontrola, stub, S, CWD, PLUGIN } from '../stuby.mjs'
import { spust, nactiBlok } from '../harness.mjs'
import { CASTI3 } from './17-prd-tri-casti.mjs'

const TEXT = 'This session belongs to another account. Sign in to the account that started it, or start a new session.'
const sCastmi = l => (l === 'prd:řez 05' ? stub(l, { kriteria: 10, casti: CASTI3, odhad_radku: 3500, kontrakt_potreba: true }) : null)
const jinyUcet = (re, kolikrat, jinak = () => null) => (l, p, o, stav) => { if (re.test(l) && stav.pocty[l] <= kolikrat) throw new Error(TEXT); return jinak(l) }

export default {
  nazev: 'PRD: session jiného účtu, opakování po 60 s, pak fáze agenti',
  blok: 'blok-prd',
  args: argsPrd(),
  odpoved: jinyUcet(/^prd:/, 2),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    // Dvakrát cizí účet, napotřetí architekt běží: blok doběhne.
    k.navrat(v, { ok: true, rez: '05' })
    const ar = k.pocet(/^prd:řez 05$/, 3, 'dvě odmítnutá spuštění a jedno úspěšné')
    k.ok(ar.length === 3 && ar.every(x => x.prompt === ar[0].prompt), 'opakování nese totéž zadání')
    k.nic(/^sonda:/, 'sonda při cizím účtu')
    k.ok(logy.some(l => l === 'prd:řez 05: session patří jinému účtu, opakuji za 60 s (2/3)'), `log opakování: ${logy.filter(l => /jinému účtu/.test(l)).join(' | ')}`)

    // Trvale cizí účet u architekta: první volání a tři opakování, pak ok: false s fází agenti.
    const trvale = await spust({ blok: 'blok-prd', args: argsPrd(), odpoved: jinyUcet(/^prd:/, Infinity) })
    k.navrat(trvale.vysledek, { ok: false, rez: '05', faze: 'agenti' })
    k.rovno(trvale.volani.map(x => x.label), Array(4).fill('prd:řez 05'), 'první volání a tři opakování, bez sondy')
    k.ok(/agenti neběží: prd:řez 05: This session belongs to another account/.test(S(trvale.vysledek && trvale.vysledek.duvod)), `návrat.duvod: ${JSON.stringify(trvale.vysledek && trvale.vysledek.duvod)}`)

    // Kontrola jedné části bez výsledku blok jinak nezastaví; cizí účet ano.
    const cast = `prd-check:řez 05:část ${CASTI3[0].id}:1`
    const kontrolaCasti = await spust({ blok: 'blok-prd', args: argsPrd(), odpoved: jinyUcet(new RegExp(`^${cast}$`), Infinity, sCastmi) })
    const m = kontrola(kontrolaCasti.volani)
    m.navrat(kontrolaCasti.vysledek, { ok: false, rez: '05', faze: 'agenti' })
    m.pocet(new RegExp(`^${cast}$`), 4, 'kontrola části: první volání a tři opakování')
    m.nic(/^prd-fix:/, 'zapracování po cizím účtu')
    k.chyby.push(...m.chyby.map(x => `kontrola části: ${x}`))

    // Skutečná délka čekání: blok přehraný s vlastním časovačem čeká třikrát 60 s.
    const cekani = []
    const navrat = await nactiBlok('blok-prd')(argsPrd(), async () => { throw new Error(TEXT) }, () => {}, () => {}, fns => Promise.all(fns.map(f => f())), (f, ms) => { cekani.push(ms); f(); return 0 })
    k.rovno(cekani, [60000, 60000, 60000], 'čekání mezi opakováními')
    k.navrat(navrat, { ok: false, faze: 'agenti' })

    // Načtení args ze souboru (první volání bloku, vlastní smyčka): stejné opakování; trvale cizí účet končí fází agenti.
    const VOLANI = { cwd: CWD, plugin_root: PLUGIN, rez: 5, args_file: 'docs/.prd-05.json' }
    const zeSouboru = l => (l === 'args:řez 05' ? { ...argsPrd({ rez: '05' }) } : null)
    const argsOk = await spust({ blok: 'blok-prd', args: VOLANI, odpoved: jinyUcet(/^args:/, 2, zeSouboru) })
    k.navrat(argsOk.vysledek, { ok: true, rez: '05' })
    k.ok(argsOk.volani.filter(x => x.label === 'args:řez 05').length === 3 && !argsOk.volani.some(x => /^sonda:/.test(x.label)), 'načtení args: dvě odmítnutí a jedno úspěšné, bez sondy')
    const argsNe = await spust({ blok: 'blok-prd', args: VOLANI, odpoved: jinyUcet(/^args:/, Infinity) })
    k.navrat(argsNe.vysledek, { ok: false, rez: '05', faze: 'agenti' })
    k.rovno(argsNe.volani.map(x => x.label), Array(4).fill('args:řez 05'), 'načtení args: první volání a tři opakování, nic dalšího')
    return k.chyby
  },
}
