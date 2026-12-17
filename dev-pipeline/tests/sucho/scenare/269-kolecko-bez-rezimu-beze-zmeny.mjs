// 269 · kolečko · 1.13.0 (spec B2): mimo režim údržby se kolečko nemění ani o jedno volání. Stejné várky dluhu a čitelnosti bez pole
// rezim běží bez review várky, s rámcem závěrečného kolečka vize a se zadáním opravy „poslední várka“; v režimu údržby přibude právě
// jedno review na várku, která změnila strom. Jiná hodnota rezim než „udrzba“ je chyba vstupu; pole jde i ze souboru kolečka.
import { argsKolecko, kontrola, oprava, CWD, PLUGIN, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const C1 = '[řez 03 · E2E] [oprava] čitelnost: Přehled: zkratka bez vysvětlení CIT-269-1'
const P1 = '[řez 03 · api] [oprava] apps/a.ts: chybí validace vstupu DLUH-269-1'
const zaklad = l => {
  if (l === 'dluh:kolečko:čitelnost') return { celkem: 1, balicky: [{ soubory: ['apps/web/prehled.tsx'], polozky: [{ id: 'D1', text: C1, radek: 5 }] }] }
  if (l === 'dluh:kolečko') return { celkem: 1, balicky: [{ soubory: ['apps/a.ts'], polozky: [{ id: 'D2', text: P1, radek: 8 }] }] }
  if (l === 'fix:kolečko:dluh čitelnost:1') return oprava({ opravene_ids: ['D1'], zmenena_mista: ['apps/web/prehled.tsx: hlavička'] })
  return null
}
// Volání plného kolečka se dvěma várkami, jak běželo před režimem údržby.
const DNES = ['thermo:kolečko', 'oblasti:kolečko', 'review:kolečko:1', 'dluh:kolečko:čitelnost', 'fix:kolečko:dluh čitelnost:1', 'verify:kolečko:dluh čitelnost:1', 'commit:kolečko:dluh čitelnost', 'dluh:kolečko:čitelnost:2',
  'dluh:kolečko', 'fix:kolečko:dluh:1', 'verify:kolečko:dluh:1', 'commit:kolečko:dluh', 'dluh:kolečko:2', 'security:kolečko:čočka', 'security:kolečko:security-review',
  'deploy:kolečko:1', 'e2e-scénáře:kolečko', 'e2e:kolečko:1', 'závěr:kolečko', 'commit:kolečko:závěr']
const labely = b => b.volani.map(x => x.label)

export default {
  nazev: 'kolečko: bez rezim stejná volání jako dřív, neznámý rezim chyba vstupu',
  blok: 'blok-kolecko',
  args: argsKolecko(),
  odpoved: zaklad,
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', review_passed: true })
    k.rovno(labely({ volani }), DNES, 'bez rezim: volání kolečka')
    k.nic(/^review:kolečko:dluh/, 'review várky mimo údržbu'); k.nic(/ review:\d+$/, 'oprava z review várky mimo údržbu')
    k.ok(volani.every(x => /^Závěrečné kolečko vize /m.test(x.prompt)) && !volani.some(x => /Údržbový běh/.test(x.prompt)), 'rámec závěrečného kolečka vize, bez slova o údržbě')
    k.obsahuje(k.jeden('fix:kolečko:dluh:1'), 'Poslední várka, po ní už review není.', 'oprava dluhu je poslední várka'); k.neobsahuje(k.jeden('fix:kolečko:dluh:1'), 'Po várce jde jedno kolo review', 'věta údržby v opravě dluhu')
    k.ok(!logy.some(l => /režim údržby|stropy várek snížené/.test(l)), 'logy údržby mimo údržbu')
    k.ok(v && !('jen_testem' in v), 'návrat bez jen_testem')

    // Tytéž várky v režimu údržby (všechny fáze): přibude právě jedno review na várku, nic jiného.
    const udrzba = await spust({ blok: 'blok-kolecko', args: argsKolecko({ rezim: 'udrzba' }), odpoved: zaklad })
    const S_REVIEW = [...DNES]
    S_REVIEW.splice(S_REVIEW.indexOf('verify:kolečko:dluh čitelnost:1'), 0, 'review:kolečko:dluh čitelnost')
    S_REVIEW.splice(S_REVIEW.indexOf('verify:kolečko:dluh:1'), 0, 'review:kolečko:dluh')
    k.rovno(labely(udrzba), S_REVIEW, 'rezim udrzba: volání kolečka'); k.rovno(udrzba.volani.length, volani.length + 2, 'rezim udrzba: o dvě volání víc')
    // Hodnota s diakritikou a velkým písmenem platí také.
    const diakritika = await spust({ blok: 'blok-kolecko', args: argsKolecko({ rezim: ' Údržba ' }), odpoved: zaklad })
    k.rovno(labely(diakritika), S_REVIEW, 'rezim „Údržba“: volání kolečka')

    // Neznámá hodnota rezim: chyba vstupu, nic se nespustí. Prázdná hodnota je jako chybějící pole.
    for (const hodnota of ['plna', 'lehka', 'true']) {
      const b = await spust({ blok: 'blok-kolecko', args: argsKolecko({ rezim: hodnota }), odpoved: zaklad })
      k.ok(b.vysledek && b.vysledek.ok === false && S(b.vysledek.duvod) === `rezim: neznámá hodnota „${hodnota}“ (platí udrzba)`, `rezim ${hodnota}: návrat ${JSON.stringify(b.vysledek)}`)
      k.rovno(labely(b), [], `rezim ${hodnota}: žádné volání`)
    }
    const prazdny = await spust({ blok: 'blok-kolecko', args: argsKolecko({ rezim: '' }), odpoved: zaklad })
    k.rovno(labely(prazdny), DNES, 'prázdný rezim: volání jako bez pole')

    // Ze souboru kolečka, jak ho skládá skript pro údržbový běh: rezim, faze, dluh „vse“ bez od_commitu.
    const SOUBOR = { ...argsKolecko({ vize: `${CWD}/docs/udrzba.md`, rezim: 'udrzba', faze: ['dluh', 'bezpecnost'], dluh: 'vse' }), rez: 'kolecko' }
    const zeSouboru = { ...SOUBOR, _pole: Object.keys(SOUBOR).sort(), _delky: Object.fromEntries(Object.keys(SOUBOR).map(x => [x, JSON.stringify(SOUBOR[x]).length])) }
    const f = await spust({ blok: 'blok-kolecko', args: { cwd: CWD, plugin_root: PLUGIN, args_file: 'docs/.kolecko.json' }, odpoved: l => l === 'args:kolečko' ? zeSouboru : zaklad(l) })
    const fk = kontrola(f.volani)
    fk.navrat(f.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true, thermo: null })
    fk.rovno(labely(f), ['args:kolečko', ...S_REVIEW.filter(l => !/^(thermo|oblasti|review:kolečko:1$)/.test(l))], 'údržba ze souboru: volání')
    fk.obsahuje(fk.jeden('dluh:kolečko'), `python3 ${PLUGIN}/scripts/follow-ups.py ${CWD} --osud oprava --json`, 'dluh „vse“: sběr bez --od-commitu')
    k.chyby.push(...fk.chyby.map(c => `ze souboru: ${c}`))
    return k.chyby
  },
}
