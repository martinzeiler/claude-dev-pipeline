// 270 · kolečko · 1.13.0 (spec B2, kontrakt 14): tvar docs/.vysledek-kolecko.json, který čte zprava.py údržbového běhu. JSON skládá
// blok a závěr ho zapisuje beze změny: nese objekt dluh celý (počty obecného dluhu, vnořené citelnost a bez_testu i jako nulu) a pole
// jen_testem vždy, i prázdné. Návrat bloku nese dluh.bez_testu také vždy (review B3), prázdné jen_testem dál vynechává. Chybějící
// pole by zpráva četla jako „nezjištěno“, proto soubor nulu a prázdný seznam nese výslovně; citelnost.zbyva je naopak null tam,
// kde sběr čitelnosti neproběhl (review B4).
import { argsKolecko, kontrola, oprava, testyDluhu, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const P1 = '[řez 03 · api] [oprava] apps/a.ts: chybí validace vstupu DLUH-270-1'
const P2 = '[řez 04 · api] [oprava] apps/a.ts: stará větev DLUH-270-2'
const C1 = '[řez 03 · E2E] [oprava] čitelnost: Přehled: zkratka bez vysvětlení CIT-270-1'
const JT = 'AK4 Odeslání upomínky: změřit jde jen odesláním e-mailu zákazníkovi JT-270'
const UDRZBA = extra => argsKolecko({ vize: `${CWD}/docs/udrzba.md`, rezim: 'udrzba', faze: ['dluh', 'bezpecnost'], dluh: 'vse', varky_citelnosti: 1, varky_dluhu: 1, ...extra })
const zaklad = l => {
  if (l === 'dluh:kolečko:čitelnost') return { celkem: 3, balicky: [{ soubory: ['apps/web/prehled.tsx'], polozky: [{ id: 'D1', text: C1, radek: 5 }] }] }
  if (l === 'dluh:kolečko') return { celkem: 2, balicky: [{ soubory: ['apps/a.ts'], polozky: [{ id: 'D2', text: P1, radek: 8 }, { id: 'D3', text: P2, radek: 9 }] }] }
  if (l === 'fix:kolečko:dluh čitelnost:1') return oprava({ opravene_ids: ['D1'], zmenena_mista: ['apps/web/prehled.tsx: hlavička'] })
  if (l === 'fix:kolečko:dluh:1') return oprava({ opravene_ids: ['D2'], testy: testyDluhu(['D2']), uz_vyreseno_ids: ['D3'], zmenena_mista: ['apps/a.ts: validuj'] })
  return null
}
// JSON, který blok zadal závěru k zápisu do souboru výsledku.
const soubor = volani => { const z = volani.find(x => x.label === 'závěr:kolečko'); const m = z && /bez zkracování: (\{.*\}); cestu vrať ve vysledek_soubor/s.exec(z.prompt); return m ? JSON.parse(m[1]) : null }
const KLICE = ['follow_ups', 'odmitnute', 'reports', 'dluh_opraveno', 'dluh_uz_vyreseno', 'kandidati_minirezu', 'prostredi', 'rozhodnuti', 'spory', 'prikazy', 'kriticke_cesty', 'dluh', 'jen_testem']

export default {
  nazev: 'kolečko: soubor výsledku nese dluh celý s bez_testu i jako nulu a jen_testem i prázdné',
  blok: 'blok-kolecko',
  args: UDRZBA(),
  odpoved: zaklad,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', review_passed: true })
    // Údržbový běh bez odmítnutí „bez testu“ a bez kritérií mimo Povolení: soubor nese nulu a prázdný seznam výslovně.
    const s = soubor(volani)
    k.ok(!!s, 'zadání závěru nese JSON souboru výsledku')
    k.rovno(s && Object.keys(s), KLICE, 'pole souboru výsledku')
    k.rovno(s && s.dluh, { polozek: 2, opraveno: 1, odmitnuto: 0, uz_vyreseno: 1, varek: 1, citelnost: { polozek: 1, opraveno: 1, zbyva: 2 }, bez_testu: 0 }, 'soubor: objekt dluh celý, bez_testu jako nula')
    k.rovno(s && s.jen_testem, [], 'soubor: jen_testem i prázdné')
    k.rovno(s && [s.dluh_opraveno, s.dluh_uz_vyreseno], [[C1, P1], [P2]], 'soubor: seznamy opravených a už vyřešených vedle počtů')
    // Zadání závěru: soubor celý přepsat přesně tímto JSON, beze změny.
    k.obsahuje(k.jeden('závěr:kolečko'), `Zapiš do ${CWD}/docs/.vysledek-kolecko.json (soubor celý přepiš) přesně tento JSON, beze změny a bez zkracování: {`, 'pokyn zapsat JSON beze změny')
    // Návrat bloku nese dluh stejný jako soubor (bez_testu i jako nulu); prázdné jen_testem vynechává.
    k.rovno(v && v.dluh, s && s.dluh, 'návrat.dluh shodný se souborem výsledku')
    k.ok(v && !('jen_testem' in v), 'návrat bez prázdného jen_testem')

    // S odmítnutím bez testu a s kritériem mimo Povolení nese soubor i návrat skutečné hodnoty.
    const plny = await spust({ blok: 'blok-kolecko', args: UDRZBA(), odpoved: l => {
      if (l === 'fix:kolečko:dluh:1') return oprava({ opravene_ids: ['D2'], testy: testyDluhu(['D2']), odmitnuto: [{ id: 'D3', duvod: 'větev nejde testem vyvolat', druh: 'bez testu' }], zmenena_mista: ['apps/a.ts: validuj'] })
      if (l === 'e2e-scénáře:kolečko') return { e2e_path: `${CWD}/docs/e2e/kolecko.md`, kriterii: 3, plochy: ['api'], e2e_sekce: [], jen_testem: [JT] }
      return zaklad(l)
    } })
    const ps = soubor(plny.volani)
    k.rovno(ps && ps.dluh, { polozek: 2, opraveno: 1, odmitnuto: 1, uz_vyreseno: 0, varek: 1, citelnost: { polozek: 1, opraveno: 1, zbyva: 2 }, bez_testu: 1 }, 'soubor: dluh s odmítnutou bez testu')
    k.rovno(ps && ps.jen_testem, [JT], 'soubor: jen_testem celé')
    k.rovno(plny.vysledek && [plny.vysledek.dluh.bez_testu, plny.vysledek.jen_testem], [1, [JT]], 'návrat: bez_testu a jen_testem, když nejsou nulové')

    // Mimo údržbu má soubor stejná pole (dluh celý, jen_testem prázdné); kolečko bez fáze dluh nese dluh s nulami.
    const plne = await spust({ blok: 'blok-kolecko', args: argsKolecko({ varky_citelnosti: 1, varky_dluhu: 1 }), odpoved: zaklad })
    const fs = soubor(plne.volani)
    k.rovno(fs && Object.keys(fs), KLICE, 'mimo údržbu: pole souboru výsledku')
    k.rovno(fs && [fs.dluh, fs.jen_testem], [{ polozek: 2, opraveno: 1, odmitnuto: 0, uz_vyreseno: 1, varek: 1, citelnost: { polozek: 1, opraveno: 1, zbyva: 2 }, bez_testu: 0 }, []], 'mimo údržbu: dluh a jen_testem v souboru')
    const bezDluhu = await spust({ blok: 'blok-kolecko', args: argsKolecko({ faze: ['bezpecnost'] }), odpoved: () => null })
    const bs = soubor(bezDluhu.volani)
    k.rovno(bs && [bs.dluh, bs.jen_testem], [{ polozek: 0, opraveno: 0, odmitnuto: 0, uz_vyreseno: 0, varek: 0, citelnost: { polozek: 0, opraveno: 0, zbyva: null }, bez_testu: 0 }, []], 'bez fáze dluh: dluh s nulami, zbyva nezjištěno')
    return k.chyby
  },
}
