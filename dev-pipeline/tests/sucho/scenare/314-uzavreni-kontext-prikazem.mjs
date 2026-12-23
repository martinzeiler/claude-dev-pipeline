// 314 · stavba · 1.13.0 (spec E11): kontext řezu neskládá agent uzavření ručně (spletl se), zadání nese příkaz
// `bash <plugin_root>/scripts/co-dela.sh --kontext-rezu NN` spouštěný v kořeni projektu a pole kontext je jeho jediný řádek beze změny.
// Platí pro běžné uzavření i režim selhání, i pro řez s písmenem; bez plugin_root zadání skript jmenuje slovy. Čísla předávek do journalu
// zůstávají. Návrat bloku nese řádek, jak ho uzavření vrátilo.
import { argsStavby, kontrola, stub, CWD, PLUGIN } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const RADEK = 'kontext řezu 05: implement 212 k · review 96 k · compactů 0 · předávky 1 · čtení medián 38 kB'
const veta = (prikaz, nn = '05') => `Pole kontext neskládej sám: v ${CWD} spusť \`bash ${prikaz} --kontext-rezu ${nn}\` a jediný řádek jeho výstupu vrať v poli kontext beze změny; když příkaz selže, nech pole prázdné.`

export default {
  nazev: 'uzavření: pole kontext je výstup příkazu co-dela.sh --kontext-rezu',
  blok: 'blok-stavby',
  args: argsStavby(),
  odpoved: l => l === 'uzavření:řez 05' ? stub(l, { kontext: RADEK }) : null,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', kontext: RADEK })
    const uz = k.jeden('uzavření:řez 05')
    k.obsahuje(uz, veta(`${PLUGIN}/scripts/co-dela.sh`), 'příkaz pro pole kontext')
    k.neobsahuje(uz, 'v poli kontext vrať jen nejvyšší hodnotu', 'ruční skládání kontextu')
    k.obsahuje(uz, 'předávky bloku stavby: 0 (ze zadání)', 'číslo předávek bloku do journalu'); k.obsahuje(uz, 'obě čísla předávek zapiš do journalu s popiskem', 'čísla předávek do journalu zůstávají')
    // Do journalu jde týž řádek: zadání po agentovi nechce druhé, ruční počítání z docs/.kontext.jsonl.
    k.obsahuje(uz, 'řádek kontextu řezu z příkazu níže beze změny', 'řádek kontextu do journalu'); k.neobsahuje(uz, 'z docs/.kontext.jsonl', 'ruční počítání kontextu pro journal')
    k.ok(uz && /výstup příkazu ze zadání \(co-dela\.sh --kontext-rezu\) beze změny, jeden řádek/.test(uz.schema.properties.kontext.description), `popis pole kontext: ${uz && uz.schema.properties.kontext.description}`)

    // Režim selhání nese týž příkaz.
    const sel = await spust({ blok: 'blok-stavby', args: argsStavby({ max_pokusu: 1 }), odpoved: l => (l === 'implement:řez 05:1' ? stub(l, { stav: 'selhalo', souhrn: 'spadlo', follow_ups: ['FU-314'] }) : null) })
    const s = kontrola(sel.volani)
    s.obsahuje(s.jeden('uzavření:řez 05:selhání'), veta(`${PLUGIN}/scripts/co-dela.sh`), 'příkaz v režimu selhání')
    k.chyby.push(...s.chyby.map(x => `selhání: ${x}`))
    // Řez s písmenem a volání bez plugin_root.
    const pismeno = await spust({ blok: 'blok-stavby', args: argsStavby({ rez: '21a', prd_path: `${CWD}/docs/prd/rez-21a-sucho.md` }), odpoved: () => null })
    const p = kontrola(pismeno.volani)
    p.obsahuje(p.jeden('uzavření:řez 21a'), veta(`${PLUGIN}/scripts/co-dela.sh`, '21a'), 'příkaz s číslem řezu s písmenem')
    k.chyby.push(...p.chyby.map(x => `řez s písmenem: ${x}`))
    const bez = await spust({ blok: 'blok-stavby', args: argsStavby({ plugin_root: '' }), odpoved: () => null })
    const b = kontrola(bez.volani)
    b.obsahuje(b.jeden('uzavření:řez 05'), veta('scripts/co-dela.sh pluginu dev-pipeline'), 'příkaz bez plugin_root')
    k.chyby.push(...b.chyby.map(x => `bez plugin_root: ${x}`))
    return k.chyby
  },
}
