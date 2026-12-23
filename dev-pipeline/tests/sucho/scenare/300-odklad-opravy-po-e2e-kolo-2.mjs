// 300 · stavba · 1.13.0 (spec E14): obnova po odkladu druhého nasazení nepřehrává kolo 1 E2E. FAIL v kole 1, oprava, nasazení opravy
// vrátí odlozeno: blok zastaví a do souboru zastavení zapíše e2e_kolo1 (seznamy kritérií podle verdiktu, report) a oprava_po_e2e
// (změněná místa); čitelnost a kosmetika kola 1 jdou do follow-ups zastavení. Obnova od deploye přes cache: z cache se vrátí jen volání
// před deployem (obnova-stav láme prefix, E2E kola 1 ani oprava se z cache nevrátí), živě běží obnova-stav, druhé nasazení a rovnou
// kolo 2 jen nad kritériem FAIL; návrat skládá počty z obou kol a report kola 1 se nepřepisuje.
import { argsStavby, kontrola, stub, e2ePass, oprava, souborZastaveni, obnovaStavZeSouboru, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const Z = 'ZNACKA-300', KDY = '2026-10-07T02:30:00+02:00'
const R1 = `${CWD}/docs/reviews/rez-05-p1-e2e-kolo-1.md`, R2 = `${CWD}/docs/reviews/rez-05-p1-e2e-kolo-2.md`
const FAIL = e2ePass(8, { vysledek: 'fail', pass: 7, fail: 1, fail_kriteria: [{ kriterium: 'AK3 Automat výmazu', selhani: '500 na /zbytky' }], report_path: R1,
  citelnost: [{ plocha: 'Zbytky', co: 'CIT-300 popisek tlačítka neříká, co se smaže', proc: 'uživatel neví, co potvrzuje' }], kosmeticke: ['KOS-300 odsazení tabulky'] })

export default {
  nazev: 'odklad nasazení opravy po E2E: obnova měří jen kolo 2',
  blok: 'blok-stavby',
  args: argsStavby(),
  odpoved(label) {
    if (label === 'e2e:řez 05:1') return FAIL
    if (label === 'fix-e2e:řez 05:1') return oprava({ zmenena_mista: ['apps/sucho/automat.ts: spust'] })
    if (label === 'deploy:řez 05:2') return stub(label, { stav: 'odlozeno', nejdriv: KDY, duvod: 'zakázané okno', commit: '' })
    return null
  },
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'zastaveno', faze: 'deploy-odklad', nejdriv: KDY, pokusy: 1 })
    const soubor = souborZastaveni(volani)
    k.ok(!!soubor, 'zadání uzavření zastaveno nenese JSON souboru zastavení')
    if (!soubor) return k.chyby
    k.rovno(soubor.e2e_kolo1, { pokus: 1, celkem: 8, report_path: R1, pass_kriteria: ['AK1', 'AK2', 'AK4', 'AK5', 'AK6', 'AK7', 'AK8'], fail_kriteria: ['AK3 Automat výmazu: 500 na /zbytky'] }, 'soubor zastavení: e2e_kolo1')
    k.rovno(soubor.oprava_po_e2e, { zmenena_mista: ['apps/sucho/automat.ts: spust'] }, 'soubor zastavení: oprava_po_e2e')
    k.ok(soubor.follow_ups.some(x => /čitelnost: Zbytky: CIT-300/.test(x)) && soubor.follow_ups.some(x => /E2E kosmetika: KOS-300/.test(x)), `čitelnost a kosmetika kola 1 ve follow-ups zastavení: ${JSON.stringify(soubor.follow_ups)}`)
    k.ok(logy.some(l => /verdikty kola 1 \(8 kritérií, 1 FAIL\) a místa opravy jdou do souboru zastavení/.test(l)), 'log zastavení s verdikty kola 1')

    const beh = await spust({ blok: 'blok-stavby', args: argsStavby({ obnova: { od_faze: 'deploy-odklad', znacka: Z, pokus: 1 } }),
      odpoved: l => l === 'obnova-stav:řez 05' ? obnovaStavZeSouboru(soubor) : l === 'e2e:řez 05:2' ? e2ePass(1, { pass_kriteria: ['AK3'], report_path: R2 }) : null }, { cache: volani })
    const o = kontrola(beh.volani), ov = beh.vysledek
    o.navrat(ov, { ok: true, vysledek: 'hotovo', pokusy: 1 })
    // Otevřená otázka průzkumu (co vrací cache u malého řezu): jen prefix před deployem; od obnova-stav dál běží všechno živě.
    o.rovno(beh.volani.filter(x => x.z_cache).map(x => x.label), ['implement:řez 05:1', 'review:řez 05:1', 'thermo:řez 05', 'verify:řez 05:1'], 'volání z cache')
    o.rovno(beh.volani.filter(x => !x.z_cache).map(x => x.label), ['obnova-stav:řez 05', 'deploy:řez 05:2', 'e2e:řez 05:2', 'uzavření:řez 05'], 'živá volání obnovy')
    o.nic(/^(e2e:řez 05:1|fix-e2e:|review:řez 05:oprava-e2e|verify:řez 05:e2e)/, 'kolo 1, oprava, její review ani brána se neopakují')
    const os = o.jeden('obnova-stav:řez 05')
    o.pole(os, ['e2e_kolo1', 'oprava_po_e2e'], 'OBNOVA_STAV'); o.obsahuje(os, 'e2e_kolo1 a oprava_po_e2e z téhož souboru celé a beze změny', 'obnova-stav vrací verdikty kola 1')
    const d = o.jeden('deploy:řez 05:2')
    for (const t of [Z, '(oprava po E2E)', 'apps/sucho/automat.ts', 'může už existovat (git log --first-parent --grep)']) o.obsahuje(d, t)
    o.neobsahuje(d, '„po E2E“ do ní nepiš', 'zákaz „po E2E“ (E2E už proběhlo)')
    const e2 = o.jeden('e2e:řez 05:2')
    o.obsahuje(e2, 'přeměř VÝHRADNĚ kritéria, která v kole 1 selhala: AK3 Automat výmazu: 500 na /zbytky; u ostatních kritérií jen ověř', 'verifikátor dostane jen kritérium FAIL')
    o.obsahuje(e2, `Obnova běhu (${Z}): kolo 1 změřil běh před zastavením a jeho verdikty platí (report ${R1}, nepřepisuj ho)`, 'věta obnovy kola 2')
    o.neobsahuje(e2, 'výsledek této fáze z přerušeného běhu neplatí', 'obecná věta obnovy v kole 2')
    o.obsahuje(e2, `do reportu ${R2}`, 'report kola 2'); o.neobsahuje(e2, `do reportu ${R1}`, 'report kola 1 jako cíl zápisu')
    o.rovno(ov && ov.e2e && [ov.e2e.vysledek, ov.e2e.celkem, ov.e2e.pass, ov.e2e.fail, ov.e2e.kolo1_prevzato], ['pass', 8, 8, 0, true], 'návrat.e2e složený z obou kol')
    const c = o.jeden('uzavření:řez 05')
    o.obsahuje(c, 'E2E pass 8/8 (kolo 1 z běhu před zastavením, po obnově změřeno kolo 2)', 'journal jmenuje převzaté kolo 1')
    o.obsahuje(c, R1, 'report kola 1 v souboru výsledku'); o.obsahuje(c, R2, 'report kola 2 v souboru výsledku')
    o.neobsahuje(c, 'CIT-300', 'čitelnost kola 1 podruhé (je ve follow-ups zastavení)')
    o.ok(beh.logy.some(l => /verdikty kola 1 E2E převzaty ze souboru zastavení \(8 kritérií, z toho 1 FAIL/.test(l)), 'log převzetí')
    o.ok(beh.logy.some(l => /^E2E 1 \(verdikty z běhu před zastavením, neměřilo se znovu\): fail \(7\/8/.test(l)), 'log kola 1 z převzatých verdiktů')
    o.rovno(ov && ov.nasazeni_pocet != null ? ov.nasazeni_pocet : (ov && ov.nasazeni || []).length, 1, 'jedno nasazení po obnově')
    k.chyby.push(...o.chyby.map(x => `obnova: ${x}`))
    return k.chyby
  },
}
