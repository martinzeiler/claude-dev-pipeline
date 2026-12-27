// 390 · stavba · projekt se zkušebním slotem: slot běh má, ale větvi chybí hlavní větev (dalkove.py slot vezmi --nasazeni skončil kódem 5,
// mezitím se povýšil jiný běh). Agent nasazení řez jen commitnul a vrátil srovnat-main: blok zastaví bez spotřeby pokusu, nic neměří
// a návrat nese obnova_od srovnat-main (hranice obnovy je brána: sloučený strom žádná neviděla). Obnova po srovnání pustí bránu a nasazení
// živě, E2E uzná revizi, která commit řezu sloučila s hlavní větví. Řez s částmi po předávce jde podle stavu: 390b. Totéž z dokladu před migrací (srovnat_main: true). Mimo projekt se slotem je stav selhání nasazení.
import { argsStavby, kontrola, hash, stub, deploySeSlotem, souborZastaveni, SLOT, SLOT_JMENO, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const Z = 'ZNACKA-390', C = hash('commit řezu 390'), DOKLAD = `${CWD}/docs/e2e/rez-05-doklad-pred.md`
const DUVOD = 'srovnat-main: větev nemá commit 0e6c3dcc1a2b hlavní větve, mezitím se povýšil jiný běh; nasazení čeká na srovnání'
const srovnat = l => deploySeSlotem(l, { stav: 'srovnat-main', commit: C, commit_zapisu: '', duvod: DUVOD })
const zive = b => b.volani.filter(x => !x.z_cache).map(x => x.label)

export default {
  nazev: 'větvi chybí hlavní větev: stavba zastaví s fází srovnat-main a obnovuje se od brány',
  blok: 'blok-stavby',
  args: argsStavby({ slot: SLOT }),
  odpoved: l => l === 'deploy:řez 05:1' ? srovnat(l) : null,
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'zastaveno', faze: 'srovnat-main', obnova_od: 'srovnat-main', detail: DUVOD, pokusy: 1, commit: C, slot: SLOT_JMENO })
    k.ok(v && !['infra', 'infra_trida', 'nejdriv'].some(p => p in v), `návrat bez infra a nejdriv: ${JSON.stringify(v && Object.keys(v))}`)
    k.nic(/^(e2e|implement:řez 05:2|diagnose|uzavření:řez 05$)/, 'nic se neměří, neopakuje ani neuzavírá')
    const d = k.jeden('deploy:řez 05:1')
    for (const t of [`dalkove.py slot vezmi ${CWD} --nasazeni`, 'Kód 5 s posledním řádkem „srovnat-main: …“', 'nic nenasazuj, zápis nasazení nepiš a vrať stav srovnat-main s hashem commitu řezu v commit']) k.obsahuje(d, t)
    const soubor = souborZastaveni(volani)
    k.ok(!!soubor && soubor.faze === 'srovnat-main', `soubor zastavení: ${JSON.stringify(soubor && soubor.faze)}`)
    k.ok(logy.some(l => l.startsWith(`řez 05 zastaven v pokusu 1: větvi chybí hlavní větev, čeká na srovnání (${DUVOD}); pokus se nepočítá, blok čeká na obnovu od fáze srovnat-main`)), `log zastavení: ${JSON.stringify(logy.slice(-2))}`)

    const b = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT, obnova: { od_faze: v ? v.obnova_od : 'srovnat-main', znacka: Z, pokus: 1 } }), odpoved: l => l === 'deploy:řez 05:1' ? deploySeSlotem(l, { commit: C }) : null }, { cache: volani })
    const o = kontrola(b.volani)
    o.navrat(b.vysledek, { ok: true, vysledek: 'hotovo', pokusy: 1, slot: SLOT_JMENO, commit_hlavni: C })
    o.rovno(zive(b).filter(l => !/^obnova-stav/.test(l)), ['verify:řez 05:1', 'deploy:řez 05:1', 'e2e:řez 05:1', 'uzavření:řez 05'], 'živá volání obnovy: brána nad sloučeným stromem, pak nasazení')
    o.obsahuje(o.jeden('e2e:řez 05:1'), 'nebo ho sloučil s hlavní větví (commit „merge: srovnání s main“)', 'E2E uzná sloučenou revizi')
    o.obsahuje(o.jeden('uzavření:řez 05'), 'git log --first-parent --grep', 'commit řezu se hledá jen ve vlastní linii větve')
    k.chyby.push(...o.chyby.map(c => `obnova: ${c}`))

    // Doklad před migrací: týž kód skriptu, doklad nevznikl.
    const ds = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT, doklad_pred: true }), odpoved: l => l === 'deploy:řez 05:0' ? stub(l, { stav: 'commit-only', commit: C, commit_zapisu: '', report_path: '', health: '' })
      : l === 'doklad:řez 05' ? { ok: false, path: '', srovnat_main: true, duvod: DUVOD } : null })
    const m = kontrola(ds.volani)
    m.navrat(ds.vysledek, { ok: true, vysledek: 'zastaveno', faze: 'srovnat-main', obnova_od: 'srovnat-main', detail: DUVOD, commit: C })
    m.obsahuje(m.jeden('doklad:řez 05'), 'Doklad nepiš a vrať ok: false, srovnat_main: true', 'doklad zná kód 5')
    m.obsahuje(m.jeden('doklad:řez 05'), `git log --first-parent --no-merges --format=%h ${C}..HEAD -- . ':!docs'`, 'doklad uzná HEAD po sloučení')
    m.nic(/^(deploy:řez 05:1$|e2e)/, 'bez dokladu se nenasazuje')
    const po = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT, doklad_pred: true, obnova: { od_faze: 'brana', znacka: Z, pokus: 1 } }), odpoved: l => l === 'deploy:řez 05:0' ? stub(l, { stav: 'commit-only', commit: C, commit_zapisu: '', report_path: '', health: '' })
      : l === 'doklad:řez 05' ? { ok: true, path: DOKLAD, souhrn: 's', slot: SLOT_JMENO } : l === 'deploy:řez 05:1' ? deploySeSlotem(l, { commit: C }) : null }, { cache: ds.volani })
    m.navrat(po.vysledek, { ok: true, vysledek: 'hotovo', doklad_pred: DOKLAD })
    k.chyby.push(...m.chyby.map(c => `doklad: ${c}`))

    // Projekt bez slotu: stav z agenta nemá v zadání oporu, je to selhání nasazení a pokus se počítá.
    const bez = await spust({ blok: 'blok-stavby', args: argsStavby({ max_pokusu: 1 }), odpoved: l => l === 'deploy:řez 05:1' ? srovnat(l) : null })
    k.navrat(bez.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', pokusy: 1 })
    k.ok(!bez.volani.some(x => /srovnat-main:|--nasazeni/.test(x.prompt)), 'zadání projektu bez slotu srovnání nezmiňuje')
    return k.chyby
  },
}
