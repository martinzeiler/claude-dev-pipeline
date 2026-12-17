// 254 · kolečko · 1.13.0 (spec B3, kontrakt 11): položka odmítnutá „bez testu“ zůstává otevřená. Odmítne ji buď první oprava (test
// napsat nejde, neopravuje), nebo doplňovací volání (opravu ze stromu vrátí): v obou případech není mezi opravenými, závěr ji nepřeškrtne,
// není kandidátem mini-řezu a návrat nese jejich počet v dluh.bez_testu. Ostatní opravy várky s testem jdou bránou a commitem.
import { argsKolecko, kontrola, oprava, testyDluhu } from '../stuby.mjs'

const P1 = '[řez 03 · api] [oprava] apps/a.ts: chybí validace vstupu DLUH-254-1'
const P2 = '[řez 04 · api] [oprava] apps/a.ts: závod dvou zápisů DLUH-254-2'
const P3 = '[řez 04 · api] [oprava] apps/a.ts: chování pod zátěží DLUH-254-3'

export default {
  nazev: 'kolečko: položka dluhu odmítnutá bez testu zůstává otevřená',
  blok: 'blok-kolecko',
  args: argsKolecko(),
  odpoved(label) {
    if (label === 'dluh:kolečko') return { celkem: 3, balicky: [{ soubory: ['apps/a.ts'], polozky: [{ id: 'D1', text: P1, radek: 3 }, { id: 'D2', text: P2, radek: 4 }, { id: 'D3', text: P3, radek: 5 }] }] }
    // První oprava: D1 s testem, D2 odmítnutá bez testu hned, D3 opravená bez testu.
    if (label === 'fix:kolečko:dluh:1') return oprava({ opraveno: 2, opravene_ids: ['D1', 'D3'], testy: testyDluhu(['D1']), odmitnuto: [{ id: 'D2', duvod: 'závod nejde v testu spolehlivě vyvolat', druh: 'bez testu' }], zmenena_mista: ['apps/a.ts: validuj', 'apps/a.ts: fronta'] })
    // Doplnění: test k D3 napsat nejde, oprava vrácena.
    if (label === 'fix:kolečko:dluh:1:test') return oprava({ opraveno: 0, opravene_ids: [], testy: [], odmitnuto: [{ id: 'D3', duvod: 'zátěž v jednotkovém testu nejde vyrobit, oprava vrácena', druh: 'jiné' }], zmenena_mista: ['apps/a.ts: fronta'] })
    return null
  },
  over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', review_passed: true, dluh: { polozek: 3, opraveno: 1, odmitnuto: 2, uz_vyreseno: 0, varek: 1, citelnost: { polozek: 0, opraveno: 0, zbyva: 0 }, bez_testu: 2 } })
    // Doplnění jen nad D3 (D2 nebyla opravená); po něm brána a commit zbylé opravy s testem.
    const t = k.jeden('fix:kolečko:dluh:1:test')
    k.obsahuje(t, 'tvoje nálezy: D3.', 'doplnění jen nad opravou bez testu'); k.neobsahuje(t, 'DLUH-254-2', 'položka odmítnutá první opravou v doplnění')
    k.pred(t, k.jeden('verify:kolečko:dluh:1')); k.jeden('commit:kolečko:dluh')
    // Závěr přeškrtne jen položku s testem; obě odmítnuté zůstávají otevřené a jsou mezi odmítnutými s důvodem.
    const z = k.jeden('závěr:kolečko')
    k.obsahuje(z, `VYŘEŠENO <dnešní datum>: kolečko (hledej je podle textu): ${JSON.stringify([P1])}`, 'přeškrtnutá jen opravená s testem')
    k.neobsahuje(z, 'už vyřešeno (ověřilo kolečko)', 'přeškrtnutí už vyřešených')
    k.obsahuje(z, 'D2: závod nejde v testu spolehlivě vyvolat', 'důvod odmítnutí první opravou'); k.obsahuje(z, 'D3: zátěž v jednotkovém testu nejde vyrobit, oprava vrácena', 'důvod odmítnutí z doplnění')
    k.obsahuje(z, 'dluh 3 položek ve 1 várkách, opraveno 1, už vyřešeno 0, bez testu odmítnuto 2;', 'počty v journalu')
    k.obsahuje(z, `"dluh_opraveno":${JSON.stringify([P1])}`, 'soubor výsledku: opravené bez odmítnutých')
    k.ok(v && !('kandidati_minirezu' in v), `odmítnutá bez testu není kandidát mini-řezu: ${JSON.stringify(v && v.kandidati_minirezu)}`)
    k.ok(logy.some(l => /^dluh: balíček 1: oprava D3 vrácena a položka odmítnuta bez testu, zůstává otevřená$/.test(l)), 'log vrácené opravy')
    k.ok(logy.some(l => /^dluh: opraveno 1, už vyřešeno 0, odmítnuto nebo neopraveno 2, z toho bez testu 2$/.test(l)), `log várky: ${logy.filter(l => /^dluh: opraveno/.test(l)).join(' | ')}`)
    // Várka něco vyřídila (jedna oprava): další sběr proběhne jako dřív.
    k.obsahuje(k.jeden('dluh:kolečko:2'), 'kromě položek na řádcích 3, 4, 5 (vzala je dřívější várka)', 'odmítnuté řádky další várka nebere')
    return k.chyby
  },
}
