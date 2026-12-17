// 253 · kolečko · 1.13.0 (spec B3, review B1): oprava dluhu, která zůstane bez testu i po doplňovacím volání, várku nepustí k bráně
// ani ke commitu a kolečko vrací selhalo ve fázi dluh s jmenovitým detailem (položka, balíček). Doplňovací volání je jedno. Opravy
// zastavené várky blok hned odloží stranou (agent pustí scripts/zbytek-rezu.sh: patch v docs/e2e/, strom zpět na poslední commit)
// a návrat patch jmenuje v zastavena_varka; neprověřené opravy tak nevezme žádný pozdější commit. Obnova od fáze dluh vrátí první
// průchod várky z cache až po odložení a várku jednou zopakuje živě, se značkou obnovy a cestou k patchi v zadání oprav.
import { argsKolecko, kontrola, oprava, testyDluhu, NIC, CWD, PLUGIN, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const P1 = '[řez 03 · api] [oprava] apps/a.ts: chybí validace vstupu DLUH-253-1'
const P2 = '[řez 04 · api] [oprava] apps/a.ts: součet přes půlnoc DLUH-253-2'
const PATCH = 'docs/e2e/rez-00-zbytek.patch'
const odlozeno = (extra = {}) => ({ ok: true, patch: `${CWD}/${PATCH}`, soubory: ['apps/a.ts', 'apps/a.test.ts'], ponechano: [], duvod: '', ...extra })
const sber = l => l === 'dluh:kolečko' ? { celkem: 2, balicky: [{ soubory: ['apps/a.ts'], polozky: [{ id: 'D1', text: P1, radek: 3 }, { id: 'D2', text: P2, radek: 4 }] }] } : null
const BEZ_TESTU = oprava({ opraveno: 2, opravene_ids: ['D1', 'D2'], testy: testyDluhu(['D1']), zmenena_mista: ['apps/a.ts: validuj'] })
const NEDOPLNENO = oprava({ opraveno: 0, opravene_ids: ['D2'], testy: [], zmenena_mista: [] })
// První průchod várky: D2 bez testu, doplnění test nepřidá ani opravu neodmítne. Opakování várky (druhé volání opravy) test nese.
const zakladni = (opakovani = oprava({ opraveno: 2, opravene_ids: ['D1', 'D2'], testy: testyDluhu(['D1', 'D2']), zmenena_mista: ['apps/a.ts: validuj', 'apps/a.test.ts'] })) => (l, p, o, st) => {
  if (l === 'fix:kolečko:dluh:1') return st.pocty[l] === 1 ? BEZ_TESTU : opakovani
  if (l === 'fix:kolečko:dluh:1:test') return NEDOPLNENO
  if (l === 'odložení:kolečko:dluh') return odlozeno()
  return sber(l)
}
const DETAIL = 'oprava dluhu bez testu ani po doplňovacím volání: D2 „[řez 04 · api] [oprava] apps/a.ts: součet přes půlnoc DLUH-253-2“ (balíček 1: apps/a.ts)'
const SELHALO = { ok: true, vysledek: 'selhalo', faze: 'dluh', obnova_od: 'dluh', review_passed: false }

export default {
  nazev: 'kolečko: oprava dluhu bez testu ani napodruhé, várka odložená do patche',
  blok: 'blok-kolecko',
  args: argsKolecko(),
  odpoved: zakladni(),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ...SELHALO, zastavena_varka: { varka: 'dluh', patch: PATCH, ve_stromu: false, soubory: ['apps/a.ts', 'apps/a.test.ts'] } })
    k.rovno(v && v.detail, `${DETAIL}; várka není commitnutá, její opravy jsou odložené v ${PATCH} a strom je vrácen na poslední commit`, 'jmenovitý detail s odložením')
    // Jedno doplňovací volání, odložení, pak nic: žádná brána, commit, další várka, bezpečnost, nasazení ani závěr; bez obnovy se neopakuje.
    k.rovno(volani.map(x => x.label).slice(-4), ['dluh:kolečko', 'fix:kolečko:dluh:1', 'fix:kolečko:dluh:1:test', 'odložení:kolečko:dluh'], 'konec průchodu: oprava, doplnění, odložení')
    k.nic(/^(verify|commit):kolečko:dluh/, 'brána a commit várky s opravou bez testu'); k.nic(/^(dluh:kolečko:2|security|deploy|e2e|e2e-scénáře|závěr):/, 'po zastavené várce')
    k.ok(v && Array.isArray(v.commity) && !v.commity.length, `žádný commit: ${JSON.stringify(v && v.commity)}`)
    k.rovno(v && v.dluh, { polozek: 2, opraveno: 0, odmitnuto: 2, uz_vyreseno: 0, varek: 1, citelnost: { polozek: 0, opraveno: 0, zbyva: 0 }, bez_testu: 0 }, 'počty dluhu zastavené várky')
    // Odložení: agent nasazení pustí zbytek-rezu.sh; nic jiného nevrací, neopravuje, necommituje.
    const od = k.jeden('odložení:kolečko:dluh')
    k.agent(od, 'dev-pipeline:deploy', 'sonnet', 'medium'); k.rovno(od && od.phase, 'Dluh', 'fáze odložení')
    for (const t of [`Úkol: odložení zastavené várky kolečka (dluh). Várka neprošla kontrolou a její opravy nesmí do commitu: ${DETAIL}.`, `Spusť \`bash ${PLUGIN}/scripts/zbytek-rezu.sh ${CWD} 0\``,
      'git stash, checkout ani restore sám nepouštěj', "`git status --porcelain -- . ':(exclude)docs'` nic nevypíše", 'Nic neopravuj a necommituj; dokumenty v docs/ nech být.']) k.obsahuje(od, t)
    k.pole(od, ['ok', 'patch', 'soubory', 'ponechano', 'duvod', 'predavka'], 'ODLOZENI')
    for (const x of [od, k.jeden('fix:kolečko:dluh:1:test'), k.jeden('fix:kolečko:dluh:1')]) k.neobsahuje(x, 'Obnova běhu', 'značka obnovy v běhu bez obnovy')
    k.ok(logy.some(l => l === `dluh: zastavená várka odložena do ${PATCH}`) && logy.some(l => /^kolečko selhalo ve fázi dluh: oprava dluhu bez testu/.test(l)), `logy: ${logy.filter(l => /zastaven|selhalo/.test(l)).join(' | ')}`)

    // Doplňovací volání bez výsledku: stejné zastavení, detail to říká.
    const bez = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: (l, p, o, st) => l === 'fix:kolečko:dluh:1:test' ? NIC : zakladni()(l, p, o, st) })
    k.ok(bez.vysledek && bez.vysledek.vysledek === 'selhalo' && /D2 „.*\(balíček 1: apps\/a\.ts; agent doplnění testu nevrátil výsledek\); várka není commitnutá, její opravy jsou odložené/.test(S(bez.vysledek.detail)), `doplnění bez výsledku: ${JSON.stringify(bez.vysledek && bez.vysledek.detail)}`)

    // Odložení se nepodaří (příkaz selže, nebo agent nevrátí výsledek): návrat říká, že opravy zůstaly ve stromu a čím je odložit.
    for (const [jmeno, odp, re] of [['příkaz selhal', odlozeno({ ok: false, patch: '', soubory: [], duvod: 'zbytek-rezu: patch se nepodařilo ověřit' }), /nepodařilo odložit \(zbytek-rezu: patch se nepodařilo ověřit\)/], ['agent bez výsledku', NIC, /nepodařilo odložit \(agent odložení nevrátil výsledek\)/]]) {
      const b = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: (l, p, o, st) => l === 'odložení:kolečko:dluh' ? odp : zakladni()(l, p, o, st) })
      const m = kontrola(b.volani.filter(x => !/^sonda:/.test(x.label)))
      // Neodložené zbytky: obnova_od nese doplněk „odlozit“, se kterým obnova začne fázi Dluh odložením.
      m.navrat(b.vysledek, { ...SELHALO, obnova_od: 'dluh:odlozit', zastavena_varka: { varka: 'dluh', patch: '', ve_stromu: true, soubory: [] } })
      m.ok(re.test(S(b.vysledek && b.vysledek.detail)) && S(b.vysledek && b.vysledek.detail).includes(`zůstávají v pracovním stromě; obnov s od_faze „dluh:odlozit“ (blok je odloží jako první krok), nebo je předem odlož příkazem bash ${PLUGIN}/scripts/zbytek-rezu.sh ${CWD} 0`), `detail: ${JSON.stringify(b.vysledek && b.vysledek.detail)}`)
      m.nic(/^(verify|commit|security|závěr):/, 'po neodložené várce')
      k.chyby.push(...m.chyby.map(c => `odložení, ${jmeno}: ${c}`))
    }

    // Obnova od fáze dluh (cache = průchod výše): sběr, oprava, doplnění i odložení z cache; várka se pak jednou zopakuje živě.
    const obnova = await spust({ blok: 'blok-kolecko', args: argsKolecko({ obnova: { od_faze: 'dluh', znacka: 'Z253' } }), odpoved: zakladni() }, { cache: volani })
    const o = kontrola(obnova.volani)
    o.navrat(obnova.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true })
    o.ok(obnova.vysledek && !('zastavena_varka' in obnova.vysledek), 'hotové kolečko bez zastavena_varka')
    const dluhove = obnova.volani.filter(x => /^(dluh:kolečko$|fix:kolečko:dluh|odložení:|verify:kolečko:dluh|commit:kolečko:dluh)/.test(x.label))
    o.rovno(dluhove.map(x => `${x.label}${x.z_cache ? ' (cache)' : ''}`), ['dluh:kolečko (cache)', 'fix:kolečko:dluh:1 (cache)', 'fix:kolečko:dluh:1:test (cache)', 'odložení:kolečko:dluh (cache)', 'fix:kolečko:dluh:1', 'verify:kolečko:dluh:1', 'commit:kolečko:dluh'], 'obnova: první průchod z cache, opakování živě')
    const druha = obnova.volani.filter(x => x.label === 'fix:kolečko:dluh:1')[1]
    o.obsahuje(druha, `Várka se po zastavení opakuje: její dřívější opravy neprošly kontrolou a pracovní strom je nenese; leží v patchi ${PATCH} a opravu své položky z něj smíš převzít (git apply --include=<soubor> <patch>). Každou opravu ověř znovu proti položce.`, 'věta o opakování s patchem')
    o.obsahuje(druha, 'Obnova běhu (Z253)', 'značka obnovy v opakované opravě'); o.obsahuje(druha, 'Každá oprava jde ven s testem', 'pravidlo testu v opakování')
    o.ok(obnova.logy.some(l => l === `dluh: várka zastavená na kontrole se při obnově od fáze dluh jednou opakuje, opravy přerušeného průchodu jsou v ${PATCH}`), `log opakování: ${obnova.logy.filter(l => /opakuje/.test(l)).join(' | ')}`)
    o.obsahuje(o.jeden('závěr:kolečko'), `VYŘEŠENO <dnešní datum>: kolečko (hledej je podle textu): ${JSON.stringify([P1, P2])}`, 'po obnově obě položky opravené')
    k.chyby.push(...o.chyby.map(c => `obnova od dluhu: ${c}`))

    // Opakování neprojde ani napodruhé: druhé odložení běží živě se značkou obnovy, třetí průchod várky se nekoná.
    const znovu = await spust({ blok: 'blok-kolecko', args: argsKolecko({ obnova: { od_faze: 'dluh', znacka: 'Z253b' } }), odpoved: zakladni(BEZ_TESTU) }, { cache: volani })
    const z = kontrola(znovu.volani)
    z.navrat(znovu.vysledek, { ...SELHALO, zastavena_varka: { varka: 'dluh', patch: PATCH, ve_stromu: false, soubory: ['apps/a.ts', 'apps/a.test.ts'] } })
    z.pocet(/^fix:kolečko:dluh:1$/, 2, 'první průchod a jedno opakování'); z.pocet(/^odložení:kolečko:dluh$/, 2, 'odložení po každém průchodu')
    const od2 = znovu.volani.filter(x => x.label === 'odložení:kolečko:dluh')[1]
    z.ok(od2 && !od2.z_cache && od2.prompt.includes('Obnova běhu (Z253b)'), 'druhé odložení živě se značkou obnovy'); z.nic(/^(verify|commit):kolečko:dluh/, 'brána a commit')
    k.chyby.push(...z.chyby.map(c => `opakování neprošlo: ${c}`))

    // Neúspěšné odložení z přerušeného běhu se při obnově zkusí znovu živě; když projde, várka se zopakuje.
    const neodlozeno = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: (l, p, o, st) => l === 'odložení:kolečko:dluh' ? odlozeno({ ok: false, patch: '', soubory: [], duvod: 'chyba' }) : zakladni()(l, p, o, st) })
    const poUklidu = await spust({ blok: 'blok-kolecko', args: argsKolecko({ obnova: { od_faze: 'dluh', znacka: 'Z253c' } }), odpoved: (l, p, o, st) => l === 'odložení:kolečko:dluh' ? odlozeno({ patch: '', soubory: [] }) : zakladni()(l, p, o, st) }, { cache: neodlozeno.volani })
    const u = kontrola(poUklidu.volani)
    u.navrat(poUklidu.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true })
    const odl = poUklidu.volani.filter(x => x.label === 'odložení:kolečko:dluh')
    u.ok(odl.length === 2 && odl[0].z_cache && !odl[1].z_cache && odl[1].prompt.includes('Obnova běhu (Z253c)'), `odložení z cache a znovu živě: ${odl.map(x => x.z_cache).join(', ')}`)
    u.obsahuje(poUklidu.volani.filter(x => x.label === 'fix:kolečko:dluh:1')[1], 'pracovní strom je nenese. Každou opravu ověř znovu proti položce.', 'opakování bez patche')
    k.chyby.push(...u.chyby.map(c => `obnova po neodložené várce: ${c}`))

    // Obnova s od_faze „dluh:odlozit“ (z obnova_od po neodložené várce): fáze Dluh začíná odložením zbytků, živě a se značkou
    // obnovy, dřív než cokoli změří nebo commitne; várka pak běží znovu od sběru. Když odložení neprojde, fáze nepokračuje.
    const sOdlozenim = await spust({ blok: 'blok-kolecko', args: argsKolecko({ obnova: { od_faze: 'dluh:odlozit', znacka: 'Z253e' } }), odpoved: (l, p, o, st) => l === 'odložení:kolečko:zbytky' ? odlozeno() : l === 'fix:kolečko:dluh:1' ? oprava({ opraveno: 2, opravene_ids: ['D1', 'D2'], testy: testyDluhu(['D1', 'D2']), zmenena_mista: ['apps/a.ts'] }) : sber(l) }, { cache: neodlozeno.volani })
    const so = kontrola(sOdlozenim.volani)
    so.navrat(sOdlozenim.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true })
    const dl = sOdlozenim.volani.filter(x => /^(dluh:kolečko|fix:kolečko:dluh|odložení:|verify:kolečko:dluh|commit:kolečko:dluh)/.test(x.label)).map(x => `${x.label}${x.z_cache ? ' (cache)' : ''}`)
    so.rovno(dl, ['odložení:kolečko:zbytky', 'dluh:kolečko:čitelnost', 'dluh:kolečko', 'fix:kolečko:dluh:1', 'verify:kolečko:dluh:1', 'commit:kolečko:dluh', 'dluh:kolečko:2'], 'obnova dluh:odlozit: odložení první, fáze pak živě od sběru')
    const oz = so.jeden('odložení:kolečko:zbytky')
    so.obsahuje(oz, `bash ${PLUGIN}/scripts/zbytek-rezu.sh ${CWD} 0`, 'příkaz odložení'); so.obsahuje(oz, 'Obnova běhu (Z253e)', 'značka obnovy v odložení zbytků')
    k.chyby.push(...so.chyby.map(c => `obnova dluh:odlozit: ${c}`))
    const porad = await spust({ blok: 'blok-kolecko', args: argsKolecko({ obnova: { od_faze: 'dluh:odlozit', znacka: 'Z253f' } }), odpoved: l => l === 'odložení:kolečko:zbytky' ? odlozeno({ ok: false, patch: '', soubory: [], duvod: 'strom se nepodařilo vrátit' }) : sber(l) }, { cache: neodlozeno.volani })
    k.navrat(porad.vysledek, { ok: true, vysledek: 'selhalo', faze: 'dluh', obnova_od: 'dluh:odlozit' })
    k.rovno(porad.volani.filter(x => !x.z_cache).map(x => x.label), ['odložení:kolečko:zbytky'], 'obnova dluh:odlozit, odložení neprošlo: nic dalšího neběží')
    const cizi = await spust({ blok: 'blok-kolecko', args: argsKolecko({ obnova: { od_faze: 'deploy:odlozit', znacka: 'Z' } }), odpoved: () => null })
    k.ok(cizi.vysledek && cizi.vysledek.ok === false && /neznámý doplněk „deploy:odlozit“/.test(S(cizi.vysledek.duvod)) && !cizi.volani.length, `neznámý doplněk od_faze: ${JSON.stringify(cizi.vysledek)}`)

    // Obnova od dřívější fáze várku neopakuje: zastavení při ní je první průchod, ne návrat z cache.
    const odThermo = await spust({ blok: 'blok-kolecko', args: argsKolecko({ obnova: { od_faze: 'thermo', znacka: 'Z253d' } }), odpoved: zakladni() })
    k.ok(odThermo.vysledek && odThermo.vysledek.vysledek === 'selhalo' && odThermo.volani.filter(x => x.label === 'fix:kolečko:dluh:1').length === 1, 'obnova od thermo: várka se neopakuje')
    return k.chyby
  },
}
