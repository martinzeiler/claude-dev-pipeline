// 266 · kolečko · 1.13.0 (spec B2, review B1): blokující nález review várky, který oprava neodstraní, zastaví údržbový běh před
// bránou: selhalo, faze dluh, jmenovitý detail, várka bez commitu, druhé kolo review se nekoná. Neodstraněný je nález, který oprava
// nevrátila mezi opravenými: odmítnutý (i „bez testu“), neopravený, oprava bez výsledku, blokující bez balíčku. Stejně zastaví review
// várky bez výsledku: údržbový běh nasazuje sám, neprověřená várka do commitu nejde. Opravy zastavené várky blok odloží do patche
// (zastavena_varka). Obnova od fáze dluh vrátí první průchod várky z cache až po odložení a várku jednou zopakuje živě; review
// opakované várky nese značku obnovy.
import { argsKolecko, kontrola, oprava, testyDluhu, NIC, CWD, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const P1 = '[řez 03 · api] [oprava] apps/a.ts: chybí validace vstupu DLUH-266-1'
const REPORT = `${CWD}/docs/reviews/kolecko-code-review-varka-dluh.md`
const PATCH = 'docs/e2e/rez-00-zbytek.patch'
const ARGS = extra => argsKolecko({ vize: `${CWD}/docs/udrzba.md`, rezim: 'udrzba', faze: ['dluh', 'bezpecnost'], dluh: 'vse', ...extra })
const REVIEW = { nalezu: 2, blokujicich: 2, report_path: REPORT, follow_up_ids: [], balicky: [{ soubory: ['apps/a.ts'], nalezy: ['N1', 'N2'] }] }
const CISTE = { nalezu: 0, blokujicich: 0, report_path: '', follow_up_ids: [], balicky: [] }
// První průchod várky dostane review a opravu z review podle scénáře; opakování várky (review se značkou obnovy) je čisté.
const zaklad = (review, fix) => (l, p, o, st) => {
  if (l === 'dluh:kolečko') return { celkem: 1, balicky: [{ soubory: ['apps/a.ts'], polozky: [{ id: 'D1', text: P1, radek: 8 }] }] }
  if (l === 'fix:kolečko:dluh:1') return oprava({ opravene_ids: ['D1'], testy: testyDluhu(['D1']), zmenena_mista: ['apps/a.ts: validuj'] })
  if (l === 'review:kolečko:dluh') return /Obnova běhu/.test(p) ? CISTE : review
  if (l === 'fix:kolečko:dluh review:1') return fix
  if (l === 'odložení:kolečko:dluh') return { ok: true, patch: `${CWD}/${PATCH}`, soubory: ['apps/a.ts'], ponechano: [], duvod: '' }
  return null
}
const ODMITNUTO = oprava({ opravene_ids: ['N1'], odmitnuto: [{ id: 'N2', duvod: 'podmínka je mrtvý kód, vstup sem nedojde', blokuje: true }], zmenena_mista: ['apps/a.ts: validuj'] })
const ZASTAVENA = { varka: 'dluh', patch: PATCH, ve_stromu: false, soubory: ['apps/a.ts'] }
const SELHALO = { ok: true, vysledek: 'selhalo', faze: 'dluh', obnova_od: 'dluh', review_passed: false, zastavena_varka: ZASTAVENA }
const ODLOZENO = `várka není commitnutá, její opravy jsou odložené v ${PATCH} a strom je vrácen na poslední commit`

export default {
  nazev: 'údržba: blokující nález review várky neodstraněn, várka odložená, selhalo ve fázi dluh',
  blok: 'blok-kolecko',
  args: ARGS(),
  // N1 opravený, N2 odmítnutý s důvodem: odmítnutí nikdo neprověří (druhé kolo není), várka se zastaví.
  odpoved: zaklad(REVIEW, ODMITNUTO),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, SELHALO)
    k.rovno(v && v.detail, `review várky: blokující nález zůstal neopravený: N2 (odmítnuto: podmínka je mrtvý kód, vstup sem nedojde) (${REPORT}); ${ODLOZENO}`, 'jmenovitý detail s odložením')
    k.rovno(volani.map(x => x.label), ['dluh:kolečko:čitelnost', 'dluh:kolečko', 'fix:kolečko:dluh:1', 'review:kolečko:dluh', 'fix:kolečko:dluh review:1', 'odložení:kolečko:dluh'], 'volání do zastavení: jedno review, oprava, odložení')
    k.ok(v && Array.isArray(v.commity) && !v.commity.length, `žádný commit: ${JSON.stringify(v && v.commity)}`)
    k.ok(logy.some(l => /^kolečko selhalo ve fázi dluh: review várky: blokující nález zůstal neopravený/.test(l)) && logy.some(l => l === `dluh: zastavená várka odložena do ${PATCH}`), 'logy selhání a odložení')
    // Odmítnutý blokující nález je i mezi odmítnutými návratu, se značkou.
    k.ok(v && v.odmitnute.some(x => /^N2 \[BLOKUJE\]: podmínka je mrtvý kód/.test(x)), `odmítnutý blokující v návratu: ${JSON.stringify(v && v.odmitnute)}`)
    k.obsahuje(k.jeden('odložení:kolečko:dluh'), 'Várka neprošla kontrolou a její opravy nesmí do commitu: review várky: blokující nález zůstal neopravený: N2', 'důvod v zadání odložení')
    for (const l of ['review:kolečko:dluh', 'fix:kolečko:dluh:1', 'odložení:kolečko:dluh']) k.neobsahuje(k.jeden(l), 'Obnova běhu', 'značka obnovy v běhu bez obnovy')

    // Další podoby neodstraněného blokujícího nálezu a review bez výsledku: vždy zastavení s odložením, bez brány a commitu.
    for (const [jmeno, review, fix, re] of [
      ['neopravený bez odmítnutí', REVIEW, oprava({ opravene_ids: ['N1'], zmenena_mista: ['apps/a.ts'] }), /blokující nález zůstal neopravený: N2 \(oprava ho nevrátila mezi opravenými\)/],
      ['odmítnutý bez testu', REVIEW, oprava({ opravene_ids: ['N1'], odmitnuto: [{ id: 'N2', duvod: 'závod nejde testem vyvolat', druh: 'bez testu' }] }), /N2 \(odmítnuto bez testu: závod nejde testem vyvolat\)/],
      ['oprava bez výsledku', REVIEW, NIC, /blokující nález zůstal neopravený: N1 \(fix agent nevrátil výsledek\); N2 \(fix agent nevrátil výsledek\)/],
      ['blokující bez balíčku', { nalezu: 1, blokujicich: 1, report_path: REPORT, follow_up_ids: [], balicky: [] }, null, /review várky hlásí 1 blokujících nálezů, které nejsou v žádném balíčku k opravě/],
      ['blokující jen mezi FOLLOW-UP', { ...REVIEW, blokujicich: 1, follow_up_ids: ['N1', 'N2'] }, null, /review várky hlásí 1 blokujících nálezů, které nejsou v žádném balíčku k opravě/],
      ['review bez výsledku', NIC, null, /review várky nevrátilo výsledek \(code-review agent nevrátil výsledek\)/],
    ]) {
      const b = await spust({ blok: 'blok-kolecko', args: ARGS(), odpoved: zaklad(review, fix) })
      const m = kontrola(b.volani.filter(x => !/^sonda:/.test(x.label)))
      m.navrat(b.vysledek, SELHALO)
      m.ok(re.test(S(b.vysledek && b.vysledek.detail)) && S(b.vysledek && b.vysledek.detail).endsWith(`; ${ODLOZENO}`), `detail: ${JSON.stringify(b.vysledek && b.vysledek.detail)}`)
      m.jeden('odložení:kolečko:dluh'); m.nic(/^(verify|commit):kolečko:dluh/, 'brána a commit'); m.nic(/^(security|deploy|e2e|závěr):/, 'po zastavené várce')
      k.chyby.push(...m.chyby.map(c => `${jmeno}: ${c}`))
    }

    // Jen FOLLOW-UP nálezy (žádný blokující): várka jde dál bez opravy z review a bez odložení, nálezy jdou do follow-ups.
    const jenFu = await spust({ blok: 'blok-kolecko', args: ARGS(), odpoved: zaklad({ nalezu: 1, blokujicich: 0, report_path: REPORT, follow_up_ids: ['N7'], balicky: [{ soubory: ['apps/a.ts'], nalezy: ['N7'] }] }, null) })
    const fu = kontrola(jenFu.volani)
    fu.navrat(jenFu.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true })
    fu.nic(/^fix:kolečko:dluh review:/, 'oprava z review bez blokujícího nálezu'); fu.nic(/^odložení:/, 'odložení várky, která prošla'); fu.jeden('commit:kolečko:dluh')
    fu.obsahuje(fu.jeden('závěr:kolečko'), `N7 (FOLLOW-UP z ${REPORT})`, 'FOLLOW-UP review várky ve follow-ups')
    k.chyby.push(...fu.chyby.map(c => `jen FOLLOW-UP: ${c}`))

    // Obnova od fáze dluh: první průchod várky (sběr, oprava, review, oprava z review, odložení) z cache, pak jedno opakování živě.
    const obnova = await spust({ blok: 'blok-kolecko', args: ARGS({ obnova: { od_faze: 'dluh', znacka: 'Z266' } }), odpoved: zaklad(REVIEW, ODMITNUTO) }, { cache: volani })
    const o = kontrola(obnova.volani)
    o.navrat(obnova.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true })
    const dluhove = obnova.volani.filter(x => /^(dluh:kolečko$|fix:kolečko:dluh|review:kolečko:dluh|odložení:|verify:kolečko:dluh|commit:kolečko:dluh)/.test(x.label))
    o.rovno(dluhove.map(x => `${x.label}${x.z_cache ? ' (cache)' : ''}`), ['dluh:kolečko (cache)', 'fix:kolečko:dluh:1 (cache)', 'review:kolečko:dluh (cache)', 'fix:kolečko:dluh review:1 (cache)', 'odložení:kolečko:dluh (cache)',
      'fix:kolečko:dluh:1', 'review:kolečko:dluh', 'verify:kolečko:dluh:1', 'commit:kolečko:dluh'], 'obnova: první průchod z cache, opakování živě')
    const [f2, r2] = ['fix:kolečko:dluh:1', 'review:kolečko:dluh'].map(l => obnova.volani.filter(x => x.label === l)[1])
    o.obsahuje(f2, `Várka se po zastavení opakuje: její dřívější opravy neprošly kontrolou a pracovní strom je nenese; leží v patchi ${PATCH}`, 'věta o opakování v opravě')
    o.obsahuje(r2, 'Obnova běhu (Z266)', 'značka obnovy v review opakované várky'); o.obsahuje(f2, 'Obnova běhu (Z266)', 'značka obnovy v opakované opravě')
    // Sběry prvního průchodu (odmítnutý nález, report) se před opakováním vracejí: journal nenese nález z průchodu, který se zahodil.
    o.neobsahuje(o.jeden('závěr:kolečko'), 'N2 [BLOKUJE]', 'odmítnutý nález zahozeného průchodu v závěru')
    o.obsahuje(o.jeden('závěr:kolečko'), 'review várek 1: 0 nálezů, 0 blokujících', 'počty review jen z opakování')
    k.chyby.push(...o.chyby.map(c => `obnova od dluhu: ${c}`))

    // Obnova s pokynem orchestrátora mění rámec od fáze Dluh: celá fáze běží živě nad čistým stromem a review pokyn vidí.
    const POKYN = 'Nález o mrtvé podmínce ve validaci je planý: vstup sem po kontrole formuláře nedojde. POKYN-266'
    const sPokynem = await spust({ blok: 'blok-kolecko', args: ARGS({ obnova: { od_faze: 'dluh', znacka: 'Z266p', pokyn_orchestratora: POKYN } }), odpoved: zaklad(CISTE, null) }, { cache: volani })
    const p = kontrola(sPokynem.volani)
    p.navrat(sPokynem.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true })
    p.ok(sPokynem.volani.every(x => !x.z_cache), 'se změněným rámcem běží fáze Dluh celá živě'); p.nic(/^odložení:/, 'odložení při čistém review')
    p.obsahuje(p.jeden('review:kolečko:dluh'), `Pokyn orchestrátora pro tuto obnovu (provozní, ne rozhodnutí majitele): ${POKYN}`, 'pokyn orchestrátora v rámci review')
    p.pred(p.jeden('review:kolečko:dluh'), p.jeden('commit:kolečko:dluh'))
    k.chyby.push(...p.chyby.map(c => `obnova s pokynem: ${c}`))
    return k.chyby
  },
}
