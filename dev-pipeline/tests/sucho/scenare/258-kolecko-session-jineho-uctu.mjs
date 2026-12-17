// 258 · kolečko · 1.13.0 (spec E7): po přepnutí účtu runtime spuštění agenta odmítne s textem „belongs to another account“. Blok
// zadání opakuje po minutě, nejvýš třikrát, stejným zadáním (agent nezačal, věta o rozdělané práci se nepřidává); když odmítání trvá,
// kolečko zastaví s fází agenti jako u limitu účtu a nic dalšího nespouští. Dřív tři rychlé pokusy a tiché přeskočení agenta.
// Totéž platí pro načtení args, první volání bloku po změně session.
import { argsKolecko, kontrola, CWD, PLUGIN, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const CHYBA = 'This session belongs to another account. Run /login to continue.'
const AGENTI = { ok: true, vysledek: 'zastaveno', faze: 'agenti', infra: true, infra_trida: 'ucet', review_passed: false }
// Agent s labelem podle re odmítne prvních n spuštění, pak odpovídá výchozím stubem.
const odmita = (re, n) => (l, p, o, st) => { if (re.test(l) && st.pocty[l] <= n) throw new Error(CHYBA); return null }

export default {
  nazev: 'session jiného účtu: opakování po minutě, pak fáze agenti',
  blok: 'blok-kolecko',
  args: argsKolecko(),
  // Dvě odmítnutí, třetí spuštění projde: kolečko doběhne celé.
  odpoved: odmita(/^thermo:kolečko$/, 2),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', review_passed: true })
    const th = k.pocet(/^thermo:kolečko$/, 3, 'dvě odmítnutí a úspěšné spuštění')
    k.ok(th.every(x => x.prompt === th[0].prompt), 'opakované zadání je stejné')
    k.ok(!th.some(x => /Předchozí běh tohoto zadání skončil bez výsledku/.test(x.prompt)), 'věta o rozdělané práci u agenta, který nezačal')
    k.nic(/^sonda:/, 'sonda při odmítnutí session')
    k.ok(logy.filter(l => /^thermo:kolečko: session patří jinému účtu, opakuji za 60 s \((1|2)\/3\)$/.test(l)).length === 2, `logy opakování: ${logy.filter(l => /jinému účtu/.test(l)).join(' | ')}`)
    k.ok(!logy.some(l => /agent nevrátil výsledek, opakuji/.test(l)), 'odmítnutí session se nepočítá jako pokus bez výsledku')

    // Odmítání trvá: první spuštění a tři opakování, pak zastavení s fází agenti; žádný další agent, žádná sonda, závěr neběží.
    const trva = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: odmita(/^thermo:kolečko$/, 99) })
    const t = kontrola(trva.volani)
    t.navrat(trva.vysledek, { ...AGENTI, follow_ups: [], odmitnute: [], reports: [] })
    t.rovno(trva.volani.map(x => x.label), ['thermo:kolečko', 'thermo:kolečko', 'thermo:kolečko', 'thermo:kolečko'], 'spuštění a tři opakování, nic dalšího')
    t.ok(/agenti neběží: thermo:kolečko: .*belongs to another account/.test(S(trva.vysledek && trva.vysledek.detail)), `detail: ${JSON.stringify(trva.vysledek && trva.vysledek.detail)}`)
    t.ok(trva.vysledek && !('obnova_od' in trva.vysledek), 'návrat bez obnova_od (obnova přes resumeFromRunId se stejnými args)')
    t.ok(trva.logy.some(l => /^thermo:kolečko: session patří jinému účtu i po 3 opakováních, agenti neběží/.test(l)) && !trva.logy.some(l => /kolečko selhalo/.test(l)), 'log zastavení, ne selhání')
    k.chyby.push(...t.chyby.map(c => `odmítání trvá: ${c}`))

    // Uprostřed kolečka (souběžné bezpečnostní metodiky): obě se opakují, pak zastavení; fáze se tiše nepřeskočí a nasazení neběží.
    const sec = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: odmita(/^security:/, 99) })
    const s = kontrola(sec.volani)
    s.navrat(sec.vysledek, AGENTI)
    s.nic(/^(verify|deploy|e2e|e2e-scénáře|závěr|commit):/, 'po odmítnutí session v bezpečnosti')
    s.ok(sec.volani.filter(x => /^security:/.test(x.label)).length >= 4, `opakování bezpečnostních metodik: ${sec.volani.filter(x => /^security:/.test(x.label)).length}`)
    k.chyby.push(...s.chyby.map(c => `uprostřed: ${c}`))

    // Obnova přes cache po přihlášení: odmítnutá volání výsledek nemají, přehrají se živě a kolečko doběhne.
    const obnova = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: () => null }, { cache: sec.volani })
    const o = kontrola(obnova.volani)
    o.navrat(obnova.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true })
    o.ok(o.jeden('thermo:kolečko').z_cache, 'thermo z cache'); o.ok(!o.jeden('security:kolečko:čočka').z_cache, 'bezpečnost živě')
    k.chyby.push(...o.chyby.map(c => `obnova: ${c}`))

    // Načtení args (první volání bloku po změně session): stejné opakování, pak zastavení s fází agenti; jednou odmítnuté načtení projde.
    const ARGS_FILE = { cwd: CWD, plugin_root: PLUGIN, args_file: `${CWD}/docs/.kolecko.json` }
    const nacteni = await spust({ blok: 'blok-kolecko', args: ARGS_FILE, odpoved: odmita(/^args:kolečko$/, 99) })
    k.navrat(nacteni.vysledek, AGENTI)
    k.rovno(nacteni.volani.map(x => x.label), ['args:kolečko', 'args:kolečko', 'args:kolečko', 'args:kolečko'], 'načtení args: spuštění a tři opakování')
    const jednou = await spust({ blok: 'blok-kolecko', args: ARGS_FILE, odpoved: odmita(/^args:kolečko$/, 1) })
    k.navrat(jednou.vysledek, { ok: true, vysledek: 'hotovo' })
    k.ok(jednou.volani.filter(x => x.label === 'args:kolečko').length === 2 && jednou.logy.some(l => /^args:kolečko: session patří jinému účtu, opakuji za 60 s \(1\/3\)$/.test(l)), 'načtení args: jedno opakování a log')
    return k.chyby
  },
}
