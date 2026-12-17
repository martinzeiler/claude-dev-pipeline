// 303 · stavba · 1.13.0 (spec E14): verdikty kola 1 se přes zastavení přenášejí celé a přežijí i druhé zastavení. Kolo 1 má FAIL, vadné
// kritérium, kritérium zastavené prostředím a závažný nález mimo kritéria; nasazení opravy je odložené dvakrát za sebou. Druhé
// zastavení (už v běhu po obnově) zapíše e2e_kolo1 a oprava_po_e2e do souboru znovu. Třetí běh měří jen kolo 2 nad FAIL: vadné
// kritérium a prostředí z kola 1 jdou majiteli jako rozhodnutí, závažný nález dostane bezpečnostní opravu a počty jsou z obou kol.
// Kdy se verdikty nezapisují (soubor nese e2e_kolo1: null a obnova měří všechno): FAIL bez jmen, oprava s novým krokem po nasazení
// a zastavení na prvním nasazení.
import { argsStavby, kontrola, stub, e2ePass, oprava, souborZastaveni, obnovaStavZeSouboru } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const KDY = '2026-10-07T02:30:00+02:00'
const VADNE = 'AK5 Práh odezvy: nesplnitelné v prostředí E2E (credential chybí)'
const PROSTREDI = { kriterium: 'AK6 Měření PSI', sekce: 'Výkon', dukaz: 'curl na měřicí službu: timeout ve 12:01', navrh: 'měřit z CI' }
const FAIL = e2ePass(8, { vysledek: 'fail', pass: 5, fail: 1, fail_kriteria: [{ kriterium: 'AK3 Automat výmazu', selhani: '500 na /zbytky' }], vadna_kriteria: [VADNE], prostredi: [PROSTREDI], zavazne_mimo_ak: ['ZAV-303 /zbytky bez kontroly role'] })
const ODKLAD = l => stub(l, { stav: 'odlozeno', nejdriv: KDY, duvod: 'zakázané okno', commit: '' })
const stavba = (extra = {}) => label => {
  if (label in extra) return extra[label]
  if (label === 'e2e:řez 05:1') return FAIL
  if (label === 'fix-e2e:řez 05:1') return oprava({ zmenena_mista: ['apps/sucho/automat.ts: spust'] })
  if (label === 'deploy:řez 05:2') return ODKLAD(label)
  return null
}

export default {
  nazev: 'verdikty kola 1 přežijí druhé zastavení a přenesou se celé',
  blok: 'blok-stavby',
  args: argsStavby(),
  odpoved: stavba(),
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'zastaveno', faze: 'deploy-odklad' })
    const s1 = souborZastaveni(volani)
    k.ok(s1 && s1.e2e_kolo1, 'první zastavení: soubor nese e2e_kolo1')
    if (!s1 || !s1.e2e_kolo1) return k.chyby
    k.rovno(s1.e2e_kolo1, { pokus: 1, celkem: 8, report_path: FAIL.report_path, pass_kriteria: ['AK1', 'AK2', 'AK4', 'AK7', 'AK8'], fail_kriteria: ['AK3 Automat výmazu: 500 na /zbytky'],
      vadna_kriteria: [VADNE], prostredi: [PROSTREDI], zavazne_mimo_ak: ['ZAV-303 /zbytky bez kontroly role'] }, 'první zastavení: e2e_kolo1')

    // Druhý běh: obnova od deploye, nasazení opravy je odložené znovu. Soubor zastavení nese verdikty kola 1 dál.
    const b2 = await spust({ blok: 'blok-stavby', args: argsStavby({ obnova: { od_faze: 'deploy-odklad', znacka: 'Z303-2', pokus: 1 } }), odpoved: l => l === 'obnova-stav:řez 05' ? obnovaStavZeSouboru(s1) : l === 'deploy:řez 05:2' ? ODKLAD(l) : null }, { cache: volani })
    const m2 = kontrola(b2.volani)
    m2.navrat(b2.vysledek, { ok: true, vysledek: 'zastaveno', faze: 'deploy-odklad', pokusy: 1 })
    m2.nic(/^e2e:/, 'druhé zastavení před E2E')
    const s2 = souborZastaveni(b2.volani)
    m2.rovno(s2 && s2.e2e_kolo1, s1.e2e_kolo1, 'druhé zastavení: e2e_kolo1 beze změny'); m2.rovno(s2 && s2.oprava_po_e2e, s1.oprava_po_e2e, 'druhé zastavení: oprava_po_e2e beze změny')
    k.chyby.push(...m2.chyby.map(x => `druhé zastavení: ${x}`))
    if (!s2 || !s2.e2e_kolo1) return k.chyby

    // Třetí běh (nová značka, cache druhého běhu): nasazení projde, měří se jen kolo 2 nad AK3.
    const b3 = await spust({ blok: 'blok-stavby', args: argsStavby({ obnova: { od_faze: 'deploy-odklad', znacka: 'Z303-3', pokus: 1 } }), odpoved: l => l === 'obnova-stav:řez 05' ? obnovaStavZeSouboru(s2) : l === 'e2e:řez 05:2' ? e2ePass(1, { pass_kriteria: ['AK3'] }) : null }, { cache: b2.volani })
    const m3 = kontrola(b3.volani), v3 = b3.vysledek
    m3.navrat(v3, { ok: true, vysledek: 'hotovo', pokusy: 1 })
    m3.rovno(b3.volani.filter(x => !x.z_cache).map(x => x.label), ['obnova-stav:řez 05', 'deploy:řez 05:2', 'e2e:řez 05:2', 'fix-security:řez 05', 'review:řez 05:fix-security', 'verify:řez 05:sec', 'deploy:řez 05:3', 'uzavření:řez 05'], 'živá volání třetího běhu')
    m3.rovno(v3 && v3.e2e && [v3.e2e.vysledek, v3.e2e.celkem, v3.e2e.pass, v3.e2e.fail, v3.e2e.vadna_kriteria, v3.e2e.prostredi], ['vada-kriteria', 8, 6, 0, [VADNE], ['AK6 Měření PSI']], 'návrat.e2e: verdikty kola 1 a kola 2')
    const roz = (v3 && v3.rozhodnuti) || []
    m3.ok(roz.includes(`[řez 05 vadné kritérium] ${VADNE}`), `vadné kritérium kola 1 v rozhodnutí: ${JSON.stringify(roz)}`)
    m3.ok(roz.some(x => x && x.typ === 'prostredi' && x.kriterium === 'AK6 Měření PSI' && x.dukaz === PROSTREDI.dukaz), 'prostředí kola 1 v rozhodnutí s důkazem')
    m3.obsahuje(m3.jeden('fix-security:řez 05'), 'ZAV-303 /zbytky bez kontroly role', 'závažný nález kola 1')
    k.chyby.push(...m3.chyby.map(x => `třetí běh: ${x}`))

    // Kdy se verdikty do souboru nezapisují: klíč nese null (starší hodnotu v souboru uzavření přepíše) a log jmenuje důvod.
    const bezKola1 = async (co, odpoved, duvod) => {
      const b = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved })
      const m = kontrola(b.volani)
      m.navrat(b.vysledek, { ok: true, vysledek: 'zastaveno', faze: 'deploy-odklad' })
      const s = souborZastaveni(b.volani)
      m.ok(s && 'e2e_kolo1' in s && s.e2e_kolo1 === null && s.oprava_po_e2e === null, `soubor zastavení: e2e_kolo1 ${JSON.stringify(s && s.e2e_kolo1)}, oprava_po_e2e ${JSON.stringify(s && s.oprava_po_e2e)}`)
      if (duvod) m.ok(b.logy.some(l => l.includes('verdikty kola 1 se do souboru zastavení nezapisují') && duvod.test(l)), `log s důvodem ${duvod}`)
      k.chyby.push(...m.chyby.map(x => `${co}: ${x}`))
    }
    await bezKola1('FAIL bez jmen', stavba({ 'e2e:řez 05:1': e2ePass(8, { vysledek: 'fail', pass: 6, fail: 2, fail_kriteria: [{ kriterium: 'AK3 Automat výmazu', selhani: '500' }] }) }), /FAIL bez jmen/)
    await bezKola1('nový krok po nasazení', stavba({ 'fix-e2e:řez 05:1': oprava({ zmenena_mista: ['apps/sucho/automat.ts: spust'], novy_krok_po_nasazeni: [{ krok: 'purge keše CDN', duvod: 'stará odpověď v keši', opora: 'Povolení: purge keše webu' }] }) }), /oprava žádá nový krok po nasazení/)
    await bezKola1('zastavení na prvním nasazení', l => l === 'deploy:řez 05:1' ? ODKLAD(l) : null, null)
    return k.chyby
  },
}
