// 250 · kolečko · 1.13.0 (spec B1, kontrakt 6 a 12): rozsah vlny dluhu. S dluh „beh“ nesou zadání obou sběrů (čitelnost i obecný dluh,
// i v další várce) volbu --od-commitu <hash> a větu, že starší položky se nesbírají; s „vse“ a bez pole dluh je zadání jako dřív.
// „beh“ bez platného od_commitu a neznámá hodnota dluh jsou chyba vstupu: nic se nespustí (sběr naslepo by vzal dluh všech vizí).
import { argsKolecko, kontrola, CWD, PLUGIN, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const HASH = '0a1b2c3d4e5f60718293a4b5c6d7e8f901234567'
const P1 = '[řez 02 · api] [oprava] apps/a.ts: chybí validace DLUH-250-1'
const C1 = '[řez 02 · E2E] [oprava] čitelnost: Přehled: částka bez měny CIT-250-1'
const sbery = l => {
  if (l === 'dluh:kolečko:čitelnost') return { celkem: 1, balicky: [{ soubory: ['apps/web/prehled.tsx'], polozky: [{ id: 'D1', text: C1, radek: 4 }] }] }
  if (l === 'dluh:kolečko') return { celkem: 1, balicky: [{ soubory: ['apps/a.ts'], polozky: [{ id: 'D2', text: P1, radek: 9 }] }] }
  return null
}
const OD = `--od-commitu ${HASH}`
const JEN_BEH = 'volba --od-commitu vrací jen položky zapsané do follow-ups od začátku tohoto běhu; starší položky nesbírej ani jinou cestou'

export default {
  nazev: 'kolečko: dluh „beh“ sbírá jen položky od commitu startu běhu',
  blok: 'blok-kolecko',
  args: argsKolecko({ dluh: 'beh', od_commitu: HASH }),
  odpoved: sbery,
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo' })
    // Oba sběry i jejich druhé várky nesou volbu a větu o rozsahu; příkaz je jinak stejný jako dřív.
    const c1 = k.jeden('dluh:kolečko:čitelnost'), c2 = k.jeden('dluh:kolečko:čitelnost:2'), d1 = k.jeden('dluh:kolečko'), d2 = k.jeden('dluh:kolečko:2')
    for (const s of [c1, c2]) { k.obsahuje(s, `python3 ${PLUGIN}/scripts/follow-ups.py ${CWD} --osud oprava --text 'čitelnost:' ${OD} --json`, 'sběr čitelnosti s --od-commitu'); k.obsahuje(s, `řezů tohoto běhu i kolečka (${JEN_BEH})`, 'věta o rozsahu běhu') }
    for (const s of [d1, d2]) { k.obsahuje(s, `python3 ${PLUGIN}/scripts/follow-ups.py ${CWD} --osud oprava ${OD} --json`, 'obecný sběr s --od-commitu'); k.obsahuje(s, `[oprava] z jeho výstupu (${JEN_BEH})`, 'věta o rozsahu běhu'); k.neobsahuje(s, 'napříč všemi řezy', 'sběr napříč řezy při rozsahu běhu') }
    k.obsahuje(d2, 'kromě položek na řádcích 4, 9 (vzala je dřívější várka)', 'vynechané řádky v další várce')
    k.ok(logy.some(l => l === `dluh: rozsah běhu, sběry berou jen položky follow-ups zapsané od commitu ${HASH}`), `log rozsahu: ${logy.filter(l => /^dluh: rozsah/.test(l)).join(' | ')}`)
    // Stropy várek zůstávají: zadání dál bere nejvýš 40 položek.
    k.obsahuje(d1, 'Vyber prvních nejvýš 40', 'strop várky')

    // „vse“ i chybějící pole dluh: zadání sběrů bez volby, beze slova o rozsahu běhu (dnešní chování, ruční spuštění mimo běh).
    for (const [jmeno, extra] of [['vse', { dluh: 'vse', od_commitu: HASH }], ['bez pole', {}]]) {
      const b = await spust({ blok: 'blok-kolecko', args: argsKolecko(extra), odpoved: sbery })
      const m = kontrola(b.volani)
      m.navrat(b.vysledek, { ok: true, vysledek: 'hotovo' })
      const sc = m.jeden('dluh:kolečko:čitelnost'), sd = m.jeden('dluh:kolečko')
      m.obsahuje(sc, `--osud oprava --text 'čitelnost:' --json`, 'sběr čitelnosti bez volby'); m.obsahuje(sc, 'vady čitelnosti z E2E všech řezů i kolečka;', 'čitelnost všech řezů')
      m.obsahuje(sd, `python3 ${PLUGIN}/scripts/follow-ups.py ${CWD} --osud oprava --json`, 'obecný sběr bez volby'); m.obsahuje(sd, '[oprava] napříč všemi řezy a sekcemi', 'sběr napříč řezy')
      m.ok(!b.volani.some(x => /--od-commitu|od začátku tohoto běhu/.test(x.prompt)), 'zadání s volbou --od-commitu nebo větou o rozsahu běhu')
      m.ok(!b.logy.some(l => /^dluh: rozsah běhu/.test(l)), 'log rozsahu běhu')
      k.chyby.push(...m.chyby.map(c => `${jmeno}: ${c}`))
    }

    // Chyba vstupu: „beh“ bez od_commitu, s neplatným hashem a neznámá hodnota dluh; nic se nespustí.
    for (const [jmeno, extra, re] of [
      ['beh bez od_commitu', { dluh: 'beh' }, /dluh „beh“ vyžaduje od_commitu .*pole chybí/],
      ['beh s neplatným hashem', { dluh: 'beh', od_commitu: 'main; rm -rf' }, /dluh „beh“ vyžaduje od_commitu .*je „main; rm -rf“/],
      ['neznámá hodnota', { dluh: 'vize', od_commitu: HASH }, /dluh: neznámá hodnota „vize“ \(platí beh, vse\)/],
    ]) {
      const b = await spust({ blok: 'blok-kolecko', args: argsKolecko(extra), odpoved: sbery })
      k.ok(b.vysledek && b.vysledek.ok === false && re.test(S(b.vysledek.duvod)), `${jmeno}: návrat ${JSON.stringify(b.vysledek)}`)
      k.rovno(b.volani.map(x => x.label), [], `${jmeno}: žádné volání`)
      k.ok(b.logy.some(l => /– nic se nespustilo$/.test(l)), `${jmeno}: log chyby vstupu`)
    }

    // Ze souboru kolečka: pole dluh a od_commitu se opíšou přes _pole a _delky jako ostatní.
    const SOUBOR = { ...argsKolecko({ dluh: 'beh', od_commitu: HASH }), rez: 'kolecko' }
    const zeSouboru = { ...SOUBOR, _pole: Object.keys(SOUBOR).sort(), _delky: Object.fromEntries(Object.keys(SOUBOR).map(x => [x, JSON.stringify(SOUBOR[x]).length])) }
    const f = await spust({ blok: 'blok-kolecko', args: { cwd: CWD, plugin_root: PLUGIN, args_file: 'docs/.kolecko.json' }, odpoved: l => l === 'args:kolečko' ? zeSouboru : sbery(l) })
    const fk = kontrola(f.volani)
    fk.navrat(f.vysledek, { ok: true, vysledek: 'hotovo' })
    fk.pocet(/^args:/, 1, 'jedno načtení')
    fk.pole(fk.jeden('args:kolečko'), ['dluh', 'od_commitu'], 'ARGS')
    fk.obsahuje(fk.jeden('dluh:kolečko'), OD, 'volba ze souboru kolečka')
    k.chyby.push(...fk.chyby.map(c => `ze souboru: ${c}`))
    return k.chyby
  },
}
