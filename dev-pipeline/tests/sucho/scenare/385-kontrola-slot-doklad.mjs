// 385 · stavba · pole kontrola, slot a doklad před migrací: doklad vzniká až po bráně, commitnutý před nasazením by změnil strom, kterému patří
// doklad celé kontroly. Agent dokladu ho proto píše rovnou do gitignorované složky a nasazení ho na místo přesune až s commitem zápisu;
// totéž platí pro soubory kroků před nasazením. Bez pole kontrola zadání jako dřív.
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
    k.obsahuje(d, 'leží v gitignorované docs/.vyhled/e2e/rez-05-doklad-pred.md a po celé nasazení tam zůstane', 'doklad stranou')
    k.obsahuje(d, 'i neúspěšném, ho přesuň do docs/e2e/rez-05-doklad-pred.md a commitni se zápisem nasazení', 'návrat dokladu')
    k.obsahuje(d, 'Soubor, který krok před nasazením zapisuje do docs/ (snímek, měření), ulož do gitignorované docs/.vyhled/e2e/', 'soubory kroků stranou')
    k.neobsahuje(d, 'před nasazením s ostatními dokumenty běhu', 'commit dokladu před nasazením')
    // Přerušené nasazení nechá doklad ve složce: ví o ní nasazení, doklad i stav obnovy a nikdo ho nepřepíše novým.
    const VETA = 'Leží-li doklad jen v docs/.vyhled/e2e/rez-05-doklad-pred.md (odložilo ho přerušené nasazení), platí stejně'
    k.obsahuje(d, VETA, 'odložený doklad platí'); k.obsahuje(d, 'přesuň ho tam mv -n; leží-li tam už jiný soubor', 'odložení nepřepisuje')
    const dk = k.jeden('doklad:řez 05')
    k.obsahuje(dk, `Existuje-li docs/.vyhled/e2e/rez-05-doklad-pred.md nebo ${CWD}/docs/e2e/rez-05-doklad-pred.md (i s příponou -p<číslo>) a nese každý předepsaný bod, jmenuje v hlavičce držený slot a je pozdější než čas v ${CWD}/docs/.dalkove/slot-obnoven (poslední obnova databáze slotu, když soubor existuje), je z přerušeného běhu a zachycuje stav před prvním zápisem: nový doklad nepořizuj`, 'doklad místo nového')
    k.obsahuje(dk, `do ${CWD}/docs/.vyhled/e2e/rez-05-doklad-pred.md: čas, revize`, 'doklad se píše rovnou stranou')
    k.obsahuje(dk, 'existující doklad, který tomu neodpovídá, nepřepisuj', 'starší doklad na místě'); k.obsahuje(dk, 'když kterýkoli předepsaný bod selže, nezapisuj nic', 'neúplný doklad nevznikne')
    // Uzavření bere i commit zápisu nasazení: doklad v commitu řezu být nemůže.
    k.obsahuje(k.jeden('uzavření:řez 05'), 'nebo v pozdějším commitu jeho dokumentů (zápis nasazení nese doklad před nasazením', 'uzavření a commit zápisu')
    const stranou = await spust({ blok: 'blok-stavby', args: argsStavby({ kontrola: PRIKAZ, slot: SLOT, doklad_pred: true }), odpoved: l => l === 'doklad:řez 05' ? { ok: true, path: `${CWD}/docs/.vyhled/e2e/rez-05-doklad-pred.md`, souhrn: 'x' } : null })
    k.obsahuje(stranou.volani.find(x => x.label === 'deploy:řez 05:1'), `migraci aplikuj jen když existuje ${CWD}/docs/e2e/rez-05-doklad-pred.md`, 'z výhledové cesty kanonická')
    k.ok(/docs\/e2e\/rez-05-doklad-pred\.md$/.test(stranou.vysledek.doklad_pred || ''), `doklad v návratu: ${stranou.vysledek.doklad_pred}`)
    // Převzatý doklad z přerušeného běhu nese starší commit: nasazení dostane jeho hash, ne tvrzení, že vznikl nad dnešním commitem.
    const STARY = 'a1b2c3d4e5f60718293a4b5c6d7e8f9012345678'
    const prevzaty = await spust({ blok: 'blok-stavby', args: argsStavby({ kontrola: PRIKAZ, slot: SLOT, doklad_pred: true }), odpoved: l => l === 'doklad:řez 05' ? { ok: true, path: `${CWD}/docs/e2e/rez-05-doklad-pred.md`, commit: STARY, souhrn: 'x' } : null })
    const dp = prevzaty.volani.find(x => x.label === 'deploy:řez 05:1')
    k.obsahuje(dp, `Doklad vznikl dřív nad commitem řezu ${STARY} a zachycuje stav před prvním zápisem: platí dál`, 'převzatý doklad'); k.neobsahuje(dp, 'vznikl před dokladem, který nese jeho hash', 'převzatý doklad: cizí hash')
    // Agent commit nevrátil: zadání netvrdí, že doklad nese dnešní hash.
    const bezHashe = await spust({ blok: 'blok-stavby', args: argsStavby({ kontrola: PRIKAZ, slot: SLOT, doklad_pred: true }), odpoved: l => l === 'doklad:řez 05' ? { ok: true, path: `${CWD}/docs/e2e/rez-05-doklad-pred.md`, commit: '', souhrn: 'x' } : null })
    const dh = bezHashe.volani.find(x => x.label === 'deploy:řez 05:1')
    k.neobsahuje(dh, 'vznikl před dokladem, který nese jeho hash', 'doklad bez commitu'); k.obsahuje(dh, 'zachycuje stav před prvním zápisem: platí dál', 'doklad bez commitu platí')
    k.obsahuje(d, 'vznikl před dokladem, který nese jeho hash', 'nový doklad'); k.neobsahuje(d, 'Doklad vznikl dřív', 'nový doklad: věta o převzatém')
    const dva = await spust({ blok: 'blok-stavby', args: argsStavby({ kontrola: PRIKAZ, slot: SLOT, doklad_pred: true }), odpoved: l => l === 'deploy:řez 05:1' ? { stav: 'failed', commit: '', duvod: 'agent skončil uprostřed', prikazy: [], kroky_po_nasazeni: [], health: '' } : null })
    const druhy = dva.volani.filter(x => /^deploy:řez 05/.test(x.label) && !/commit řezu před dokladem/.test(x.prompt)).slice(-1)[0]
    k.ok(druhy && druhy.label !== 'deploy:řez 05:1', `druhé nasazení: ${dva.volani.map(x => x.label).join(', ')}`)
    k.obsahuje(druhy, VETA, 'pokus 2 o odloženém dokladu')
    const ob = await spust({ blok: 'blok-stavby', args: argsStavby({ casti: casti([['K1'], ['K2']]), kontrakt_potreba: true, kontrola: PRIKAZ, slot: SLOT, doklad_pred: true, obnova: { od_faze: 'deploy', znacka: 'Z385', pokus: 1 } }),
      odpoved: l => l === 'obnova-stav:řez 05' ? { commit_rezu: '', head_shodny: false, nasazeni_dolozeno: false, provedene_kroky: [], brana_nad_head: false, strom_cisty: false, doklad_pred: `${CWD}/docs/.vyhled/e2e/rez-05-doklad-pred.md` } : null })
    const o = ob.volani.find(x => x.label === 'obnova-stav:řez 05')
    k.obsahuje(o, `nebo k jeho odložené kopii ${CWD}/docs/.vyhled/e2e/rez-05-doklad-pred.md`, 'stav obnovy hledá obě místa')
    k.obsahuje(o, `prázdné, když je starší než čas v ${CWD}/docs/.dalkove/slot-obnoven, nebo když jeho hlavička jmenuje jiný slot`, 'stav obnovy: doklad jiné databáze')
    k.ok(!ob.volani.some(x => /^doklad:/.test(x.label)), 'po obnově nový doklad')
    const on = ob.volani.find(x => x.label === 'deploy:řez 05:1')
    k.obsahuje(on, `migraci aplikuj jen když existuje ${CWD}/docs/e2e/rez-05-doklad-pred.md`, 'po obnově kanonická cesta'); k.obsahuje(on, VETA, 'po obnově odložený doklad')
    k.obsahuje(d, `migraci aplikuj jen když existuje ${CWD}/docs/e2e/rez-05-doklad-pred.md`, 'pokyn k migraci')
    const bez = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT, doklad_pred: true }), odpoved: () => null })
    const b = bez.volani.find(x => x.label === 'deploy:řez 05:1')
    k.obsahuje(b, 'doklad (jen docs/) commitni před nasazením s ostatními dokumenty běhu. ', 'bez pole kontrola'); k.neobsahuje(b, '.vyhled', 'bez pole kontrola: složka')
    k.obsahuje(bez.volani.find(x => x.label === 'doklad:řez 05'), `Jinak zapiš do ${CWD}/docs/e2e/rez-05-doklad-pred.md`, 'bez pole kontrola: doklad na místo')
    const bezSlotu = await spust({ blok: 'blok-stavby', args: argsStavby({ kontrola: PRIKAZ, doklad_pred: true }), odpoved: () => null })
    k.obsahuje(bezSlotu.volani.find(x => x.label === 'deploy:řez 05:1'), 'doklad (jen docs/) commitni se zápisem nasazení. ', 'bez slotu')
    return k.chyby
  },
}
