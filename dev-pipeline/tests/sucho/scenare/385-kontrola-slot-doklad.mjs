// 385 · stavba · pole kontrola, slot a doklad před migrací: doklad vzniká až po bráně, commitnutý před nasazením by změnil strom, kterému patří
// doklad celé kontroly. Nasazení ho proto odloží do gitignorované složky a commitne se zápisem nasazení. Bez pole kontrola zadání jako dřív.
import { argsStavby, casti, kontrola, SLOT, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const PRIKAZ = 'node provoz/nasad.mjs kontrola'
export default {
  nazev: 'pole kontrola: doklad před migrací nemění strom mezi bránou a nasazením',
  blok: 'blok-stavby',
  args: argsStavby({ kontrola: PRIKAZ, slot: SLOT, doklad_pred: true }),
  odpoved: () => null,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo' })
    const d = k.jeden('deploy:řez 05:1')
    k.obsahuje(d, 'přesuň ho do gitignorované docs/.vyhled/e2e/rez-05-doklad-pred.md', 'doklad stranou')
    k.obsahuje(d, 'i neúspěšném, ho vrať do docs/e2e/rez-05-doklad-pred.md a commitni se zápisem nasazení', 'návrat dokladu')
    k.neobsahuje(d, 'před nasazením s ostatními dokumenty běhu', 'commit dokladu před nasazením')
    // Přerušené nasazení nechá doklad ve složce: ví o ní nasazení, doklad i stav obnovy a nikdo ho nepřepíše novým.
    const VETA = 'Leží-li doklad jen v docs/.vyhled/e2e/rez-05-doklad-pred.md (odložilo ho přerušené nasazení), platí stejně'
    k.obsahuje(d, VETA, 'odložený doklad platí'); k.obsahuje(d, '(mv -n; leží-li tam už jiný soubor', 'odložení nepřepisuje')
    k.obsahuje(k.jeden('doklad:řez 05'), 'Existuje-li docs/.vyhled/e2e/rez-05-doklad-pred.md, odložilo ho přerušené nasazení a je to stav před prvním zápisem: nový doklad nepořizuj', 'doklad místo nového')
    const dva = await spust({ blok: 'blok-stavby', args: argsStavby({ kontrola: PRIKAZ, slot: SLOT, doklad_pred: true }), odpoved: l => l === 'deploy:řez 05:1' ? { stav: 'failed', commit: '', duvod: 'agent skončil uprostřed', prikazy: [], kroky_po_nasazeni: [], health: '' } : null })
    const druhy = dva.volani.filter(x => /^deploy:řez 05/.test(x.label) && !/commit řezu před dokladem/.test(x.prompt)).slice(-1)[0]
    k.ok(druhy && druhy.label !== 'deploy:řez 05:1', `druhé nasazení: ${dva.volani.map(x => x.label).join(', ')}`)
    k.obsahuje(druhy, VETA, 'pokus 2 o odloženém dokladu')
    const ob = await spust({ blok: 'blok-stavby', args: argsStavby({ casti: casti([['K1'], ['K2']]), kontrakt_potreba: true, kontrola: PRIKAZ, slot: SLOT, doklad_pred: true, obnova: { od_faze: 'deploy', znacka: 'Z385', pokus: 1 } }),
      odpoved: l => l === 'obnova-stav:řez 05' ? { commit_rezu: '', head_shodny: false, nasazeni_dolozeno: false, provedene_kroky: [], brana_nad_head: false, strom_cisty: false, doklad_pred: `${CWD}/docs/.vyhled/e2e/rez-05-doklad-pred.md` } : null })
    const o = ob.volani.find(x => x.label === 'obnova-stav:řez 05')
    k.obsahuje(o, `nebo k jeho odložené kopii ${CWD}/docs/.vyhled/e2e/rez-05-doklad-pred.md`, 'stav obnovy hledá obě místa')
    k.ok(!ob.volani.some(x => /^doklad:/.test(x.label)), 'po obnově nový doklad')
    const on = ob.volani.find(x => x.label === 'deploy:řez 05:1')
    k.obsahuje(on, `migraci aplikuj jen když existuje ${CWD}/docs/e2e/rez-05-doklad-pred.md`, 'po obnově kanonická cesta'); k.obsahuje(on, VETA, 'po obnově odložený doklad')
    k.obsahuje(d, `migraci aplikuj jen když existuje ${CWD}/docs/e2e/rez-05-doklad-pred.md`, 'pokyn k migraci')
    const bez = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT, doklad_pred: true }), odpoved: () => null })
    const b = bez.volani.find(x => x.label === 'deploy:řez 05:1')
    k.obsahuje(b, 'doklad (jen docs/) commitni před nasazením s ostatními dokumenty běhu. ', 'bez pole kontrola'); k.neobsahuje(b, '.vyhled', 'bez pole kontrola: složka')
    const bezSlotu = await spust({ blok: 'blok-stavby', args: argsStavby({ kontrola: PRIKAZ, doklad_pred: true }), odpoved: () => null })
    k.obsahuje(bezSlotu.volani.find(x => x.label === 'deploy:řez 05:1'), 'doklad (jen docs/) commitni se zápisem nasazení. ', 'bez slotu')
    return k.chyby
  },
}
