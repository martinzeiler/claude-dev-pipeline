// 382 · PRD · projekt se zkušebním slotem (1.15.0, spec B): dokumenty řezu a nové spory jdou do gitignorované docs/.vyhled/, aby PRD dalšího
// řezu mohlo vznikat souběžně se stavbou, jejíž nasazení chce čistý strom. Konečné cesty dokladů (rez-NN-doklad-pred.md, rez-NN-pred.md),
// stránka pastí a dosavadní spory zůstávají v docs/. Totéž platí s polem kontrola bez slotu: doklad kontroly patří hashi stromu včetně docs/.
// Zapracování PRD, které stavba už přesunula, píše do docs/, odkud ho čte obnova stavby. Bez obou polí složku nezmiňuje žádné zadání.
import { argsPrd, kontrola, stub, SLOT, CWD, PLUGIN } from '../stuby.mjs'
import { spust } from '../harness.mjs'
import { CASTI3 } from './17-prd-tri-casti.mjs'

const bezCest = CASTI3.map(({ prd_path, ...c }) => c)
const odpoved = l => /^prd-část:/.test(l) ? stub(l, { prd_path: `${CWD}/docs/.vyhled/prd/rez-05-cast-${l.slice(-2)}.md` }) : l === 'prd:řez 05' ? stub(l, { kriteria: 14, casti: bezCest, odhad_radku: 3500, kontrakt_potreba: true, prd_path: `${CWD}/docs/.vyhled/prd/rez-05-sucho.md`, e2e_path: `${CWD}/docs/.vyhled/e2e/rez-05.md` }) : null

export default {
  nazev: 'PRD se slotem píše do docs/.vyhled/',
  blok: 'blok-prd',
  args: argsPrd({ slot: SLOT }),
  odpoved,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, rez: '05' })
    const ar = k.jeden('prd:řez 05')
    k.obsahuje(ar, 'Soubory: docs/.vyhled/prd/rez-05-<slug>.md a docs/.vyhled/e2e/rez-05.md', 'cesty architekta')
    k.obsahuje(ar, 'zapiš do docs/.vyhled/vize-spory.md', 'nové spory do složky')
    k.obsahuje(ar, `${CWD}/docs/vize-spory.md čti jen záznamy`, 'dosavadní spory z docs/')
    k.obsahuje(ar, 'Doklad jde vždy do docs/e2e/rez-05-doklad-pred.md', 'konečná cesta dokladu')
    for (const a of k.pocet(/^prd-část:řez 05:K\d$/, 3, 'autoři částí')) k.ok(/docs\/\.vyhled\/prd\/rez-05-cast-K\d\.md/.test(a.prompt), `${a.label}: cesta části ve složce`)
    k.rovno(v && v.stavba && v.stavba.casti.map(c => c.prd_path), ['K1', 'K2', 'K3'].map(id => `${CWD}/docs/.vyhled/prd/rez-05-cast-${id}.md`), 'cesty částí pro stavbu')
    const bez = await spust({ blok: 'blok-prd', args: argsPrd(), odpoved: l => l === 'prd:řez 05' ? stub(l, { kriteria: 14, casti: bezCest, odhad_radku: 3500 }) : null })
    for (const x of bez.volani) k.neobsahuje(x, '.vyhled', `bez slotu, ${x.label}: složka výhledu`)
    const kontr = await spust({ blok: 'blok-prd', args: argsPrd({ kontrola: 'node provoz/nasad.mjs kontrola' }), odpoved })
    const ka = kontr.volani.find(x => x.label === 'prd:řez 05')
    k.obsahuje(ka, 'Soubory: docs/.vyhled/prd/rez-05-<slug>.md', 'pole kontrola bez slotu: složka'); k.obsahuje(ka, 'do sledovaných souborů nepiš', 'pole kontrola bez slotu: rámec'); k.neobsahuje(ka, 'zkušební slot', 'pole kontrola bez slotu: věta o slotu')
    // Ze souboru args: pole kontrola schéma načítacího agenta zná, jinak by blok složku nepoznal.
    const VOLANI = { cwd: CWD, plugin_root: PLUGIN, rez: 5, args_file: 'docs/.prd-05.json' }, data = argsPrd({ rez: '05', kontrola: 'node provoz/nasad.mjs kontrola' })
    const zeSouboru = await spust({ blok: 'blok-prd', args: VOLANI, odpoved: (l, p, o) => l === 'args:řez 05' ? { ...Object.fromEntries(Object.entries(data).filter(([x]) => x in o.schema.properties)), _pole: Object.keys(data).sort() } : odpoved(l) })
    k.obsahuje(zeSouboru.volani.find(x => x.label === 'prd:řez 05'), 'Soubory: docs/.vyhled/prd/', 'pole kontrola ze souboru args')
    for (const [slozka, ano] of [['docs', false], ['docs/.vyhled', true]]) {
      const prd_path = `${CWD}/${slozka}/prd/rez-05-sucho.md`
      const z = await spust({ blok: 'blok-prd', args: argsPrd({ slot: SLOT, rezim: 'zapracovani', prd_path, nalezy: ['AK3 je vadné'], puvodni: { stavba: { prd_path, casti: [] } } }), odpoved: () => null })
      const f = z.volani.find(x => x.label === 'prd-fix:řez 05')
      k.obsahuje(f, `E2E: ${CWD}/${slozka}/e2e/rez-05.md`, `zapracování v ${slozka}: scénáře`)
      k.ok(!!f && f.prompt.includes('.vyhled') === ano && f.prompt.includes('do sledovaných souborů nepiš') === ano, `zapracování v ${slozka}: rámec`)
    }
    return k.chyby
  },
}
