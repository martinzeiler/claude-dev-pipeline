// 394 · kolečko · 1.16.0 seznamy v zadáních celé: jeden balíček smí nést celou várku dluhu (40 položek po 600 znacích s místem) a zadání opravy
// i doplnění testu nese každou z nich. Ořez spojeného textu na 4 000 znaků nechal agentovi od sedmé položky jen identifikátor, který
// ve follow-ups není. Položka delší než strop textu končí výpustkou.
import { argsKolecko, kontrola, oprava } from '../stuby.mjs'

const N = 40
const text = i => `[řez 03 · api] [oprava] apps/a.ts: DLUH-394-${i} ${'v'.repeat(540)} konec-${i}`
const MISTO = `apps/a.ts: ${'m'.repeat(180)}`
const DLOUHA = `[řez 03 · api] [oprava] apps/a.ts: DLOUHA-394 ${'w'.repeat(900)}`

export default {
  nazev: 'kolečko: plná várka dluhu v jednom balíčku se do zadání vejde celá',
  blok: 'blok-kolecko',
  args: argsKolecko(),
  odpoved(label) {
    if (label === 'dluh:kolečko') return { celkem: N, balicky: [{ soubory: ['apps/a.ts'], polozky: Array.from({ length: N }, (_, i) => ({ id: `D${i + 1}`, text: i + 1 === N ? DLOUHA : text(i + 1), misto: MISTO, radek: i + 3 })) }] }
    if (label === 'fix:kolečko:dluh:1') return oprava({ opraveno: N, opravene_ids: Array.from({ length: N }, (_, i) => `D${i + 1}`), testy: [] })
    return null
  },
  over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true })
    const zadani = [k.jeden('fix:kolečko:dluh:1'), k.jeden('fix:kolečko:dluh:1:test')]
    for (const z of zadani) {
      for (let i = 1; i < N; i++) k.obsahuje(z, `D${i}: ${text(i)}`, `položka D${i} celá`)
      k.obsahuje(z, `D${N}: ${DLOUHA.slice(0, 599)}…`, 'dlouhá položka s výpustkou')
      k.neobsahuje(z, 'dalších položek nad strop zadání', 'plná várka strop nepřekročí')
    }
    k.obsahuje(zadani[0], `konec-1 [místo: ${MISTO}]`, 'místo položky')
    return k.chyby
  },
}
