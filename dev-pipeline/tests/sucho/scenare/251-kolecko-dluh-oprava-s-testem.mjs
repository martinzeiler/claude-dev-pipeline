// 251 · kolečko · 1.13.0 (spec B3): každá oprava obecného dluhu jde ven s testem. Zadání opravy nese pořadí test (červený), oprava
// (zelený), pole testy a druh odmítnutí „bez testu“; návrat s testem ke každé opravené položce projde bránou a commitem bez doplňovacího
// volání. Várka čitelnosti test nenese: zadání to říká a oprava bez pole testy projde stejně.
import { argsKolecko, kontrola, oprava, testyDluhu } from '../stuby.mjs'

const C1 = '[řez 03 · E2E] [oprava] čitelnost: Přehled: zkratka bez vysvětlení CIT-251-1'
const P1 = '[řez 03 · api] [oprava] apps/a.ts: chybí validace vstupu DLUH-251-1'
const P2 = '[řez 04 · api] [oprava] apps/a.ts: součet přes půlnoc DLUH-251-2'

export default {
  nazev: 'kolečko: oprava dluhu s testem, čitelnost bez testu',
  blok: 'blok-kolecko',
  args: argsKolecko(),
  odpoved(label) {
    if (label === 'dluh:kolečko:čitelnost') return { celkem: 1, balicky: [{ soubory: ['apps/web/prehled.tsx'], polozky: [{ id: 'D1', text: C1, radek: 5 }] }] }
    if (label === 'dluh:kolečko') return { celkem: 2, balicky: [{ soubory: ['apps/a.ts'], polozky: [{ id: 'D2', text: P1, radek: 8 }, { id: 'D3', text: P2, radek: 9 }] }] }
    // Várka čitelnosti: oprava bez pole testy.
    if (label === 'fix:kolečko:dluh čitelnost:1') return oprava({ opravene_ids: ['D1'], zmenena_mista: ['apps/web/prehled.tsx: hlavička'] })
    // Obecný dluh: ke každé opravené položce test s řádkem červeného běhu.
    if (label === 'fix:kolečko:dluh:1') return oprava({ opraveno: 2, opravene_ids: ['D2', 'D3'], testy: testyDluhu(['D2', 'D3']), zmenena_mista: ['apps/a.ts: validuj', 'apps/a.test.ts'] })
    return null
  },
  over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', dluh: { polozek: 2, opraveno: 2, odmitnuto: 0, uz_vyreseno: 0, varek: 1, citelnost: { polozek: 1, opraveno: 1, zbyva: 0 }, bez_testu: 0 } })
    // Zadání opravy obecného dluhu: test napřed, pole testy, odmítnutí bez testu, soubor testu mimo seznam balíčku.
    const f = k.jeden('fix:kolečko:dluh:1')
    for (const t of ['Každá oprava jde ven s testem: nejdřív napiš test, který bez opravy padá, a spusť ho (červený běh), pak oprav a spusť ho znovu (zelený běh).',
      'V testy vrať za každou opravenou položku její id, cestu k testu a jeden řádek výstupu červeného běhu.',
      'Položku, ke které takový test napsat nejde, neopravuj a odmítni ji s druhem „bez testu“.',
      'Soubor testu smíš založit nebo doplnit i mimo seznam souborů balíčku, když patří k opravovanému souboru']) k.obsahuje(f, t)
    k.pole(f, ['testy'], 'FIX')
    const testy = f && f.schema.properties.testy
    k.rovno(testy && testy.items.required, ['id', 'test', 'cervena'], 'FIX.testy: povinná pole záznamu')
    k.ok(f && f.schema.properties.odmitnuto.items.properties.druh.enum.includes('bez testu'), `druh odmítnutí „bez testu“: ${JSON.stringify(f && f.schema.properties.odmitnuto.items.properties.druh.enum)}`)
    // S testy u všech opravených: brána, commit, žádné doplňovací volání.
    k.nic(/:test(:n\d+)?$/, 'doplňovací volání při úplných testech')
    k.pred(f, k.jeden('verify:kolečko:dluh:1')); k.pred(k.jeden('verify:kolečko:dluh:1'), k.jeden('commit:kolečko:dluh'))
    k.ok(!logy.some(l => /oprav bez testu/.test(l)), 'log oprav bez testu')
    // Várka čitelnosti: zadání test nevyžaduje, oprava bez testy projde bránou a commitem.
    const fc = k.jeden('fix:kolečko:dluh čitelnost:1')
    k.obsahuje(fc, 'Nový test se u těchto oprav nevyžaduje a pole testy nevyplňuj: ověří je E2E kolečka čtením plochy.', 'čitelnost bez testu')
    k.neobsahuje(fc, 'Každá oprava jde ven s testem', 'věta o testu ve várce čitelnosti')
    k.jeden('verify:kolečko:dluh čitelnost:1'); k.jeden('commit:kolečko:dluh čitelnost')
    // Závěr přeškrtne opravené z obou druhů.
    k.obsahuje(k.jeden('závěr:kolečko'), `VYŘEŠENO <dnešní datum>: kolečko (hledej je podle textu): ${JSON.stringify([C1, P1, P2])}`, 'opravené položky v závěru')
    return k.chyby
  },
}
