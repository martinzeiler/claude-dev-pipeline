// 255 · kolečko · 1.13.0 (spec B4, kontrakt 11): závěr kolečka přeškrtává už vyřešené položky tvarem s datem („VYŘEŠENO <dnešní datum>:
// už vyřešeno (ověřilo kolečko)“, shodně s TVAR-DOKUMENTU; tvar bez data shazoval měřidlo projektu nad follow-ups) a po formátovači
// pouští kontroly projektu nad dokumenty běhu, které brána vynechává. Porušení z vlastního zápisu opraví, zbylá vrátí v kontroly_docs
// a návrat bloku je nese (i když plné seznamy jdou do souboru výsledku); bez zbylých porušení pole v návratu není.
import { argsKolecko, kontrola, oprava, testyDluhu, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const P1 = '[řez 05 · api] [oprava] apps/a.ts: duplicitní helper DLUH-255-1'
const P2 = '[řez 06 · api] [oprava] apps/a.ts: stav brány v čase DLUH-255-2'
const PORUSENI = ['kontrola:follow-ups · docs/follow-ups.md:41 · položka bez značky osudu', 'kontrola:journal · docs/journal.md:12 · záznam bez data']
const zaklad = l => {
  if (l === 'dluh:kolečko') return { celkem: 2, balicky: [{ soubory: ['apps/a.ts'], polozky: [{ id: 'D1', text: P1, radek: 3 }, { id: 'D2', text: P2, radek: 4 }] }] }
  if (l === 'fix:kolečko:dluh:1') return oprava({ opravene_ids: ['D1'], testy: testyDluhu(['D1']), uz_vyreseno_ids: ['D2'] })
  return null
}
const zaver = extra => ({ ok: true, review_passed: true, chybejici_commity: [], ...extra })

export default {
  nazev: 'kolečko: závěr s datem u už vyřešených a kontrolami projektu nad docs',
  blok: 'blok-kolecko',
  args: argsKolecko(),
  odpoved: l => zaklad(l) || (l === 'závěr:kolečko' ? zaver({ kontroly_docs: PORUSENI }) : null),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', review_passed: true, kontroly_docs: PORUSENI })
    const z = k.jeden('závěr:kolečko')
    // Krok 2c: tvar s datem a s tím, čím je položka vyřešená; krok 2b beze změny.
    k.obsahuje(z, `(2c) Položky dluhu, které vlna ověřila jako už vyřešené nebo bezpředmětné, přeškrtni tvarem ~~…~~ VYŘEŠENO <dnešní datum>: už vyřešeno (ověřilo kolečko) (hledej je podle textu): ${JSON.stringify([P2])}`, 'krok 2c s datem')
    k.neobsahuje(z, 'VYŘEŠENO dříve', 'tvar bez data')
    k.obsahuje(z, `(2b) Položky dluhu opravené vlnou kolečka přeškrtni ve follow-ups tvarem ~~…~~ VYŘEŠENO <dnešní datum>: kolečko (hledej je podle textu): ${JSON.stringify([P1])}`, 'krok 2b')
    // Krok kontrol projektu nad docs: za formátovačem, před markerem.
    for (const t of ['(3b) Pusť kontroly projektu, které míří na dokumenty běhu v docs/ (follow-ups, journal, stráže nad textem; brána je vynechává)',
      'přečti z pre-commit hooku projektu a z CLAUDE.md nebo runbooku',
      'Porušení, které způsobil tvůj zápis z kroků (1) až (2c), oprav a formátovač i kontrolu pusť znovu; ostatní porušení neopravuj a vrať je v kontroly_docs',
      'Když projekt takové kontroly nemá, vrať kontroly_docs prázdné.']) k.obsahuje(z, t)
    const poradi = ['(3) Pusť formátovač projektu', '(3b) Pusť kontroly projektu', '(4) Vytvoř marker'].map(t => z ? z.prompt.indexOf(t) : -1)
    k.ok(poradi.every(i => i >= 0) && poradi[0] < poradi[1] && poradi[1] < poradi[2], `pořadí kroků formátovač, kontroly, marker: ${JSON.stringify(poradi)}`)
    k.pole(z, ['kontroly_docs'], 'CLOSE')
    k.ok(logy.some(l => /^závěr: 2 porušení kontrol projektu nad docs\/ zůstává/.test(l)), 'log zbylých porušení')
    // Commit závěru běží i se zbylými porušeními; kolečko kvůli nim neselže.
    k.pred(z, k.jeden('commit:kolečko:závěr'))

    // Bez zbylých porušení (prázdné pole i chybějící pole) návrat kontroly_docs nenese.
    for (const [jmeno, extra] of [['prázdné', { kontroly_docs: [] }], ['bez pole', {}]]) {
      const b = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: l => zaklad(l) || (l === 'závěr:kolečko' ? zaver(extra) : null) })
      k.ok(b.vysledek && b.vysledek.vysledek === 'hotovo' && !('kontroly_docs' in b.vysledek), `${jmeno}: návrat bez kontroly_docs: ${JSON.stringify(b.vysledek && b.vysledek.kontroly_docs)}`)
    }

    // Se souborem výsledku jdou follow-upy jen počtem, kontroly_docs nese návrat dál celé.
    const soub = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: l => zaklad(l) || (l === 'závěr:kolečko' ? zaver({ kontroly_docs: PORUSENI, vysledek_soubor: `${CWD}/docs/.vysledek-kolecko.json` }) : null) })
    const s = kontrola(soub.volani)
    s.navrat(soub.vysledek, { ok: true, vysledek: 'hotovo', kontroly_docs: PORUSENI, vysledek_soubor: `${CWD}/docs/.vysledek-kolecko.json` })
    s.ok(soub.vysledek && !('follow_ups' in soub.vysledek), 'follow_ups jen počtem')
    k.chyby.push(...s.chyby.map(c => `se souborem výsledku: ${c}`))

    // Dlouhý seznam porušení návrat nad limit nepustí: kontroly_docs se krátí jako ostatní seznamy a log nese ubrané položky.
    const MOC = Array.from({ length: 60 }, (_, i) => `kontrola:follow-ups · docs/follow-ups.md:${100 + i} · položka bez značky osudu ${'x'.repeat(120)} KD-255-${i}`)
    const moc = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: l => zaklad(l) || (l === 'závěr:kolečko' ? zaver({ kontroly_docs: MOC }) : null) })
    const mv = moc.vysledek || {}
    k.ok(JSON.stringify(mv).length <= 5800, `dlouhý seznam: návrat má ${JSON.stringify(mv).length} znaků`)
    k.ok(mv.zkraceno && mv.zkraceno.kontroly_docs > 0 && (mv.kontroly_docs || []).length > 0, `dlouhý seznam: zkraceno.kontroly_docs: ${JSON.stringify(mv.zkraceno)}`)
    k.ok(moc.logy.some(l => /návrat nad limitem: kontroly_docs bez \d+ položek/.test(l) && l.includes('KD-255-59')), 'dlouhý seznam: log ubraných porušení')
    return k.chyby
  },
}
