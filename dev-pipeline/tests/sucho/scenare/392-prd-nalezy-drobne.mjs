// 392 · PRD · 1.16.0 značka DROBNÉ: vada, na které stavba neselže, je jen v reportu. Kontrola, která ji přesto vrátí v nalezy_ids
// nebo kvůli ní dá needs-fixes, nezmění verdikt, počty, delta kolo ani hypotézy stavby. Zapracování ji opraví, jen když běží kvůli něčemu
// jinému: samotné DROBNÉ ho nespustí. DROBNÉ, které kontrola zároveň počítá jako blokující, zůstává blokující. Obojí řekne log.
import { argsPrd, casti, kontrola, stub, prdCasti, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const REP = kolo => `${CWD}/docs/reviews/rez-05-prd-check-kolo-${kolo}.md`
const check = (kolo, extra) => ({ verdikt: 'needs-fixes', nalezu: 0, blokujicich: 0, osy: ['C'], report_path: REP(kolo), nalezy_ids: [], ...extra })
const PRILEZITOST = 'nálezy DROBNÉ z téhož reportu oprav při té příležitosti'
const FIX = 'prd-fix:řez 05', DELTA = 'prd-check:řez 05:2'

export default {
  nazev: 'PRD: DROBNÉ jen v reportu, zapracování a deltu nespustí',
  blok: 'blok-prd',
  args: argsPrd(),
  // Hlavní běh: dva blokující nálezy a dvě DROBNÉ mezi identifikátory i v počtu; delta vrátí jedno nové DROBNÉ jako needs-fixes.
  odpoved(label) {
    if (label === 'prd-check:řez 05:1') return check(1, { nalezu: 4, blokujicich: 2, nalezy_ids: ['N1', 'N2', 'D1', 'D2'] })
    if (label === DELTA) return check(2, { nalezu: 1, nalezy_ids: ['D3'] })
    return null
  },
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true })
    const fk = k.jeden(FIX)
    k.obsahuje(fk, `(nálezy N1, N2; ${PRILEZITOST})`, 'zapracování: nálezy bez DROBNÝCH a pokyn opravit je při té příležitosti')
    const d = k.jeden(DELTA)
    k.obsahuje(d, 'blokující nálezy kola 1 (N1, N2):', 'delta jen nad blokujícími')
    k.obsahuje(d, 'zapiš jen do reportu jako DROBNÉ (D1, D2, …) s navrženým zněním: do počtů, nalezy_ids ani verdiktu nepatří', 'pravidlo i v deltě')
    k.ok(v && v.kontrola && v.kontrola.verdikt === 'ready' && v.kontrola.nalezu === 0 && v.kontrola.drobnych === 1, `kontrola po deltě s jediným DROBNÝM: ${JSON.stringify(v && v.kontrola)}`)
    k.ok(v && v.stavba && !v.stavba.hypotezy, `hypotézy stavby bez DROBNÝCH: ${JSON.stringify(v && v.stavba && v.stavba.hypotezy)}`)
    k.ok(logy.some(l => /prd-check 1: needs-fixes, 2 nálezů, 2 blokujících; DROBNÝCH 2 zůstává jen v reportu$/.test(l)), `log kola 1: ${logy.filter(l => /prd-check 1/.test(l)).join(' | ')}`)

    // Samotné DROBNÉ: ať je kontrola vrátí v identifikátorech, nebo jen kvůli nim dá needs-fixes, nic se nezapracuje.
    for (const [jmeno, extra] of [['v identifikátorech', { nalezu: 2, nalezy_ids: ['D1', 'D2'] }], ['jen ve verdiktu', {}]]) {
      const b = await spust({ blok: 'blok-prd', args: argsPrd(), odpoved: l => l === 'prd-check:řez 05:1' ? check(1, extra) : null })
      k.navrat(b.vysledek, { ok: true })
      k.ok(!b.volani.some(x => x.label === FIX || x.label === DELTA), `samotné DROBNÉ ${jmeno}: ${b.volani.map(x => x.label).join(', ')}`)
      k.ok(b.vysledek && b.vysledek.kontrola && b.vysledek.kontrola.verdikt === 'ready', `samotné DROBNÉ ${jmeno}, verdikt: ${JSON.stringify(b.vysledek && b.vysledek.kontrola)}`)
    }
    // Rozpor počtu a značky: platí přísnější, i když kontrola sama řekla ready. Dvě blokující, z toho jedno D, pustí i deltu.
    for (const [jmeno, extra, nalezy] of [
      ['jediné D', { nalezu: 1, blokujicich: 1, nalezy_ids: ['D1'] }, 'D1'],
      ['D s verdiktem ready', { verdikt: 'ready', nalezu: 1, blokujicich: 1, nalezy_ids: ['D1'] }, 'D1'],
      ['N a D', { nalezu: 2, blokujicich: 2, nalezy_ids: ['N1', 'D1'] }, 'N1, D1'],
    ]) {
      const b = await spust({ blok: 'blok-prd', args: argsPrd(), odpoved: l => l === 'prd-check:řez 05:1' ? check(1, extra) : null })
      const kr = kontrola(b.volani); kr.navrat(b.vysledek, { ok: true })
      kr.obsahuje(kr.jeden(FIX), `(nálezy ${nalezy}; `, `rozpor, ${jmeno}`)
      kr.ok(b.volani.some(x => x.label === DELTA) === (extra.blokujicich === 2), `rozpor, ${jmeno}, delta: ${b.volani.map(x => x.label).join(', ')}`)
      kr.ok(b.logy.some(l => l.includes(`prd-check 1: needs-fixes, ${extra.nalezu} nálezů, ${extra.blokujicich} blokujících; rozpor (blokujících ${extra.blokujicich}, bez značky D jen ${extra.blokujicich - 1}: D1 zůstává nálezem)`)), `rozpor, ${jmeno}, log: ${b.logy.filter(l => /prd-check 1/.test(l)).join(' | ')}`)
      k.chyby.push(...kr.chyby)
    }
    // needs-fixes bez identifikátorů, ale s počtem nálezů, zůstává nálezem (kontrola identifikátory zapomněla).
    const bezId = await spust({ blok: 'blok-prd', args: argsPrd(), odpoved: l => l === 'prd-check:řez 05:1' ? check(1, { nalezu: 1, blokujicich: 1 }) : null })
    const kb = kontrola(bezId.volani); kb.obsahuje(kb.jeden(FIX), '(nálezy všechny; ', 'nález bez identifikátoru'); k.chyby.push(...kb.chyby)

    // Zapracování, které běží kvůli Kontraktu a řádku části, dostane DROBNÉ i z reportů s verdiktem ready.
    const DELENI = casti([['K1'], ['K2']])
    const s = await spust({ blok: 'blok-prd', args: argsPrd(), odpoved(l) {
      if (l === 'prd:řez 05') return stub(l, { casti: DELENI, kontrakt_potreba: true, odhad_radku: 1400 })
      if (l === 'prd-část:řez 05:K1') return stub(l, { prd_path: prdCasti('K1'), kontrakt_doplnit: ['typ Faktura'] })
      if (l === FIX) return stub(l, { casti: DELENI, kontrakt_potreba: true, zmenena_mista: ['Kontrakt: typ Faktura'] })
      return null
    } })
    const ks = kontrola(s.volani)
    ks.obsahuje(ks.jeden(FIX), `(jen ${PRILEZITOST}, když v něm jsou)`, 'kostra běží kvůli Kontraktu')
    ks.obsahuje(ks.jeden(`${FIX}:část K2`), `(jen ${PRILEZITOST}, když v něm jsou)`, 'část běží kvůli změně kostry')
    k.chyby.push(...ks.chyby.map(x => `s částmi: ${x}`))
    return k.chyby
  },
}
