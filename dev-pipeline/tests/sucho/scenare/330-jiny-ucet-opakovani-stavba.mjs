// 330 · stavba · 1.13.0 (spec E7): runtime po přepnutí účtu odmítne agenta spustit s textem „belongs to another account“. Blok čeká 60 s
// a zkouší totéž zadání znovu, nejvýš třikrát (bez věty o rozdělané práci, agent se nespustil, a bez sondy); když to přejde, běží dál.
// Trvá-li to i po třech opakováních, platí cesta agentiDole jako u limitu účtu: zastavení s fází agenti, pokus se nepočítá a nic dalšího
// neběží. Platí i u agenta, jehož výsledek blok jinak nevyžaduje (review): žádné tiché přeskočení.
import { argsStavby, kontrola, NIC, S, CWD, PLUGIN } from '../stuby.mjs'
import { spust, nactiBlok } from '../harness.mjs'

const TEXT = 'This session belongs to another account. Sign in to the account that started it, or start a new session.'
const AGENTI = { ok: true, vysledek: 'zastaveno', faze: 'agenti', infra: true, infra_trida: 'ucet', pokusy: 1 }
// Prvních kolik volání labelu podle vzoru spadne na cizí účet (Infinity = všechna).
const jinyUcet = (re, kolikrat) => (l, p, o, stav) => { if (re.test(l) && stav.pocty[l] <= kolikrat) throw new Error(TEXT); return null }

export default {
  nazev: 'session jiného účtu: opakování po 60 s, pak zastavení s fází agenti',
  blok: 'blok-stavby',
  args: argsStavby(),
  odpoved: jinyUcet(/^implement:/, 2),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    // Dvakrát cizí účet, napotřetí agent běží: řez doběhne.
    k.navrat(v, { ok: true, vysledek: 'hotovo', pokusy: 1 })
    const im = k.pocet(/^implement:řez 05:1$/, 3, 'dvě odmítnutá spuštění a jedno úspěšné')
    k.ok(im.length === 3 && im.every(x => x.prompt === im[0].prompt), 'opakování nese totéž zadání (bez věty o rozdělané práci)')
    k.nic(/^sonda:/, 'sonda při cizím účtu')
    k.ok(logy.some(l => l === 'implement:řez 05:1: session patří jinému účtu, opakuji za 60 s (1/3)') && logy.some(l => l.endsWith('opakuji za 60 s (2/3)')), `log opakování: ${logy.filter(l => /jinému účtu/.test(l)).join(' | ')}`)

    // Trvale cizí účet: první volání a tři opakování, pak zastavení s fází agenti; nic dalšího neběží.
    const trvale = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: jinyUcet(/^implement:/, Infinity) })
    k.navrat(trvale.vysledek, AGENTI)
    k.rovno(trvale.volani.map(x => x.label), Array(4).fill('implement:řez 05:1'), 'první volání a tři opakování, bez sondy')
    k.ok(/agenti neběží: implement:řez 05:1: This session belongs to another account/.test(S(trvale.vysledek && trvale.vysledek.detail)), `návrat.detail: ${JSON.stringify(trvale.vysledek && trvale.vysledek.detail)}`)
    k.ok(trvale.logy.some(l => /session patří jinému účtu i po 3 opakováních, agenti neběží/.test(l)), 'log zastavení')

    // Review blok jinak toleruje bez výsledku („pokračuji bránou“): cizí účet ho tiše nepřeskočí.
    const rev = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: jinyUcet(/^review:/, Infinity) })
    k.navrat(rev.vysledek, AGENTI)
    k.ok(rev.volani.filter(x => x.label === 'review:řez 05:1').length === 4 && !rev.volani.some(x => /^(verify|deploy|e2e|uzavření):/.test(x.label)), `po cizím účtu u review nic neběží: ${rev.volani.map(x => x.label).join(', ')}`)

    // Skutečná délka čekání: blok přehraný s vlastním časovačem čeká třikrát 60 s.
    const cekani = []
    const navrat = await nactiBlok('blok-stavby')(argsStavby(), async () => { throw new Error(TEXT) }, () => {}, () => {}, fns => Promise.all(fns.map(f => f())), (f, ms) => { cekani.push(ms); f(); return 0 })
    k.rovno(cekani, [60000, 60000, 60000], 'čekání mezi opakováními')
    k.navrat(navrat, AGENTI)

    // Agent bez výsledku po dvou odmítnutích: běžná tři volání a sonda platí dál, opakování kvůli účtu se do nich nepočítají.
    const smes = await spust({ blok: 'blok-stavby', args: argsStavby({ max_pokusu: 1 }), odpoved: (l, p, o, stav) => { if (!/^implement:/.test(l)) return null; if (stav.pocty[l] <= 2) throw new Error(TEXT); return NIC } })
    k.navrat(smes.vysledek, { ok: true, vysledek: 'selhalo', faze: 'implementace', pokusy: 1 })
    const si = smes.volani.filter(x => x.label === 'implement:řez 05:1')
    k.rovno(smes.volani.map(x => x.label).slice(0, 6), [...Array(5).fill('implement:řez 05:1'), 'sonda:implement:řez 05:1'], 'dvě odmítnutí, tři běžná volání a sonda')
    k.ok(si.length === 5 && si[2].prompt === si[0].prompt && /Předchozí běh tohoto zadání skončil bez výsledku/.test(si[3].prompt) && !/Předchozí běh tohoto zadání/.test(si[2].prompt), 'věta o rozdělané práci až po volání bez výsledku')

    // Načtení args ze souboru (první volání bloku, vlastní smyčka): stejné opakování; trvale cizí účet zastaví blok před pokusem 1.
    const VOLANI = { cwd: CWD, plugin_root: PLUGIN, rez: 5, args_file: 'docs/.stavba-05.json' }
    const argsOk = await spust({ blok: 'blok-stavby', args: VOLANI, odpoved: jinyUcet(/^args:/, 2) })
    k.navrat(argsOk.vysledek, { ok: true, vysledek: 'hotovo' })
    k.ok(argsOk.volani.filter(x => x.label === 'args:řez 05').length === 3 && !argsOk.volani.some(x => /^sonda:/.test(x.label)), 'načtení args: dvě odmítnutí a jedno úspěšné, bez sondy')
    const argsNe = await spust({ blok: 'blok-stavby', args: VOLANI, odpoved: jinyUcet(/^args:/, Infinity) })
    k.navrat(argsNe.vysledek, { ...AGENTI, pokusy: 0 })
    k.rovno(argsNe.volani.map(x => x.label), Array(4).fill('args:řez 05'), 'načtení args: první volání a tři opakování, nic dalšího')
    return k.chyby
  },
}
