// 263 · kolečko · 1.13.0 (spec E3): scratchpad sdílejí souběžní agenti a pomocné soubory stejného jména si přepisovali. Rámec každého
// agenta kolečka nese větu, že pomocné soubory patří do scratchpadu jen pod podsložku podle jeho labelu; jméno podsložky dosazuje blok
// (label bez diakritiky, oddělovače jako pomlčky). Souběžní agenti mají různé podsložky, opakované zadání i nástupce po předávce stejnou
// jako předchůdce. Načítací agent args a sonda rámec nemají.
import { argsKolecko, kontrola, rozhrani, oprava, testyDluhu, NIC, CWD, PLUGIN, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const veta = slozka => `Pomocné soubory (skripty, výpisy, dočasná data) piš do scratchpadu jen pod podsložku ${slozka}/: scratchpad sdílíš se souběžnými agenty a soubor stejného jména by si přepsali.`
const P1 = '[řez 03 · api] [oprava] apps/a.ts: chybí validace vstupu DLUH-263-1'
const P2 = '[řez 04 · web] [oprava] apps/b.ts: mrtvá větev DLUH-263-2'
const PREDAVKA = `${CWD}/docs/reviews/predavka-a263.md`
const zaklad = l => {
  if (l === 'dluh:kolečko') return { celkem: 2, balicky: [{ soubory: ['apps/a.ts', 'apps/a2.ts'], polozky: [{ id: 'D1', text: P1, radek: 3 }] }, { soubory: ['apps/b.ts'], polozky: [{ id: 'D2', text: P2, radek: 4 }] }] }
  return null
}
const podslozka = v => { const m = /jen pod podsložku (\S+)\/: scratchpad sdílíš/.exec(v.prompt); return m ? m[1] : null }

export default {
  nazev: 'kolečko: rámec posílá pomocné soubory do podsložky scratchpadu podle labelu',
  blok: 'blok-kolecko',
  args: argsKolecko(),
  odpoved: zaklad,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo' })
    // Každý agent kolečka má větu se svou podsložkou; nikde nezůstal nedosazený zástupný text.
    const bez = volani.filter(x => !podslozka(x)).map(x => x.label)
    k.ok(!bez.length, `zadání bez věty o podsložce scratchpadu: ${bez.join(', ')}`)
    k.ok(!volani.some(x => /<podsložka agenta>/.test(x.prompt)), 'nedosazený zástupný text podsložky v zadání')
    for (const [label, slozka] of [['thermo:kolečko', 'thermo-kolecko'], ['review:kolečko:1', 'review-kolecko-1'], ['dluh:kolečko:čitelnost', 'dluh-kolecko-citelnost'], ['fix:kolečko:dluh:1', 'fix-kolecko-dluh-1'],
      ['security:kolečko:čočka', 'security-kolecko-cocka'], ['security:kolečko:security-review', 'security-kolecko-security-review'], ['verify:kolečko:dluh:1', 'verify-kolecko-dluh-1'],
      ['e2e-scénáře:kolečko', 'e2e-scenare-kolecko'], ['e2e:kolečko:1', 'e2e-kolecko-1'], ['závěr:kolečko', 'zaver-kolecko'], ['commit:kolečko:závěr', 'commit-kolecko-zaver']]) k.obsahuje(k.jeden(label), veta(slozka), `větu s podsložkou ${slozka}`)
    // Souběžní agenti (dva fix agenti várky dluhu, dvě bezpečnostní metodiky) mají různé podsložky.
    const f1 = k.jeden('fix:kolečko:dluh:1'), f2 = k.jeden('fix:kolečko:dluh:2')
    k.soubezne(f1, f2); k.ok(f1 && f2 && podslozka(f1) !== podslozka(f2), `souběžné opravy sdílejí podsložku: ${f1 && podslozka(f1)}`)
    const unikatni = new Set(volani.map(x => `${x.label}→${podslozka(x)}`))
    k.ok(new Set(volani.map(podslozka)).size === new Set(volani.map(x => x.label)).size, `různé labely, různé podsložky: ${[...unikatni].join(', ')}`)
    rozhrani(k, volani)

    // Opakované zadání (agent nevrátil výsledek) i nástupce po předávce pracují v podsložce předchůdce; věta je v zadání jednou.
    const stafeta = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: (l, p, o, st) => {
      if (l === 'thermo:kolečko') return st.pocty[l] === 1 ? NIC : { blokeru: 0, nalezu: 0, report_path: `${CWD}/docs/reviews/kolecko-thermo.md`, soubory: [], souhrn: 'stub', predavka: PREDAVKA }
      if (l === 'dluh:kolečko') return zaklad(l)
      if (l === 'fix:kolečko:dluh:1') return oprava({ opravene_ids: ['D1'], zmenena_mista: ['apps/a.ts: validuj'] })
      if (l === 'fix:kolečko:dluh:1:test') return oprava({ opravene_ids: ['D1'], testy: testyDluhu(['D1']), zmenena_mista: ['apps/a.test.ts'] })
      return null
    } })
    const s = kontrola(stafeta.volani)
    s.navrat(stafeta.vysledek, { ok: true, vysledek: 'hotovo' })
    const th = s.pocet(/^thermo:kolečko$/, 2, 'první zadání a opakování')
    for (const x of [...th, s.jeden('thermo:kolečko:n2')]) { s.obsahuje(x, veta('thermo-kolecko'), 'podsložku předchůdce'); s.ok(x && x.prompt.split('jen pod podsložku').length === 2, `${x && x.label}: věta o podsložce jednou`) }
    // Doplňovací volání testu je vlastní agent s vlastní podsložkou.
    s.obsahuje(s.jeden('fix:kolečko:dluh:1:test'), veta('fix-kolecko-dluh-1-test'), 'podsložku doplňovacího volání')
    k.chyby.push(...s.chyby.map(c => `opakování a předávka: ${c}`))

    // Načítací agent args a sonda dostupnosti rámec nemají, větu nenesou.
    const nacteni = await spust({ blok: 'blok-kolecko', args: { cwd: CWD, plugin_root: PLUGIN, args_file: 'docs/.kolecko.json' }, odpoved: l => (/^thermo:/.test(l) ? NIC : null) })
    const bezRamce = nacteni.volani.filter(x => /^(args|sonda):/.test(x.label))
    k.ok(bezRamce.length === 2 && bezRamce.every(x => !/scratchpad/.test(x.prompt)), `args a sonda bez věty o scratchpadu: ${bezRamce.map(x => `${x.label}:${/scratchpad/.test(S(x.prompt))}`).join(', ')}`)
    return k.chyby
  },
}
