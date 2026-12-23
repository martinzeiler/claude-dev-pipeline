// 391 · kolečko · ověření srovnané hotové vize (args-bloku.py kolecko --srovnani): pole srovnani {commit, soubory, rezy}. Běží jeden reviewer
// jen nad společnými soubory, brána, nasazení a E2E dotčených řezů; thermo, dluh ani bezpečnostní čtení větve ne. Výstupy mají vlastní
// jména (docs/e2e/srovnani.md, docs/.dalkove/vysledek-srovnani.json), finální kolečko nepřepíšou. Bez společných souborů se review
// vynechá, bez dotčených řezů i E2E; nasazení proběhne vždy. Vadný tvar pole je chyba vstupu. Finální kolečko, kterému větev bez hlavní
// větve odmítl slot, zastaví s fází srovnat-main a obnovou od deploye. Sloučení s rozborem nese skupiny místo souborů: na skupinu jeden
// reviewer s jejími soubory a cestou k rozboru, nad osm skupin se sousední slučují a žádný soubor nevypadne.
import { argsKolecko, kontrola, hash, deploySeSlotem, SLOT, SLOT_JMENO, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const C = hash('merge srovnání 391'), SOUBORY = ['apps/api/src/index.ts', 'apps/web/src/lib/filtry.ts']
const DUVOD = 'srovnat-main: větev nemá commit 0e6c3dcc1a2b hlavní větve, mezitím se povýšil jiný běh; nasazení čeká na srovnání'
const VYSLEDEK = 'docs/.dalkove/vysledek-srovnani.json'
const nasad = l => /^deploy:kolečko:\d$/.test(l) ? deploySeSlotem(l) : l === 'závěr:kolečko' ? { ok: true, review_passed: true, chybejici_commity: [], vysledek_soubor: VYSLEDEK } : null
const spustS = (srovnani, extra = {}, odpoved = nasad) => spust({ blok: 'blok-kolecko', args: argsKolecko({ slot: SLOT, srovnani, ...extra }), odpoved })
const labely = b => b.volani.map(x => x.label)

export default {
  nazev: 'ověření srovnání: review společných souborů, brána, nasazení, E2E dotčených řezů',
  blok: 'blok-kolecko',
  args: argsKolecko({ slot: SLOT, srovnani: { commit: C, soubory: SOUBORY, rezy: ['02', 'kolecko'] } }),
  odpoved: nasad,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', slot: SLOT_JMENO, vysledek_soubor: VYSLEDEK })
    k.nic(/^(thermo|dluh|security|čočka|bezpečnost|oblasti)/, 'jen rozsah sloučení')
    const r = k.jeden('review:kolečko:1')
    for (const t of [`code-review sloučení ${C}`, ...SOUBORY, `git merge-base ${C}^1 ${C}^2`]) k.obsahuje(r, t)
    k.pocet(/^verify:kolečko/, 1, 'brána nad sloučeným stromem')
    k.jeden('deploy:kolečko:1')
    const s = k.jeden('e2e-scénáře:kolečko')
    for (const t of [`${CWD}/docs/e2e/srovnani.md`, 'docs/e2e/rez-02.md', 'docs/e2e/kolecko.md', 'převezmi kritéria']) k.obsahuje(s, t)
    k.obsahuje(k.jeden('e2e:kolečko:1'), `${CWD}/docs/e2e/srovnani.md`)
    k.ok(/agent-browser --session \S+-kol`/.test(k.jeden('e2e:kolečko:1').prompt), 'vlastní okno prohlížeče kolečka')
    k.obsahuje(k.jeden('závěr:kolečko'), VYSLEDEK)
    k.obsahuje(k.jeden('závěr:kolečko'), `{"overeno":"${C}"`)
    for (const x of volani) k.ok(!/docs\/\.vysledek-kolecko\.json|docs\/reviews\/kolecko-/.test(x.prompt + JSON.stringify(x.schema || {})), `${x.label}: zadání míří na soubory finálního kolečka`)

    const bezSouboru = await spustS({ commit: C, soubory: [], rezy: ['02'] })
    k.navrat(bezSouboru.vysledek, { ok: true, vysledek: 'hotovo' })
    k.ok(!labely(bezSouboru).some(l => /^review/.test(l)) && ['deploy:kolečko:1', 'e2e:kolečko:1'].every(l => labely(bezSouboru).includes(l)), `bez společných souborů: ${labely(bezSouboru).join(', ')}`)
    const ROZBOR = 'docs/.dalkove/srovnani-rozbor-0e6c3dcc.json', skupina = i => ({ nazev: `skupina ${i}`, soubory: [`src/s${i}/a.ts`, `src/s${i}/b.ts`] })
    const poSkupinach = await spustS({ commit: C, skupiny: [1, 2].map(skupina), rozbor: ROZBOR, rezy: [] })
    k.navrat(poSkupinach.vysledek, { ok: true, vysledek: 'hotovo' })
    const rs = poSkupinach.volani.filter(x => /^review:/.test(x.label))
    k.ok(rs.map(x => x.label).join() === 'review:kolečko:1:1,review:kolečko:1:2', `review po skupinách: ${rs.map(x => x.label).join()}`)
    rs.forEach((x, i) => {
      for (const t of [`code-review sloučení ${C}, skupina ${i + 1} z 2`, ...skupina(i + 1).soubory, ROZBOR, `srovnani-code-review-skupina-${i + 1}.md`]) k.obsahuje(x, t)
      k.ok(!x.prompt.includes(`src/s${2 - i}/`), `${x.label}: nese soubory jiné skupiny`)
    })
    k.ok(!r.prompt.includes('rozbor') && !/skupina \d/.test(r.prompt), 'sloučení bez rozboru o skupinách nemluví')
    const deset = await spustS({ commit: C, skupiny: Array.from({ length: 10 }, (_, i) => skupina(i + 1)), rozbor: ROZBOR, rezy: [] })
    const rd = deset.volani.filter(x => /^review:/.test(x.label))
    k.ok(rd.length === 8 && Array.from({ length: 10 }, (_, i) => skupina(i + 1)).every(s => s.soubory.every(c => rd.filter(x => x.prompt.includes(c)).length === 1)), `deset skupin: ${rd.length} reviewerů, každý soubor jednou`)
    const nic = await spustS({ commit: C, soubory: [], rezy: [] })
    k.navrat(nic.vysledek, { ok: true, vysledek: 'hotovo', e2e: { vysledek: 'nevztahuje-se' } })
    k.ok(labely(nic).includes('deploy:kolečko:1') && !labely(nic).some(l => /^e2e/.test(l)), `bez společných souborů a řezů jen nasazení: ${labely(nic).join(', ')}`)

    for (const [jmeno, sr, extra] of [['krátký hash', { commit: 'abc1234', soubory: [], rezy: [] }, {}], ['s faze', { commit: C, soubory: [], rezy: [] }, { faze: ['bezpecnost'] }]]) {
      const b = await spustS(sr, extra)
      k.ok(b.vysledek && b.vysledek.ok === false && /srovnani/.test(b.vysledek.duvod || '') && !b.volani.length, `${jmeno}: ${JSON.stringify(b.vysledek)}`)
    }

    const f = await spust({ blok: 'blok-kolecko', args: argsKolecko({ slot: SLOT }), odpoved: l => l === 'deploy:kolečko:1' ? deploySeSlotem(l, { stav: 'srovnat-main', duvod: DUVOD }) : null })
    k.navrat(f.vysledek, { ok: true, vysledek: 'zastaveno', faze: 'srovnat-main', detail: DUVOD, obnova_od: 'deploy', slot: SLOT_JMENO })
    k.ok(!f.volani.some(x => /^(e2e|závěr)/.test(x.label)), 'po srovnat-main se neměří ani neuzavírá')
    const konec = await spust({ blok: 'blok-kolecko', args: argsKolecko({ slot: SLOT }), odpoved: nasad })
    k.ok(!/overeno/.test(konec.volani.find(x => x.label === 'závěr:kolečko').prompt), 'finální kolečko srovnání za ověřené nevydává')
    k.ok(f.volani.some(x => x.label === 'deploy:kolečko:1' && /slot vezmi \S+ --nasazeni/.test(x.prompt) && /[Pp]ři kódu 5/.test(x.prompt)), 'nasazení kolečka zná kód 5')
    return k.chyby
  },
}
