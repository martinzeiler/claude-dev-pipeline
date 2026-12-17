// 316 · stavba · 1.13.0 (spec E1): opis args agentem je křehký. (1) Návrat načtení bez pole rez blok dřív četl jako soubor cizího řezu
// a nic nespustil; teď načte jednou znovu a teprve návrat bez rez i napodruhé (nebo s jiným číslem) hlásí cizí řez. Schéma ARGS má
// povinné cwd a rez jako blok PRD. (2) Hláška rozdílu opisu nese u „jiný obsah“ očekávanou délku pole (ze _delky) a délku vrácenou.
import { argsStavby, kontrola, CWD, PLUGIN, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const NE_CILE = 'Žádná nová funkce; žádná změna kontraktu API; ceník zůstává, jak je. NE-CILE-316'
const ZKRACENE = 'Žádná nová funkce; žádná změna kontraktu'
const SOUBOR = { ...argsStavby({ ne_cile: NE_CILE, rozhodnuti_majitele: ['Okno nasazení posunuto na noc'] }), rez: '05' }
const zeSouboru = { ...SOUBOR, _pole: Object.keys(SOUBOR).sort(), _delky: Object.fromEntries(Object.keys(SOUBOR).map(x => [x, JSON.stringify(SOUBOR[x]).length])) }
const { rez: _, ...bezRez } = zeSouboru
const VOLANI = { cwd: CWD, plugin_root: PLUGIN, rez: 5, args_file: 'docs/.stavba-05.json' }
const CEKANO = JSON.stringify(NE_CILE).length, VRACENO = JSON.stringify(ZKRACENE).length

export default {
  nazev: 'args stavby: návrat bez rez se jednou zopakuje, hláška rozdílu nese délky',
  blok: 'blok-stavby',
  args: VOLANI,
  // Napoprvé návrat bez rez, napodruhé celý.
  odpoved: (l, p, o, st) => l === 'args:řez 05' ? (st.pocty[l] === 1 ? bezRez : zeSouboru) : null,
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, rez: '05', vysledek: 'hotovo' })
    const a = k.pocet(/^args:řez 05$/, 2, 'načtení a jedno zopakování')
    k.obsahuje(a[1], 'Minulý návrat nenesl pole rez: opiš ze souboru všechna pole včetně rez.', 'pokyn v druhém načtení')
    k.rovno(a[0] && a[0].povinne, ['cwd', 'rez'], 'schéma ARGS: povinné cwd a rez')
    k.obsahuje(a[0], 'Když soubor chybí nebo není platný JSON, vyplň jen cwd, rez a chyba s důvodem.', 'chybový návrat s povinnými poli')
    k.ok(logy.some(l => /nevrátilo pole rez, načítám znovu/.test(l)), 'log zopakování')
    k.obsahuje(k.jeden('implement:řez 05:1'), 'NE-CILE-316', 'args z druhého načtení došly agentům')

    // Bez rez i napodruhé: teprve teď cizí řez, nic se nespustí.
    const dvakrat = await spust({ blok: 'blok-stavby', args: VOLANI, odpoved: l => l === 'args:řez 05' ? bezRez : null })
    k.navrat(dvakrat.vysledek, { ok: false, duvod: 'args_file patří řezu ?' })
    k.rovno(dvakrat.volani.map(x => x.label), ['args:řez 05', 'args:řez 05'], 'bez rez dvakrát: dvě načtení, nic dalšího')
    // Soubor opravdu cizího řezu se neopakuje.
    const cizi = await spust({ blok: 'blok-stavby', args: VOLANI, odpoved: l => l === 'args:řez 05' ? { ...zeSouboru, rez: '07' } : null })
    k.navrat(cizi.vysledek, { ok: false, duvod: 'args_file patří řezu 07' })
    k.rovno(cizi.volani.map(x => x.label), ['args:řez 05'], 'cizí řez: jedno načtení')

    // Hláška rozdílu s délkami: pole zkrácené pokaždé.
    const HLASKA = `chybí: nic; navíc: nic; jiný obsah: ne_cile (čekáno ${CEKANO} znaků, vráceno ${VRACENO})`
    const zkr = await spust({ blok: 'blok-stavby', args: VOLANI, odpoved: l => l === 'args:řez 05' ? { ...zeSouboru, ne_cile: ZKRACENE } : null })
    k.navrat(zkr.vysledek, { ok: false, duvod: `args_file: opis nesedí (${HLASKA})` })
    k.ok(zkr.logy.some(l => l === `blok-stavby: opis args nesedí se _pole (${HLASKA}), načítám znovu`), `log prvního rozdílu: ${zkr.logy.filter(l => /opis args nesedí/.test(l)).join(' | ')}`)
    k.ok(zkr.logy.some(l => l.includes(`opis nesedí ani napodruhé (${HLASKA})`)), 'log druhého rozdílu')
    k.ok(zkr.volani[1] && zkr.volani[1].prompt.includes('jiný obsah než v souboru měla pole: ne_cile.'), 'zadání druhého načtení jmenuje pole jako dřív')
    k.ok(CEKANO > VRACENO, 'fixtura: zkrácené pole je kratší')
    // Chybějící a navíc vrácené pole délky nenesou.
    const { runbook, ...bezRunbooku } = zeSouboru
    const chybi = await spust({ blok: 'blok-stavby', args: VOLANI, odpoved: l => l === 'args:řez 05' ? { ...bezRunbooku, vymyslene: 'x' } : null })
    k.ok(chybi.vysledek && S(chybi.vysledek.duvod) === 'args_file: opis nesedí (chybí: runbook; navíc: vymyslene)', `chybí a navíc: ${JSON.stringify(chybi.vysledek)}`)
    return k.chyby
  },
}
