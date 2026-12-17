// 262 · kolečko · 1.13.0 (spec E1): hláška rozdílu opisu args nese u „jiný obsah“ očekávanou délku pole (ze _delky souboru) a délku
// vrácenou načítacím agentem, obě jako délku kompaktního JSON. Z rozdílu je vidět, jestli agent pole zkrátil, nebo dopsal; dřív hláška
// jmenovala jen pole. Délky nese log prvního rozdílu i důvod návratu, když opis nesedí ani napodruhé.
import { argsKolecko, kontrola, CWD, PLUGIN, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const NE_CILE = 'Žádná nová funkce; žádná změna kontraktu API; ceník zůstává, jak je. NE-CILE-262'
const ZKRACENE = 'Žádná nová funkce; žádná změna kontraktu'
const SOUBOR = { ...argsKolecko({ ne_cile: NE_CILE, rozhodnuti_majitele: ['Okno nasazení posunuto na noc'] }), rez: 'kolecko' }
const zeSouboru = { ...SOUBOR, _pole: Object.keys(SOUBOR).sort(), _delky: Object.fromEntries(Object.keys(SOUBOR).map(x => [x, JSON.stringify(SOUBOR[x]).length])) }
const CEKANO = JSON.stringify(NE_CILE).length, VRACENO = JSON.stringify(ZKRACENE).length
const VOLANI = { cwd: CWD, plugin_root: PLUGIN, args_file: 'docs/.kolecko.json' }

export default {
  nazev: 'kolečko: hláška rozdílu opisu nese očekávanou a vrácenou délku',
  blok: 'blok-kolecko',
  args: VOLANI,
  // Opis nesedí ani napodruhé: pole ne_cile je pokaždé zkrácené.
  odpoved: l => l === 'args:kolečko' ? { ...zeSouboru, ne_cile: ZKRACENE } : null,
  async over(v, volani, logy) {
    const k = kontrola(volani)
    const HLASKA = `chybí: nic; navíc: nic; jiný obsah: ne_cile (čekáno ${CEKANO} znaků, vráceno ${VRACENO})`
    k.ok(v && v.ok === false, `návrat: ${JSON.stringify(v)}`)
    k.rovno(v && v.duvod, `args_file: opis nesedí (${HLASKA})`, 'důvod návratu s délkami')
    k.rovno(volani.map(x => x.label), ['args:kolečko', 'args:kolečko'], 'dvě načtení, nic dalšího')
    k.ok(logy.some(l => l === `blok-kolecko: opis args nesedí se _pole (${HLASKA}), načítám znovu`), `log prvního rozdílu: ${logy.filter(l => /opis args nesedí/.test(l)).join(' | ')}`)
    k.ok(logy.some(l => l.includes(`opis nesedí ani napodruhé (${HLASKA})`)), 'log druhého rozdílu')
    k.ok(CEKANO > VRACENO, 'fixtura: zkrácené pole je kratší')
    // Zadání druhého načtení jmenuje pole jako dřív.
    k.obsahuje(volani[1], 'jiný obsah než v souboru měla pole: ne_cile', 'pokyn v druhém načtení')

    // Dvě pole s jiným obsahem (jedno kratší, jedno delší): každé se svými délkami; správný opis napodruhé projde.
    const DELSI = ['Okno nasazení posunuto na noc a navíc dopsaná věta']
    const dve = await spust({ blok: 'blok-kolecko', args: VOLANI, odpoved: (l, p, o, st) => {
      if (l !== 'args:kolečko') return null
      return st.pocty[l] === 1 ? { ...zeSouboru, ne_cile: ZKRACENE, rozhodnuti_majitele: DELSI } : zeSouboru
    } })
    const d = kontrola(dve.volani)
    d.navrat(dve.vysledek, { ok: true, vysledek: 'hotovo' })
    const log = dve.logy.find(l => /opis args nesedí se _pole/.test(l)) || ''
    d.ok(log.includes(`ne_cile (čekáno ${CEKANO} znaků, vráceno ${VRACENO})`) && log.includes(`rozhodnuti_majitele (čekáno ${JSON.stringify(SOUBOR.rozhodnuti_majitele).length} znaků, vráceno ${JSON.stringify(DELSI).length})`), `log se dvěma poli: ${log}`)
    d.obsahuje(d.jeden('thermo:kolečko'), 'NE-CILE-262', 'správný opis z druhého načtení')
    k.chyby.push(...d.chyby.map(c => `dvě pole: ${c}`))

    // Chybějící a navíc vrácené pole délky nenesou (není co porovnat): hláška jako dřív.
    const { runbook, ...bezRunbooku } = zeSouboru
    const chybi = await spust({ blok: 'blok-kolecko', args: VOLANI, odpoved: l => l === 'args:kolečko' ? { ...bezRunbooku, vymyslene: 'x' } : null })
    k.ok(chybi.vysledek && chybi.vysledek.ok === false && S(chybi.vysledek.duvod) === 'args_file: opis nesedí (chybí: runbook; navíc: vymyslene)', `chybí a navíc: ${JSON.stringify(chybi.vysledek)}`)
    return k.chyby
  },
}
