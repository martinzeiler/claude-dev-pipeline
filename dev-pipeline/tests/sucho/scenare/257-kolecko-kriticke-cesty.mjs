// 257 · kolečko · 1.13.0 (spec A5, kontrakty 4 a 9): zkoušku kritických cest pouští nasazovací příkaz projektu, agent nasazení ji jen
// dokládá: zadání to říká, schéma DEPLOY nese kriticke_cesty {stav, detail} a návrat kolečka i soubor výsledku výsledek nesou. Stav
// „selhaly“ je nasazení failed bez infra, i když agent vrátil success nebo infra: kolečko selže ve fázi deploy (ne deploy-infra).
// Stálé pole kriticke_cesty_seznam jde do zadání nasazení a ze souboru kolečka se načte i mimo _pole (stálé pole běhu).
import { argsKolecko, kontrola, stub, e2ePass, oprava, CWD, PLUGIN, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const SEZNAM = 'provoz/kriticke-cesty.json'
const PROSLY = { stav: 'prosly', detail: 'kritické cesty: 6/6 prošlo (rezervace, platba, přihlášení)' }
const SELHALY = { stav: 'selhaly', detail: 'kritické cesty: 5/6, platba vrací 502' }
const deploy = extra => l => l === 'deploy:kolečko:1' ? stub(l, extra) : null

export default {
  nazev: 'kolečko: zkouška kritických cest v nasazení',
  blok: 'blok-kolecko',
  args: argsKolecko({ kriticke_cesty_seznam: SEZNAM }),
  odpoved: deploy({ kriticke_cesty: PROSLY }),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', kriticke_cesty: PROSLY })
    const d = k.jeden('deploy:kolečko:1')
    for (const t of ['Zkoušku kritických cest pouští nasazovací příkaz projektu sám před přepnutím provozu: sám ji nepouštěj, její výsledek opiš z výstupu příkazu podle runbooku do kriticke_cesty',
      'do zápisu nasazení řádkem „Kritické cesty: prošly | selhaly | neúplné | nepouští se (<aplikace>) | projekt nemá“ s detailem', 'Když projekt zkoušku nemá nebo ji nasazovací příkaz nepustil, vrať stav projekt-nema a v detail napiš, co ve výstupu chybí.', 'Zkouška, která selhala nebo je neúplná, je failed bez infra.',
      'Stav prosly vrať jen tehdy, když ho řádek zkoušky ve výstupu příkazu uvádí',
      `Seznam kritických cest projektu: ${SEZNAM}.`]) k.obsahuje(d, t)
    k.pole(d, ['kriticke_cesty'], 'DEPLOY')
    k.rovno(d && d.schema.properties.kriticke_cesty.properties.stav.enum, ['prosly', 'selhaly', 'neuplne', 'nepousti-se', 'projekt-nema'], 'DEPLOY.kriticke_cesty.stav')
    k.obsahuje(k.jeden('závěr:kolečko'), `"kriticke_cesty":${JSON.stringify(PROSLY)}`, 'kriticke_cesty v JSON souboru výsledku')
    k.ok(!logy.some(l => /výsledek zkoušky nedoložilo/.test(l)), 'log nedoložené zkoušky při doložené')

    // Zkouška selhala: failed bez infra, ať agent vrátil success, nebo failed s infra; kolečko selže ve fázi deploy a E2E ani závěr neběží.
    for (const [jmeno, extra] of [['agent vrátil success', { stav: 'success', kriticke_cesty: SELHALY }], ['agent vrátil infra', { stav: 'failed', infra: true, infra_trida: 'platforma', duvod: 'příkaz skončil kódem 1', kriticke_cesty: SELHALY }], ['agent vrátil failed', { stav: 'failed', duvod: 'zkouška kritických cest neprošla', kriticke_cesty: SELHALY }]]) {
      const b = await spust({ blok: 'blok-kolecko', args: argsKolecko({ kriticke_cesty_seznam: SEZNAM }), odpoved: deploy(extra) })
      const m = kontrola(b.volani)
      m.navrat(b.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', obnova_od: 'deploy', kriticke_cesty: SELHALY, review_passed: false })
      m.ok(b.vysledek && !('infra' in b.vysledek) && !('infra_trida' in b.vysledek), `bez infra: ${JSON.stringify(b.vysledek && [b.vysledek.infra, b.vysledek.infra_trida])}`)
      m.ok(/platba vrací 502|zkouška kritických cest/.test(S(b.vysledek && b.vysledek.detail)), `detail jmenuje zkoušku: ${JSON.stringify(b.vysledek && b.vysledek.detail)}`)
      m.rovno(b.vysledek && b.vysledek.deploy && b.vysledek.deploy.stav, 'failed', 'návrat.deploy.stav')
      m.nic(/^(e2e-scénáře|e2e|závěr|commit):/, 'po selhané zkoušce kritických cest')
      k.chyby.push(...m.chyby.map(c => `${jmeno}: ${c}`))
    }

    // Nasazená aplikace zkoušku podle runbooku nepouští (1.17.0): stav nic nemění a návrat ho nese, ne nepravdivé projekt-nema.
    const nepousti = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: deploy({ kriticke_cesty: { stav: 'nepouští-se', detail: 'admin' } }) })
    const np = kontrola(nepousti.volani); np.navrat(nepousti.vysledek, { ok: true, vysledek: 'hotovo', kriticke_cesty: { stav: 'nepousti-se', detail: 'admin' } }); k.chyby.push(...np.chyby.map(x => `nepousti-se: ${x}`))
    // Projekt zkoušku nemá a seznam neuvádí: nasazení projde, návrat nese stav projekt-nema, zadání seznam nejmenuje.
    const nema = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: deploy({ kriticke_cesty: { stav: 'projekt-nema', detail: 'runbook zkoušku nejmenuje' } }) })
    const n = kontrola(nema.volani)
    n.navrat(nema.vysledek, { ok: true, vysledek: 'hotovo', kriticke_cesty: { stav: 'projekt-nema', detail: 'runbook zkoušku nejmenuje' } })
    n.neobsahuje(n.jeden('deploy:kolečko:1'), 'Seznam kritických cest projektu', 'seznam v zadání bez stálého pole')
    n.ok(!nema.logy.some(l => /výsledek zkoušky nedoložilo/.test(l)), 'log nedoložené zkoušky bez seznamu')
    k.chyby.push(...n.chyby.map(c => `projekt nemá: ${c}`))

    // Projekt seznam vede, nasazení ale výsledek nedoložilo: kolečko pokračuje a log to řekne; návrat bez pole, když ho agent nevrátil.
    const bezDokladu = await spust({ blok: 'blok-kolecko', args: argsKolecko({ kriticke_cesty_seznam: SEZNAM }), odpoved: () => null })
    k.ok(bezDokladu.vysledek && bezDokladu.vysledek.vysledek === 'hotovo' && !('kriticke_cesty' in bezDokladu.vysledek), `bez dokladu: ${JSON.stringify(bezDokladu.vysledek && bezDokladu.vysledek.kriticke_cesty)}`)
    k.ok(bezDokladu.logy.some(l => l.includes(`projekt vede seznam kritických cest (${SEZNAM}), nasazení ale výsledek zkoušky nedoložilo (bez pole kriticke_cesty)`)), 'bez dokladu: log')

    // Druhé nasazení (oprava po E2E): návrat nese výsledek posledního nasazení. Úspěšné druhé nasazení bez dokladu starší „prosly“ ruší,
    // druhé nasazení se selhanou zkouškou zastaví kolečko ve fázi deploy.
    const poOprave = druhe => l => {
      if (l === 'deploy:kolečko:1') return stub(l, { kriticke_cesty: PROSLY })
      if (l === 'e2e:kolečko:1') return e2ePass(5, { vysledek: 'fail', pass: 4, fail: 1, fail_kriteria: ['AK3 Export: prázdný řádek'] })
      if (l === 'fix-e2e:kolečko:1') return oprava({ zmenena_mista: ['apps/api/export.ts: radky'] })
      if (l === 'deploy:kolečko:2') return stub(l, druhe)
      return null
    }
    const dvakrat = await spust({ blok: 'blok-kolecko', args: argsKolecko({ kriticke_cesty_seznam: SEZNAM }), odpoved: poOprave({}) })
    k.ok(dvakrat.vysledek && dvakrat.vysledek.vysledek === 'hotovo' && !('kriticke_cesty' in dvakrat.vysledek), `druhé nasazení bez dokladu: ${JSON.stringify(dvakrat.vysledek && dvakrat.vysledek.kriticke_cesty)}`)
    k.ok(dvakrat.volani.some(x => x.label === 'závěr:kolečko' && x.prompt.includes('"kriticke_cesty":null')), 'druhé nasazení bez dokladu: soubor výsledku bez staršího výsledku')
    const druheSelhalo = await spust({ blok: 'blok-kolecko', args: argsKolecko({ kriticke_cesty_seznam: SEZNAM }), odpoved: poOprave({ kriticke_cesty: SELHALY }) })
    const ds = kontrola(druheSelhalo.volani)
    ds.navrat(druheSelhalo.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', obnova_od: 'deploy', kriticke_cesty: SELHALY })
    ds.nic(/^(e2e:kolečko:2|závěr):/, 'po selhané zkoušce druhého nasazení')
    k.chyby.push(...ds.chyby.map(c => `druhé nasazení selhalo: ${c}`))

    // Ze souboru kolečka: stálé pole, které _pole souboru nezná (orchestrátor ho do docs/.run-args.json zapsal po složení souboru), projde.
    const SOUBOR = { ...argsKolecko(), rez: 'kolecko' }
    const zeSouboru = { ...SOUBOR, kriticke_cesty_seznam: SEZNAM, _pole: Object.keys(SOUBOR).sort() }
    const f = await spust({ blok: 'blok-kolecko', args: { cwd: CWD, plugin_root: PLUGIN, args_file: 'docs/.kolecko.json' }, odpoved: l => l === 'args:kolečko' ? zeSouboru : null })
    const fk = kontrola(f.volani)
    fk.navrat(f.vysledek, { ok: true, vysledek: 'hotovo' })
    fk.pocet(/^args:/, 1, 'stálé pole mimo _pole není rozdíl opisu')
    fk.pole(fk.jeden('args:kolečko'), ['kriticke_cesty_seznam'], 'ARGS')
    fk.obsahuje(fk.jeden('deploy:kolečko:1'), `Seznam kritických cest projektu: ${SEZNAM}.`, 'seznam ze souboru kolečka')
    k.chyby.push(...fk.chyby.map(c => `ze souboru: ${c}`))
    return k.chyby
  },
}
