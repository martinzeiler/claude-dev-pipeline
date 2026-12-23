// 375 · stavba · projekt se zkušebním slotem a řez s dokladem před migrací: agent dokladu slot nedostal (dalkove.py slot vezmi skončil
// kódem 4) a vrátil ok: false s bez_slotu: true. Blok zastaví stejně jako z nasazení: zastaveno, fáze ceka-na-slot, důvod ze skriptu,
// pokus se nepočítá, bez infra a nejdriv; doklad se podruhé nezkouší a nic se nenasazuje. Návrat nese commit řezu před dokladem a
// obnova_od doklad. Obnova od dokladu (i od_faze ceka-na-slot) přehraje z cache jen fáze před dokladem a živě pustí commit před dokladem,
// doklad a nasazení. Doklad, který přerušený běh už pořídil (zastavení přišlo až z nasazení), obnova od dokladu převezme a nový
// nepořizuje. Obnova od pozdější fáze (od_faze deploy) doklad nepřeměřuje a jeho návrat bez slotu by se vrátil z cache: doklad proto
// běží jednou znovu se značkou obnovy a teprve jeho návrat bez slotu blok zastaví.
import { argsStavby, kontrola, stub, hash, deploySeSlotem, deployBezSlotu, souborZastaveni, SLOT, SLOT_JMENO, BEZ_SLOTU, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const Z = 'ZNACKA-375', C0 = hash('commit řezu před dokladem 375'), DOKLAD = `${CWD}/docs/e2e/rez-05-doklad-pred.md`
const ARGS = { slot: SLOT, doklad_pred: true }
const BEZ = { ok: false, path: '', bez_slotu: true, duvod: BEZ_SLOTU }
const OK = { ok: true, path: DOKLAD, souhrn: 'tabulka zajezdy: 412 řádků', slot: SLOT_JMENO }
const zaklad = doklad => (l, p, o, st) => {
  if (l === 'deploy:řez 05:0') return stub(l, { stav: 'commit-only', commit: C0, commit_zapisu: '', report_path: '', health: '' })
  if (l === 'doklad:řez 05') return typeof doklad === 'function' ? doklad(st) : doklad
  if (l === 'deploy:řez 05:1') return deploySeSlotem(l, { commit: C0 })
  return null
}
const zive = b => b.volani.filter(x => !x.z_cache).map(x => x.label), zCache = b => b.volani.filter(x => x.z_cache).map(x => x.label)

export default {
  nazev: 'slot: doklad bez volného slotu zastaví s fází ceka-na-slot, obnova od dokladu',
  blok: 'blok-stavby',
  args: argsStavby(ARGS),
  odpoved: zaklad(BEZ),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'zastaveno', faze: 'ceka-na-slot', obnova_od: 'doklad', detail: BEZ_SLOTU, pokusy: 1, commit: C0, commit_hlavni: '' })
    k.ok(v && !['infra', 'infra_trida', 'nejdriv', 'slot'].some(p => p in v), `návrat bez infra, nejdriv a slotu: ${JSON.stringify(v && [v.infra, v.infra_trida, v.nejdriv, v.slot])}`)
    k.rovno(v && v.nasazeni && v.nasazeni.map(x => x.stav), ['commit-pred-dokladem'], 'historie nasazení: jen commit před dokladem')
    k.pocet(/^doklad:/, 1, 'doklad bez slotu se podruhé nezkouší')
    k.nic(/^(deploy:řez 05:1$|e2e|implement:řez 05:2|diagnose|uzavření:řez 05$)/, 'bez slotu se nenasazuje, neměří ani neopakuje')
    const soubor = souborZastaveni(volani)
    k.ok(!!soubor && soubor.faze === 'ceka-na-slot' && !('slot' in soubor), `soubor zastavení: ${JSON.stringify(soubor && [soubor.faze, soubor.slot])}`)
    k.ok(logy.some(l => l.startsWith(`řez 05 zastaven v pokusu 1: čeká na slot (žádný volný) (${BEZ_SLOTU}); pokus se nepočítá, blok čeká na obnovu od fáze doklad`)), `log zastavení: ${JSON.stringify(logy.slice(-2))}`)

    // Obnova od fáze z návratu (obnova_od) i od jména fáze zastavení: před dokladem z cache, commit před dokladem, doklad a nasazení živě.
    for (const odFaze of [v ? v.obnova_od : 'doklad', 'ceka-na-slot']) {
      const b = await spust({ blok: 'blok-stavby', args: argsStavby({ ...ARGS, obnova: { od_faze: odFaze, znacka: Z, pokus: 1 } }), odpoved: zaklad(OK) }, { cache: volani })
      const o = kontrola(b.volani)
      o.navrat(b.vysledek, { ok: true, vysledek: 'hotovo', pokusy: 1, slot: SLOT_JMENO, doklad_pred: DOKLAD, commit_hlavni: C0 })
      o.rovno(zCache(b), ['implement:řez 05:1', 'review:řez 05:1', 'thermo:řez 05', 'verify:řez 05:1'], 'volání z cache')
      o.rovno(zive(b), ['obnova-stav:řez 05', 'deploy:řez 05:0', 'doklad:řez 05', 'deploy:řez 05:1', 'e2e:řez 05:1', 'uzavření:řez 05'], 'živá volání obnovy')
      const dk = o.jeden('doklad:řez 05')
      o.obsahuje(dk, Z, 'značka obnovy v dokladu'); o.obsahuje(dk, `dalkove.py slot vezmi ${CWD}`, 'doklad si po obnově bere slot')
      o.obsahuje(dk, 'když soubor už existuje (dřívější pokus nebo přerušený běh), nepřepisuj ho', 'existující doklad se nepřepisuje')
      o.obsahuje(o.jeden('deploy:řez 05:0'), 'může už existovat (git log --first-parent --grep): nový nedělej', 'commit řezu z přerušeného běhu se nedělá podruhé')
      o.ok(!b.logy.some(l => /neznámá fáze/.test(l)), 'fáze pro obnovu známá')
      k.chyby.push(...o.chyby.map(c => `obnova od ${odFaze}: ${c}`))
    }

    // Obnova od pozdější fáze (deploy): commit před dokladem i doklad bez slotu se vrátí z cache, doklad pak běží jednou znovu živě se
    // značkou obnovy a běh pokračuje nasazením. Když slot není volný ani teď, blok zastaví znovu a nenasazuje.
    const pozde = await spust({ blok: 'blok-stavby', args: argsStavby({ ...ARGS, obnova: { od_faze: 'deploy', znacka: Z, pokus: 1 } }), odpoved: zaklad(OK) }, { cache: volani })
    const p = kontrola(pozde.volani)
    p.navrat(pozde.vysledek, { ok: true, vysledek: 'hotovo', pokusy: 1, slot: SLOT_JMENO, doklad_pred: DOKLAD })
    p.rovno(zCache(pozde), ['implement:řez 05:1', 'review:řez 05:1', 'thermo:řez 05', 'verify:řez 05:1', 'deploy:řez 05:0', 'doklad:řez 05'], 'volání z cache')
    p.rovno(zive(pozde), ['doklad:řez 05', 'obnova-stav:řez 05', 'deploy:řez 05:1', 'e2e:řez 05:1', 'uzavření:řez 05'], 'živá volání: doklad znovu, pak nasazení')
    p.obsahuje(pozde.volani.filter(x => x.label === 'doklad:řez 05')[1], `Obnova běhu (${Z}): přerušený běh slot nedostal a doklad nevznikl; proveď zadání znovu od prvního kroku nad dnešním stavem.`, 'druhé zadání dokladu se značkou obnovy')
    p.ok(pozde.logy.some(l => l === 'doklad před nasazením: obnova od fáze deploy doklad nepřeměřila a jeho návrat bez slotu je z přerušeného běhu; doklad běží znovu'), `log obnovy od pozdější fáze: ${JSON.stringify(pozde.logy.filter(l => /doklad/.test(l)))}`)
    k.chyby.push(...p.chyby.map(c => `obnova od deploye: ${c}`))
    const porad = await spust({ blok: 'blok-stavby', args: argsStavby({ ...ARGS, obnova: { od_faze: 'deploy', znacka: Z, pokus: 1 } }), odpoved: zaklad(BEZ) }, { cache: volani })
    k.navrat(porad.vysledek, { ok: true, vysledek: 'zastaveno', faze: 'ceka-na-slot', obnova_od: 'doklad' })
    k.ok(porad.volani.filter(x => x.label === 'doklad:řez 05').length === 2 && !porad.volani.some(x => x.label === 'deploy:řez 05:1'), 'slot není volný ani po obnově: doklad jednou znovu, nasazení ne')

    // První pokus o doklad selhal jinak (dotaz), druhý slot nedostal: zastavení platí i z druhého pokusu.
    const druhy = await spust({ blok: 'blok-stavby', args: this.args, odpoved: zaklad(st => { st.data.n = (st.data.n || 0) + 1; return st.data.n === 1 ? { ok: false, path: '', duvod: 'dotaz selhal' } : BEZ }) })
    k.navrat(druhy.vysledek, { ok: true, vysledek: 'zastaveno', faze: 'ceka-na-slot', obnova_od: 'doklad' })
    k.ok(druhy.volani.filter(x => x.label === 'doklad:řez 05').length === 2, 'doklad s jedním pokusem navíc')

    // Zastavení až z nasazení (doklad vznikl, držený slot pak nese cizí commit): návrat nese obnova_od deploy a slot z dokladu.
    const CIZI = 'slot: zk1 nese cizí commit 9f3c2aa · větev vize/jina'
    const zNasazeni = (l, p, o, st) => l === 'deploy:řez 05:1' ? deployBezSlotu(l, { duvod: CIZI }) : zaklad(OK)(l, p, o, st)
    const prvni = await spust({ blok: 'blok-stavby', args: this.args, odpoved: zNasazeni })
    k.navrat(prvni.vysledek, { ok: true, vysledek: 'zastaveno', faze: 'ceka-na-slot', obnova_od: 'deploy', detail: CIZI, slot: SLOT_JMENO })
    k.rovno((souborZastaveni(prvni.volani) || {}).slot, SLOT_JMENO, 'soubor zastavení nese slot z dokladu')
    // Obnova od deploye (obnova_od): commit před dokladem i doklad z cache, živě jen nasazení a dál.
    const odDeploye = await spust({ blok: 'blok-stavby', args: argsStavby({ ...ARGS, obnova: { od_faze: 'deploy', znacka: Z, pokus: 1 } }), odpoved: zaklad(OK) }, { cache: prvni.volani })
    k.navrat(odDeploye.vysledek, { ok: true, vysledek: 'hotovo', slot: SLOT_JMENO, doklad_pred: DOKLAD })
    k.rovno(zive(odDeploye), ['obnova-stav:řez 05', 'deploy:řez 05:1', 'e2e:řez 05:1', 'uzavření:řez 05'], 'obnova od deploye: živá volání')
    // Obnova od jména fáze zastavení (u řezu s dokladem je to doklad): obnova-stav doklad přerušeného běhu najde, nový se nepořizuje
    // a commit před dokladem se nepouští; nasazení dostane původní doklad.
    const sDokladem = await spust({ blok: 'blok-stavby', args: argsStavby({ ...ARGS, obnova: { od_faze: 'ceka-na-slot', znacka: Z, pokus: 1 } }),
      odpoved: (l, p, o, st) => l === 'obnova-stav:řez 05' ? { commit_rezu: '', head_shodny: false, nasazeni_dolozeno: false, provedene_kroky: [], doklad_pred: DOKLAD, slot: SLOT_JMENO } : zaklad(OK)(l, p, o, st) }, { cache: prvni.volani })
    const s = kontrola(sDokladem.volani)
    s.navrat(sDokladem.vysledek, { ok: true, vysledek: 'hotovo', slot: SLOT_JMENO, doklad_pred: DOKLAD })
    s.rovno(zive(sDokladem), ['obnova-stav:řez 05', 'deploy:řez 05:1', 'e2e:řez 05:1', 'uzavření:řez 05'], 'živá volání: bez commitu před dokladem a bez nového dokladu')
    s.obsahuje(s.jeden('deploy:řez 05:1'), `migraci aplikuj jen když existuje ${DOKLAD}`, 'nasazení s dokladem přerušeného běhu')
    s.ok(sDokladem.logy.some(l => l === `doklad před nasazením: platí doklad z přerušeného běhu (${DOKLAD}), znovu se nepořizuje`), `log převzatého dokladu: ${JSON.stringify(sDokladem.logy.filter(l => /doklad/.test(l)))}`)
    k.chyby.push(...s.chyby.map(c => `obnova s dokladem přerušeného běhu: ${c}`))
    return k.chyby
  },
}
