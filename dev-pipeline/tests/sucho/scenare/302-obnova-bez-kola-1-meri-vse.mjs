// 302 · stavba · 1.13.0 (spec E14): kdy obnova po zastavení na nasazení opravy po E2E dál měří celé kolo 1. Bez souboru zastavení
// (obnova-stav verdikty nevrátí) běží po nasazení e2e kolo 1 nad všemi kritérii, živě: cache vrací jen volání před deployem. Stejně
// při bez_cache, když kolo 1 v souboru patří jinému pokusu, než do kterého obnova míří, a když seznamy kritérií nesedí s počtem celkem
// (opis agentem ztratil položku). Log pokaždé jmenuje důvod.
import { argsStavby, kontrola, stub, e2ePass, oprava, souborZastaveni, obnovaStavZeSouboru } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const Z = 'ZNACKA-302'
const FAIL = e2ePass(8, { vysledek: 'fail', pass: 7, fail: 1, fail_kriteria: [{ kriterium: 'AK3 Automat výmazu', selhani: '500 na /zbytky' }] })

export default {
  nazev: 'obnova bez verdiktů kola 1 měří všechna kritéria',
  blok: 'blok-stavby',
  args: argsStavby(),
  odpoved(label) {
    if (label === 'e2e:řez 05:1') return FAIL
    if (label === 'fix-e2e:řez 05:1') return oprava({ zmenena_mista: ['apps/sucho/automat.ts: spust'] })
    if (label === 'deploy:řez 05:2') return stub(label, { stav: 'odlozeno', nejdriv: '2026-10-07T02:30:00+02:00', duvod: 'zakázané okno', commit: '' })
    return null
  },
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'zastaveno', faze: 'deploy-odklad' })
    const soubor = souborZastaveni(volani)
    k.ok(soubor && soubor.e2e_kolo1 && soubor.e2e_kolo1.celkem === 8, 'soubor zastavení nese e2e_kolo1')
    if (!soubor || !soubor.e2e_kolo1) return k.chyby
    const obnova = (stav, extra = {}, cache = volani) => spust({ blok: 'blok-stavby', args: argsStavby({ obnova: { od_faze: 'deploy', znacka: Z, pokus: 1, ...extra } }), odpoved: l => l === 'obnova-stav:řez 05' ? stav : null }, cache ? { cache } : {})
    const cele = (b, co, duvod) => {
      const m = kontrola(b.volani)
      m.navrat(b.vysledek, { ok: true, vysledek: 'hotovo' })
      const e1 = m.jeden('e2e:řez 05:1')
      m.ok(e1 && !e1.z_cache, 'kolo 1 běží živě'); m.neobsahuje(e1, 'Kolo 2 po opravě', 'zúžení na FAIL'); m.obsahuje(e1, 'výsledek této fáze z přerušeného běhu neplatí', 'obecná věta obnovy')
      m.nic(/^e2e:řez 05:2/, 'kolo 2 bez FAIL v kole 1'); m.jeden('deploy:řez 05:1'); m.nic(/^deploy:řez 05:2/, 'druhé nasazení')
      m.ok(b.vysledek && b.vysledek.e2e && b.vysledek.e2e.celkem === 8 && !b.vysledek.e2e.kolo1_prevzato, `návrat.e2e: ${JSON.stringify(b.vysledek && b.vysledek.e2e)}`)
      if (duvod) m.ok(b.logy.some(l => l.includes('verdikty kola 1 E2E ze souboru zastavení se nepřevezmou') && duvod.test(l)), `log s důvodem ${duvod}`)
      k.chyby.push(...m.chyby.map(x => `${co}: ${x}`))
      return m
    }

    // Bez souboru: výchozí stav obnovy verdikty nenese. Cache vrátí jen volání před deployem, E2E kola 1 ani opravu ne.
    const bez = await obnova(obnovaStavZeSouboru({}))
    cele(bez, 'bez souboru')
    k.rovno(bez.volani.filter(x => x.z_cache).map(x => x.label), ['implement:řez 05:1', 'review:řez 05:1', 'thermo:řez 05', 'verify:řez 05:1'], 'bez souboru: volání z cache')
    k.rovno(bez.volani.filter(x => !x.z_cache).map(x => x.label), ['obnova-stav:řez 05', 'deploy:řez 05:1', 'e2e:řez 05:1', 'uzavření:řez 05'], 'bez souboru: živá volání')

    // bez_cache: celé E2E, i když soubor verdikty nese.
    cele(await obnova(obnovaStavZeSouboru(soubor), { bez_cache: true }, null), 'bez_cache', /obnova bez cache/)
    // Kolo 1 z jiného pokusu, než do kterého obnova míří.
    cele(await obnova(obnovaStavZeSouboru({ ...soubor, e2e_kolo1: { ...soubor.e2e_kolo1, pokus: 2 } })), 'jiný pokus', /kolo 1 je z pokusu 2, obnova běží od pokusu 1/)
    // Opis ztratil jedno PASS kritérium: seznamy nesedí s počtem celkem.
    cele(await obnova(obnovaStavZeSouboru({ ...soubor, e2e_kolo1: { ...soubor.e2e_kolo1, pass_kriteria: soubor.e2e_kolo1.pass_kriteria.slice(1) } })), 'ztracené kritérium', /seznamy kritérií \(7\) nesedí s počtem celkem \(8\)/)
    // Soubor bez jmenovaného FAIL.
    cele(await obnova(obnovaStavZeSouboru({ ...soubor, e2e_kolo1: { ...soubor.e2e_kolo1, fail_kriteria: [] } })), 'bez jmen FAIL', /soubor nejmenuje žádné FAIL kritérium/)
    return k.chyby
  },
}
