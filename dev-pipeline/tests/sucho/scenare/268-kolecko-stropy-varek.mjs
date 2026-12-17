// 268 · kolečko · 1.13.0 (spec B2, kontrakt 14): args varky_citelnosti a varky_dluhu (řádek Velikost běhu dokumentu údržby) snižují
// stropy várek, výchozí 5 a 3; 0 ten druh várek nepouští vůbec. Platí v každém režimu, když pole přijdou. Hodnota nad výchozí strop,
// záporná, necelá nebo nečíselná je chyba vstupu a nic se nespustí. Ze souboru kolečka jdou jako čísla (i nula se opíše).
import { argsKolecko, kontrola, oprava, testyDluhu, CWD, PLUGIN, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

// Každý sběr vrátí jednu novou položku a každá várka ji opraví: várky běží, dokud je strop pustí.
const nekonecno = (l, p, o, st) => {
  const c = /^dluh:kolečko:čitelnost(?::(\d+))?$/.exec(l), d = /^dluh:kolečko(?::(\d+))?$/.exec(l)
  if (c) { const n = Number(c[1] || 1); return { celkem: 50, balicky: [{ soubory: [`apps/web/c${n}.tsx`], polozky: [{ id: `D${st.volani.length}`, text: `[řez 02 · E2E] [oprava] čitelnost: Plocha ${n}: popisek CIT-268-${n}`, radek: 100 + n }] }] } }
  if (d) { const n = Number(d[1] || 1); return { celkem: 50, balicky: [{ soubory: [`apps/d${n}.ts`], polozky: [{ id: `D${st.volani.length}`, text: `[řez 02 · api] [oprava] apps/d${n}.ts: vada DLUH-268-${n}`, radek: 200 + n }] }] } }
  if (/^fix:kolečko:dluh čitelnost/.test(l)) { const id = /tvoje nálezy: (D\d+)\./.exec(p)[1]; return oprava({ opravene_ids: [id], zmenena_mista: ['apps/web/c.tsx'] }) }
  if (/^fix:kolečko:dluh/.test(l)) { const id = /tvoje nálezy: (D\d+)\./.exec(p)[1]; return oprava({ opravene_ids: [id], testy: testyDluhu([id]), zmenena_mista: ['apps/d.ts'] }) }
  return null
}
const sbery = b => ({ cit: b.volani.filter(x => /^dluh:kolečko:čitelnost/.test(x.label)).length, dluh: b.volani.filter(x => /^dluh:kolečko(:\d+)?$/.test(x.label)).length })
const beh = extra => spust({ blok: 'blok-kolecko', args: argsKolecko(extra), odpoved: nekonecno })

export default {
  nazev: 'kolečko: varky_citelnosti a varky_dluhu snižují stropy várek, nula várky vypne',
  blok: 'blok-kolecko',
  args: argsKolecko({ varky_citelnosti: 2, varky_dluhu: 1 }),
  odpoved: nekonecno,
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', dluh: { polozek: 1, opraveno: 1, odmitnuto: 0, uz_vyreseno: 0, varek: 1, citelnost: { polozek: 2, opraveno: 2, zbyva: 48 }, bez_testu: 0 } })
    k.rovno(sbery({ volani }), { cit: 2, dluh: 1 }, 'snížené stropy: počet sběrů')
    k.nic(/^dluh:kolečko:čitelnost:3$/, 'třetí várka čitelnosti nad strop 2'); k.nic(/^dluh:kolečko:2$/, 'druhá várka dluhu nad strop 1')
    k.ok(logy.some(l => l === 'stropy várek snížené args: čitelnost nejvýš 2, obecný dluh nejvýš 1'), `log stropů: ${logy.filter(l => /strop/.test(l)).join(' | ')}`)
    k.ok(logy.some(l => /^dluh čitelnost: 2 položek ve 2 várkách, .*\(strop 2 várek\)$/.test(l)), `log čitelnosti se sníženým stropem: ${logy.filter(l => /^dluh čitelnost: 2 položek/.test(l)).join(' | ')}`)

    // Bez polí platí výchozí stropy 5 a 3 (dnešní chování), bez logu o snížení.
    const vychozi = await beh({})
    k.rovno(sbery(vychozi), { cit: 5, dluh: 3 }, 'výchozí stropy: počet sběrů'); k.ok(!vychozi.logy.some(l => /stropy várek snížené/.test(l)), 'výchozí stropy: log snížení')
    // Hodnota rovná výchozímu stropu nic nemění; číslo jako řetězec (opis agenta) platí.
    k.rovno(sbery(await beh({ varky_citelnosti: 5, varky_dluhu: 3 })), { cit: 5, dluh: 3 }, 'stropy rovné výchozím')
    k.rovno(sbery(await beh({ varky_citelnosti: '1', varky_dluhu: ' 2 ' })), { cit: 1, dluh: 2 }, 'čísla jako řetězce')

    // Nula ten druh várek nepouští: žádný sběr toho druhu, druhý druh běží dál.
    const bezCit = await beh({ varky_citelnosti: 0 })
    k.rovno(sbery(bezCit), { cit: 0, dluh: 3 }, 'varky_citelnosti 0'); k.ok(bezCit.logy.some(l => l === 'dluh čitelnost: várky se nepouští (varky_citelnosti 0)'), 'varky_citelnosti 0: log')
    k.ok(!bezCit.volani.some(x => /^fix:kolečko:dluh čitelnost/.test(x.label)), 'varky_citelnosti 0: žádná oprava čitelnosti')
    // Bez sběru čitelnosti blok neví, kolik položek čitelnosti ve follow-ups zbývá: zbyva je null, ne nula (review B4).
    k.rovno(bezCit.vysledek && bezCit.vysledek.dluh && bezCit.vysledek.dluh.citelnost, { polozek: 0, opraveno: 0, zbyva: null }, 'varky_citelnosti 0: zbyva nezjištěno')
    k.ok(bezCit.volani.some(x => x.label === 'závěr:kolečko' && x.prompt.includes('"citelnost":{"polozek":0,"opraveno":0,"zbyva":null}')), 'varky_citelnosti 0: soubor výsledku nese zbyva null')
    const bezDluhu = await beh({ varky_dluhu: 0 })
    k.rovno(sbery(bezDluhu), { cit: 5, dluh: 0 }, 'varky_dluhu 0'); k.rovno(bezDluhu.vysledek && bezDluhu.vysledek.dluh && bezDluhu.vysledek.dluh.citelnost, { polozek: 5, opraveno: 5, zbyva: 45 }, 'varky_dluhu 0: čitelnost změřená'); k.ok(bezDluhu.logy.some(l => l === 'dluh: várky obecného dluhu se nepouští (varky_dluhu 0)'), 'varky_dluhu 0: log')
    const bezOboji = await beh({ varky_citelnosti: 0, varky_dluhu: 0 })
    k.rovno(sbery(bezOboji), { cit: 0, dluh: 0 }, 'obě nuly'); k.navrat(bezOboji.vysledek, { ok: true, vysledek: 'hotovo', dluh: { polozek: 0, opraveno: 0, odmitnuto: 0, uz_vyreseno: 0, varek: 0, citelnost: { polozek: 0, opraveno: 0, zbyva: null }, bez_testu: 0 } })

    // V režimu údržby platí stejně (a log režimu stropy jmenuje).
    const udrzba = await beh({ vize: `${CWD}/docs/udrzba.md`, rezim: 'udrzba', faze: ['dluh', 'bezpecnost'], dluh: 'vse', varky_citelnosti: 0, varky_dluhu: 2 })
    k.rovno(sbery(udrzba), { cit: 0, dluh: 2 }, 'údržba se stropy')
    k.ok(udrzba.logy.some(l => /^režim údržby: .*várek čitelnosti nejvýš 0, obecného dluhu nejvýš 2/.test(l)), 'údržba: log stropů')
    k.ok(udrzba.volani.filter(x => /^review:kolečko:dluh/.test(x.label)).length === 2, 'údržba: review za každou z obou várek')

    // Chyba vstupu: nad výchozí strop, záporné, necelé, nečíselné, pravdivostní hodnota; nic se nespustí.
    for (const [jmeno, extra, re] of [
      ['čitelnost nad strop', { varky_citelnosti: 6 }, /varky_citelnosti: čekáno celé číslo 0 až 5, je „6“/], ['dluh nad strop', { varky_dluhu: 4 }, /varky_dluhu: čekáno celé číslo 0 až 3, je „4“/],
      ['záporné', { varky_dluhu: -1 }, /varky_dluhu: čekáno celé číslo 0 až 3, je „-1“/], ['necelé', { varky_citelnosti: 2.5 }, /varky_citelnosti: čekáno celé číslo 0 až 5, je „2\.5“/],
      ['nečíselné', { varky_dluhu: 'dvě' }, /varky_dluhu: čekáno celé číslo 0 až 3, je „dvě“/], ['pravdivostní hodnota', { varky_citelnosti: true }, /varky_citelnosti: čekáno celé číslo 0 až 5/],
    ]) {
      const b = await beh(extra)
      k.ok(b.vysledek && b.vysledek.ok === false && re.test(S(b.vysledek.duvod)), `${jmeno}: návrat ${JSON.stringify(b.vysledek)}`)
      k.rovno(b.volani.map(x => x.label), [], `${jmeno}: žádné volání`)
    }

    // Ze souboru kolečka: čísla včetně nuly se opíšou přes _pole a _delky; pole, která soubor nemá, agent nevyplňuje (null se zahodí).
    const SOUBOR = { ...argsKolecko({ varky_citelnosti: 0, varky_dluhu: 2 }), rez: 'kolecko' }
    const zeSouboru = { ...SOUBOR, _pole: Object.keys(SOUBOR).sort(), _delky: Object.fromEntries(Object.keys(SOUBOR).map(x => [x, JSON.stringify(SOUBOR[x]).length])) }
    const f = await spust({ blok: 'blok-kolecko', args: { cwd: CWD, plugin_root: PLUGIN, args_file: 'docs/.kolecko.json' }, odpoved: (l, p, o, st) => l === 'args:kolečko' ? zeSouboru : nekonecno(l, p, o, st) })
    const fk = kontrola(f.volani)
    fk.navrat(f.vysledek, { ok: true, vysledek: 'hotovo' })
    fk.pocet(/^args:/, 1, 'jedno načtení (nula není prázdná hodnota)'); fk.pole(fk.jeden('args:kolečko'), ['varky_citelnosti', 'varky_dluhu', 'rezim'], 'ARGS')
    fk.rovno(sbery(f), { cit: 0, dluh: 2 }, 'stropy ze souboru kolečka')
    const BEZ = { ...argsKolecko(), rez: 'kolecko' }
    const bezPoli = await spust({ blok: 'blok-kolecko', args: { cwd: CWD, plugin_root: PLUGIN, args_file: 'docs/.kolecko.json' }, odpoved: (l, p, o, st) => l === 'args:kolečko' ? { ...BEZ, varky_citelnosti: null, varky_dluhu: null, rezim: '', _pole: Object.keys(BEZ).sort() } : nekonecno(l, p, o, st) })
    fk.rovno(sbery(bezPoli), { cit: 5, dluh: 3 }, 'soubor bez polí: výchozí stropy'); fk.ok(bezPoli.volani.filter(x => x.label === 'args:kolečko').length === 1, 'soubor bez polí: null není rozdíl opisu')
    k.chyby.push(...fk.chyby.map(c => `ze souboru: ${c}`))
    return k.chyby
  },
}
