// 271 · kolečko · 1.13.0 (review B1): zastavená várka není první várkou fáze. Várka čitelnosti projde a commitne se, obecná várka
// zůstane bez testu (spec B3) nebo s neodstraněným blokujícím nálezem review várky (spec B2, údržba). Při obnově od fáze dluh běží
// brána a commit dřívější várky živě a commit bere „změny pracovního stromu, které v dřívějších commitech nejsou“: neprověřené opravy
// zastavené várky by vzal s sebou. Blok je proto odkládá stranou hned při zastavení, dřív než vrátí selhalo; obnova pak zastavenou
// várku provede znovu od sběru nad čistým stromem a její opravy projdou doplněním testu i review, než dojdou ke commitu.
// V údržbě s pokynem orchestrátora (změněný rámec, celá fáze Dluh živě) review várky čitelnosti nad cizími opravami neběží.
import { argsKolecko, kontrola, oprava, testyDluhu, CWD, PLUGIN, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const C1 = '[řez 03 · E2E] [oprava] čitelnost: Přehled: zkratka bez vysvětlení CIT-271-1'
const P1 = '[řez 03 · api] [oprava] apps/a.ts: chybí validace vstupu DLUH-271-2'
const PATCH = 'docs/e2e/rez-00-zbytek.patch'
const REPORT = `${CWD}/docs/reviews/kolecko-code-review-varka-dluh.md`
const sbery = l => {
  if (l === 'dluh:kolečko:čitelnost') return { celkem: 1, balicky: [{ soubory: ['apps/web/p.tsx'], polozky: [{ id: 'D1', text: C1, radek: 5 }] }] }
  if (l === 'dluh:kolečko') return { celkem: 1, balicky: [{ soubory: ['apps/a.ts'], polozky: [{ id: 'D2', text: P1, radek: 8 }] }] }
  if (l === 'odložení:kolečko:dluh') return { ok: true, patch: `${CWD}/${PATCH}`, soubory: ['apps/a.ts'], ponechano: [], duvod: '' }
  return null
}
const CIT_OPRAVA = oprava({ opravene_ids: ['D1'], zmenena_mista: ['apps/web/p.tsx: popisek'] })
// Přerušený průchod: čitelnost projde, obecná várka opraví D2 bez testu a doplnění test nepřidá.
const prvni = l => {
  if (l === 'fix:kolečko:dluh čitelnost:1') return CIT_OPRAVA
  if (l === 'fix:kolečko:dluh:1') return oprava({ opravene_ids: ['D2'], testy: [], zmenena_mista: ['apps/a.ts: validuj'] })
  if (l === 'fix:kolečko:dluh:1:test') return oprava({ opraveno: 0, opravene_ids: ['D2'], testy: [], zmenena_mista: [] })
  return sbery(l)
}
const stav = v => `${v.label}${v.z_cache ? ' (cache)' : ''}`

export default {
  nazev: 'kolečko: zastavená várka není první, její opravy jdou stranou a obnova ji provede znovu',
  blok: 'blok-kolecko',
  args: argsKolecko(),
  odpoved: prvni,
  async over(v, volani) {
    const k = kontrola(volani)
    // Přerušený průchod: várka čitelnosti commitnutá, obecná várka zastavená a odložená dřív, než blok vrátí selhalo.
    k.navrat(v, { ok: true, vysledek: 'selhalo', faze: 'dluh', obnova_od: 'dluh', zastavena_varka: { varka: 'dluh', patch: PATCH, ve_stromu: false, soubory: ['apps/a.ts'] } })
    k.rovno(volani.map(x => x.label).slice(3), ['dluh:kolečko:čitelnost', 'fix:kolečko:dluh čitelnost:1', 'verify:kolečko:dluh čitelnost:1', 'commit:kolečko:dluh čitelnost', 'dluh:kolečko:čitelnost:2',
      'dluh:kolečko', 'fix:kolečko:dluh:1', 'fix:kolečko:dluh:1:test', 'odložení:kolečko:dluh'], 'přerušený průchod: commit první várky, zastavení druhé, odložení')
    const od = k.jeden('odložení:kolečko:dluh')
    k.obsahuje(od, `bash ${PLUGIN}/scripts/zbytek-rezu.sh ${CWD} 0`, 'příkaz odložení'); k.pred(k.jeden('commit:kolečko:dluh čitelnost'), od)
    k.ok(v && v.commity.length === 1, `commit jen první várky: ${JSON.stringify(v && v.commity)}`)
    k.ok(/její opravy jsou odložené v docs\/e2e\/rez-00-zbytek\.patch a strom je vrácen na poslední commit$/.test(S(v && v.detail)), `detail: ${JSON.stringify(v && v.detail)}`)

    // Obnova od fáze dluh: sběr a oprava první várky z cache, její brána a commit živě (značka obnovy). V tu chvíli už strom opravu
    // D2 nenese (odložení proběhlo v přerušeném průchodu), takže commit první várky nemá co neprověřeného vzít. Zastavená várka pak
    // běží znovu od sběru: oprava, tentokrát s testem, brána, commit.
    const obnova = await spust({ blok: 'blok-kolecko', args: argsKolecko({ obnova: { od_faze: 'dluh', znacka: 'Z271' } }), odpoved: l => {
      if (l === 'fix:kolečko:dluh čitelnost:1') return CIT_OPRAVA
      if (l === 'fix:kolečko:dluh:1') return oprava({ opravene_ids: ['D2'], testy: testyDluhu(['D2']), zmenena_mista: ['apps/a.ts: validuj', 'apps/a.test.ts'] })
      return sbery(l)
    } }, { cache: volani })
    const o = kontrola(obnova.volani)
    o.navrat(obnova.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true, dluh: { polozek: 1, opraveno: 1, odmitnuto: 0, uz_vyreseno: 0, varek: 1, citelnost: { polozek: 1, opraveno: 1, zbyva: 0 }, bez_testu: 0 } })
    o.rovno(obnova.volani.slice(3, 14).map(stav), ['dluh:kolečko:čitelnost (cache)', 'fix:kolečko:dluh čitelnost:1 (cache)', 'verify:kolečko:dluh čitelnost:1', 'commit:kolečko:dluh čitelnost', 'dluh:kolečko:čitelnost:2',
      'dluh:kolečko', 'fix:kolečko:dluh:1', 'verify:kolečko:dluh:1', 'commit:kolečko:dluh', 'dluh:kolečko:2', 'security:kolečko:čočka'], 'obnova: první várka z cache, její brána a commit živě, zastavená várka znovu od sběru')
    o.nic(/^odložení:/, 'odložení při obnově, která prošla'); o.nic(/:test$/, 'doplnění testu, když ho oprava nese')
    const cm = o.jeden('commit:kolečko:dluh čitelnost')
    o.obsahuje(cm, 'Obnova běhu (Z271)', 'commit první várky se značkou obnovy'); o.pred(cm, o.jeden('fix:kolečko:dluh:1'))
    // Oprava zastavené várky jde k commitu až po bráně své várky, se svým testem; závěr ji přeškrtne jako opravenou kolečkem.
    o.pred(o.jeden('fix:kolečko:dluh:1'), o.jeden('verify:kolečko:dluh:1')); o.pred(o.jeden('verify:kolečko:dluh:1'), o.jeden('commit:kolečko:dluh'))
    const z = o.jeden('závěr:kolečko')
    o.obsahuje(z, `VYŘEŠENO <dnešní datum>: kolečko (hledej je podle textu): ${JSON.stringify([C1, P1])}`, 'obě položky opravené kolečkem'); o.neobsahuje(z, 'už vyřešeno (ověřilo kolečko)', 'položka zastavené várky jako už vyřešená')
    k.chyby.push(...o.chyby.map(c => `obnova od dluhu: ${c}`))

    // Oprava ani při obnově test nenese: doplnění běží živě; když ho nepřidá, várka se odloží znovu a commit nedostane.
    const zase = await spust({ blok: 'blok-kolecko', args: argsKolecko({ obnova: { od_faze: 'dluh', znacka: 'Z271b' } }), odpoved: prvni }, { cache: volani })
    const zk = kontrola(zase.volani)
    zk.navrat(zase.vysledek, { ok: true, vysledek: 'selhalo', faze: 'dluh', zastavena_varka: { varka: 'dluh', patch: PATCH, ve_stromu: false, soubory: ['apps/a.ts'] } })
    zk.nic(/^(verify|commit):kolečko:dluh:?\d*$/, 'brána a commit zastavené várky'); zk.ok(zase.volani.filter(x => x.label === 'commit:kolečko:dluh čitelnost').length === 1, 'commit první várky jednou')
    k.chyby.push(...zk.chyby.map(c => `obnova, znovu bez testu: ${c}`))

    // Odložení se v přerušeném průchodu nepodařilo: opravy D2 zůstaly ve stromu a návrat nese obnova_od „dluh:odlozit“. Obnova s ním
    // začne fázi Dluh odložením zbytků, dřív než poběží brána nebo commit kterékoli várky; pak běží fáze znovu od sběru.
    const neodlozeno = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: l => l === 'odložení:kolečko:dluh' ? { ok: false, patch: '', soubory: [], duvod: 'zbytek-rezu: patch se nepodařilo ověřit' } : prvni(l) })
    k.navrat(neodlozeno.vysledek, { ok: true, vysledek: 'selhalo', faze: 'dluh', obnova_od: 'dluh:odlozit', zastavena_varka: { varka: 'dluh', patch: '', ve_stromu: true, soubory: [] } })
    const poOdlozeni = await spust({ blok: 'blok-kolecko', args: argsKolecko({ obnova: { od_faze: neodlozeno.vysledek.obnova_od, znacka: 'Z271o' } }), odpoved: l => {
      if (l === 'odložení:kolečko:zbytky') return { ok: true, patch: `${CWD}/${PATCH}`, soubory: ['apps/a.ts'], ponechano: [], duvod: '' }
      if (l === 'fix:kolečko:dluh čitelnost:1') return oprava({ opraveno: 0, opravene_ids: [], zmenena_mista: [], uz_vyreseno_ids: ['D1'] })
      if (l === 'fix:kolečko:dluh:1') return oprava({ opravene_ids: ['D2'], testy: testyDluhu(['D2']), zmenena_mista: ['apps/a.ts: validuj', 'apps/a.test.ts'] })
      return sbery(l)
    } }, { cache: neodlozeno.volani })
    const po = kontrola(poOdlozeni.volani)
    po.navrat(poOdlozeni.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true })
    const zive = poOdlozeni.volani.filter(x => !x.z_cache).map(x => x.label)
    po.rovno(zive.slice(0, 7), ['odložení:kolečko:zbytky', 'dluh:kolečko:čitelnost', 'fix:kolečko:dluh čitelnost:1', 'dluh:kolečko:čitelnost:2', 'dluh:kolečko', 'fix:kolečko:dluh:1', 'verify:kolečko:dluh:1'], 'obnova dluh:odlozit: odložení zbytků před prvním měřením a commitem')
    po.ok(zive.indexOf('odložení:kolečko:zbytky') < zive.findIndex(l => /^(verify|commit):/.test(l)), 'odložení zbytků před každou bránou a commitem')
    k.chyby.push(...po.chyby.map(c => `obnova po neodložené várce: ${c}`))

    // Údržba: várka čitelnosti projde i s review, obecná várka skončí na blokujícím nálezu review, který oprava odmítla.
    const UDRZBA = extra => argsKolecko({ vize: `${CWD}/docs/udrzba.md`, rezim: 'udrzba', faze: ['dluh', 'bezpecnost'], dluh: 'vse', ...extra })
    const udrzba1 = await spust({ blok: 'blok-kolecko', args: UDRZBA(), odpoved: l => {
      if (l === 'fix:kolečko:dluh čitelnost:1') return CIT_OPRAVA
      if (l === 'fix:kolečko:dluh:1') return oprava({ opravene_ids: ['D2'], testy: testyDluhu(['D2']), zmenena_mista: ['apps/a.ts: validuj'] })
      if (l === 'review:kolečko:dluh') return { nalezu: 1, blokujicich: 1, report_path: REPORT, follow_up_ids: [], balicky: [{ soubory: ['apps/a.ts'], nalezy: ['N1'] }] }
      if (l === 'fix:kolečko:dluh review:1') return oprava({ opraveno: 0, opravene_ids: [], odmitnuto: [{ id: 'N1', duvod: 'nález je planý', blokuje: true }], zmenena_mista: [] })
      return sbery(l)
    } })
    const u1 = kontrola(udrzba1.volani)
    u1.navrat(udrzba1.vysledek, { ok: true, vysledek: 'selhalo', faze: 'dluh', obnova_od: 'dluh', zastavena_varka: { varka: 'dluh', patch: PATCH, ve_stromu: false, soubory: ['apps/a.ts'] } })
    u1.pred(u1.jeden('commit:kolečko:dluh čitelnost'), u1.jeden('odložení:kolečko:dluh')); u1.nic(/^(verify|commit):kolečko:dluh:?\d*$/, 'brána a commit zastavené várky')
    k.chyby.push(...u1.chyby.map(c => `údržba, přerušený průchod: ${c}`))
    // Obnova s pokynem orchestrátora: rámec se mění od fáze Dluh, celá fáze běží živě. Položku commitnuté várky čitelnosti oprava
    // najde vyřešenou, takže její várka nic nemění a review várky čitelnosti neběží (nemá co prověřit, cizí opravy ve stromu nejsou).
    // Zastavená várka běží znovu: oprava s testem, review s pokynem v rámci, brána, commit.
    const POKYN = 'Nález review o validaci je planý: vstup kontroluje formulář. POKYN-271'
    const udrzba2 = await spust({ blok: 'blok-kolecko', args: UDRZBA({ obnova: { od_faze: 'dluh', znacka: 'Z271u', pokyn_orchestratora: POKYN } }), odpoved: l => {
      if (l === 'fix:kolečko:dluh čitelnost:1') return oprava({ opraveno: 0, opravene_ids: [], zmenena_mista: [], uz_vyreseno_ids: ['D1'] })
      if (l === 'fix:kolečko:dluh:1') return oprava({ opravene_ids: ['D2'], testy: testyDluhu(['D2']), zmenena_mista: ['apps/a.ts: validuj', 'apps/a.test.ts'] })
      return sbery(l)
    } }, { cache: udrzba1.volani })
    const u2 = kontrola(udrzba2.volani)
    u2.navrat(udrzba2.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true })
    u2.rovno(udrzba2.volani.slice(0, 9).map(stav), ['dluh:kolečko:čitelnost', 'fix:kolečko:dluh čitelnost:1', 'dluh:kolečko:čitelnost:2', 'dluh:kolečko', 'fix:kolečko:dluh:1', 'review:kolečko:dluh', 'verify:kolečko:dluh:1', 'commit:kolečko:dluh', 'dluh:kolečko:2'], 'údržba s pokynem: fáze Dluh živě, zastavená várka znovu')
    u2.nic(/^review:kolečko:dluh čitelnost/, 'review várky čitelnosti nad cizími opravami'); u2.nic(/^(verify|commit):kolečko:dluh čitelnost/, 'brána a commit várky čitelnosti, která nic nezměnila'); u2.nic(/^odložení:/, 'odložení při čistém review')
    u2.obsahuje(u2.jeden('review:kolečko:dluh'), `Pokyn orchestrátora pro tuto obnovu (provozní, ne rozhodnutí majitele): ${POKYN}`, 'pokyn orchestrátora v rámci review')
    u2.obsahuje(u2.jeden('review:kolečko:dluh'), 'Rozsah: VÝHRADNĚ opravná várka: apps/a.ts: validuj | apps/a.test.ts', 'review jen nad změnami své várky')
    k.chyby.push(...u2.chyby.map(c => `údržba, obnova s pokynem: ${c}`))
    return k.chyby
  },
}
