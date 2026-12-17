// 317 · PRD · 1.13.0 (spec E1): hláška rozdílu opisu args nese u „jiný obsah“ očekávanou délku pole (ze _delky souboru) a délku vrácenou
// načítacím agentem, obě jako délku kompaktního JSON; dřív jmenovala jen pole. Délky nese log prvního rozdílu i důvod návratu, když
// opis nesedí ani napodruhé; správný opis napodruhé projde.
import { argsPrd, kontrola, CWD, PLUGIN } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const MAPA = 'MAPA-VIZE-317: Proč 1–20 · Cíle 21–60 · Mantinely 61–90'
const ZKRACENA = 'MAPA-VIZE-317: Proč 1–20'
const SOUBOR = { ...argsPrd({ rez: '05', mapa_vize: MAPA, rozhodnuti_majitele: ['Okno nasazení posunuto na noc'] }) }
const zeSouboru = { ...SOUBOR, _pole: Object.keys(SOUBOR).sort(), _delky: Object.fromEntries(Object.keys(SOUBOR).map(x => [x, JSON.stringify(SOUBOR[x]).length])) }
const VOLANI = { cwd: CWD, plugin_root: PLUGIN, rez: 5, args_file: 'docs/.prd-05.json' }
const CEKANO = JSON.stringify(MAPA).length, VRACENO = JSON.stringify(ZKRACENA).length

export default {
  nazev: 'PRD: hláška rozdílu opisu nese očekávanou a vrácenou délku',
  blok: 'blok-prd',
  args: VOLANI,
  odpoved: l => l === 'args:řez 05' ? { ...zeSouboru, mapa_vize: ZKRACENA } : null,
  async over(v, volani, logy) {
    const k = kontrola(volani)
    const HLASKA = `chybí: –; navíc: –; jiný obsah: mapa_vize (čekáno ${CEKANO} znaků, vráceno ${VRACENO})`
    k.navrat(v, { ok: false, rez: '05', duvod: `args_file: opis nesedí (${HLASKA})` })
    k.rovno(volani.map(x => x.label), ['args:řez 05', 'args:řez 05'], 'dvě načtení, nic dalšího')
    k.ok(logy.some(l => l === `args:řez 05: opis nesedí (${HLASKA}), načítám znovu`), `log prvního rozdílu: ${logy.filter(l => /opis nesedí/.test(l)).join(' | ')}`)
    k.obsahuje(volani[1], 'jiný obsah než v souboru měla pole: mapa_vize.', 'pokyn v druhém načtení jmenuje pole jako dřív')
    k.ok(CEKANO > VRACENO, 'fixtura: zkrácené pole je kratší')

    // Dvě pole s jiným obsahem (kratší a delší): každé se svými délkami; správný opis napodruhé projde.
    const DELSI = ['Okno nasazení posunuto na noc a navíc dopsaná věta']
    const dve = await spust({ blok: 'blok-prd', args: VOLANI, odpoved: (l, p, o, st) => l !== 'args:řez 05' ? null : st.pocty[l] === 1 ? { ...zeSouboru, mapa_vize: ZKRACENA, rozhodnuti_majitele: DELSI } : zeSouboru })
    const d = kontrola(dve.volani)
    d.navrat(dve.vysledek, { ok: true, rez: '05' })
    const log = dve.logy.find(l => /opis nesedí/.test(l)) || ''
    d.ok(log.includes(`mapa_vize (čekáno ${CEKANO} znaků, vráceno ${VRACENO})`) && log.includes(`rozhodnuti_majitele (čekáno ${JSON.stringify(SOUBOR.rozhodnuti_majitele).length} znaků, vráceno ${JSON.stringify(DELSI).length})`), `log se dvěma poli: ${log}`)
    d.obsahuje(d.jeden('prd:řez 05'), MAPA, 'správný opis z druhého načtení')
    k.chyby.push(...d.chyby.map(c => `dvě pole: ${c}`))
    return k.chyby
  },
}
