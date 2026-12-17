// 256 · kolečko · 1.13.0 (spec E5, kontrakty 6 a 9): zadání nasazení kolečka. Cíle podle mapy cesta → cíl z runbooku (pravidlo
// apps a packages jen jako záloha), i cíle, které nasadily stavby běhu (zápisy nasazení řezů); zápis nasazení nese u každého cíle řádek
// „příkaz:“ a po nasazení doklad prostředí podle runbooku. Pokyny orchestrátora hypotezy.nasazeni jdou do zadání doslova a rozpor
// s runbookem je failed, ne tichá volba. Návrat nasazení s prikazy projde do souboru výsledku, který zapisuje závěr.
import { argsKolecko, kontrola, stub, e2ePass, oprava, CWD, PLUGIN, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const POKYN = 'Worker úloh nasaď s prostředím produkce (wrangler deploy --env production), API až po něm; pořadí neměň. POKYN-256'
const PRIKAZY1 = [{ cil: 'api', prikaz: 'pnpm --filter api run deploy:production' }, { cil: 'worker-uloh', prikaz: 'wrangler deploy --env production' }]
const PRIKAZY2 = [{ cil: 'api', prikaz: 'pnpm --filter api run deploy:production' }, { cil: 'admin', prikaz: 'pnpm --filter admin run deploy:production' }]
const FAIL = e2ePass(5, { vysledek: 'fail', pass: 4, fail: 1, fail_kriteria: ['AK3 Export: prázdný řádek'] })
const odpoved = l => {
  if (l === 'deploy:kolečko:1') return stub(l, { prikazy: PRIKAZY1 })
  if (l === 'e2e:kolečko:1') return FAIL
  if (l === 'fix-e2e:kolečko:1') return oprava({ zmenena_mista: ['apps/api/export.ts: radky'] })
  if (l === 'deploy:kolečko:2') return stub(l, { prikazy: [...PRIKAZY2, { cil: '', prikaz: 'bez cíle' }, null] })
  return null
}

export default {
  nazev: 'kolečko: pokyny orchestrátora v zadání nasazení, příkazy do souboru výsledku',
  blok: 'blok-kolecko',
  args: argsKolecko({ hypotezy: { nasazeni: POKYN } }),
  odpoved,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo' })
    const d1 = k.jeden('deploy:kolečko:1'), d2 = k.jeden('deploy:kolečko:2')
    for (const d of [d1, d2]) {
      // Pokyny orchestrátora doslova, s pravidlem rozporu.
      k.obsahuje(d, `Pokyny orchestrátora k tomuto nasazení, doslova: „${POKYN}“.`, 'hypotezy.nasazeni doslova')
      k.obsahuje(d, 'Proveď je spolu s runbookem; když odporují runbooku nebo pokynům majitele, mezi nimi nevybírej: nic nenasazuj a vrať failed s infra: true, infra_trida: clovek a důvodem, který jmenuje pokyn i místo, se kterým se rozchází.', 'rozpor s runbookem je failed, ne tichá volba')
      // Cíle: mapa z runbooku, apps a packages jen záloha, cíle ze zápisů nasazení řezů.
      k.obsahuje(d, 'Cíle nasazení urči podle mapy cesta → cíl z runbooku nad změnami od báze (git diff --name-only <báze>..HEAD), nikdy podle diffu jednoho commitu', 'cíle podle mapy runbooku')
      k.obsahuje(d, 'Pravidlo git diff --stat <báze>..HEAD -- apps packages s importy změněných balíčků je jen záloha pro runbook bez mapy.', 'pravidlo apps a packages jen jako záloha')
      k.obsahuje(d, `Do cílů zahrň i ty, které nasadily stavby tohoto běhu (zápisy nasazení řezů ${CWD}/docs/e2e/rez-*-nasazeni*.md, řádky „příkaz:“): cíl ze zápisu, jehož cest se diff od báze dotkl, nasaď taky.`, 'cíle ze zápisů nasazení řezů')
      // Zápis nasazení s doslovným příkazem, doklad prostředí, návrat prikazy.
      k.obsahuje(d, 'u každého cíle řádek „příkaz: <příkaz doslova, jak jsi ho spustil>“ s hodnotou tajemství nahrazenou jménem proměnné', 'řádek příkazu v zápisu nasazení')
      k.obsahuje(d, 'příkazem z runbooku i s prostředím a přepínači, které předepisuje', 'cíl se nasazuje příkazem z runbooku i s prostředím')
      k.obsahuje(d, 'Po nasazení pořiď u každého cíle doklad prostředí, který předepisuje runbook', 'doklad prostředí'); k.obsahuje(d, 'doklad, který nesedí, je failed s důvodem', 'nesedící doklad je failed')
      k.obsahuje(d, 'vrať report_path, commit_zapisu a příkazy po cílech v prikazy', 'návrat prikazy')
      k.pole(d, ['prikazy'], 'DEPLOY')
    }
    k.rovno(d1 && d1.schema.properties.prikazy.items.required, ['cil', 'prikaz'], 'DEPLOY.prikazy: povinná pole')
    // Krok commitu (commit-only) pokyny k nasazení nenese.
    k.neobsahuje(k.jeden('commit:kolečko:závěr'), 'POKYN-256', 'pokyn k nasazení v kroku commitu')
    // Soubor výsledku: příkazy obou nasazení bez duplicit a bez neúplných záznamů.
    const z = k.jeden('závěr:kolečko')
    k.obsahuje(z, `"prikazy":${JSON.stringify([...PRIKAZY1, PRIKAZY2[1]])}`, 'prikazy v JSON souboru výsledku')
    k.obsahuje(z, '"kriticke_cesty":null', 'kriticke_cesty v JSON souboru výsledku (nasazení je nevrátilo)')

    // Rozpor pokynu s runbookem vrací agent jako failed s infra: kolečko selže ve fázi deploy-infra (oprava kódu nepomůže) a nic neměří.
    const rozpor = await spust({ blok: 'blok-kolecko', args: argsKolecko({ hypotezy: { nasazeni: POKYN } }), odpoved: l => l === 'deploy:kolečko:1' ? stub(l, { stav: 'failed', infra: true, infra_trida: 'clovek', duvod: 'pokyn žádá pořadí Worker před API, runbook (sekce Nasazení) opačné' }) : null })
    const r = kontrola(rozpor.volani)
    r.navrat(rozpor.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy-infra', infra: true, obnova_od: 'deploy' })
    r.ok(/runbook \(sekce Nasazení\) opačné/.test(S(rozpor.vysledek && rozpor.vysledek.detail)), `detail jmenuje rozpor: ${JSON.stringify(rozpor.vysledek && rozpor.vysledek.detail)}`)
    r.nic(/^(e2e-scénáře|e2e|závěr):/, 'po rozporu pokynu s runbookem')
    k.chyby.push(...r.chyby.map(c => `rozpor s runbookem: ${c}`))

    // Bez pokynů orchestrátora zadání větu nenese; prikazy v souboru výsledku jsou prázdné pole.
    const bez = await spust({ blok: 'blok-kolecko', args: argsKolecko(), odpoved: () => null })
    const b = kontrola(bez.volani)
    b.neobsahuje(b.jeden('deploy:kolečko:1'), 'Pokyny orchestrátora k tomuto nasazení', 'věta o pokynech bez hypotezy.nasazeni')
    b.obsahuje(b.jeden('závěr:kolečko'), '"prikazy":[]', 'prázdné prikazy v souboru výsledku')
    k.chyby.push(...b.chyby.map(c => `bez pokynů: ${c}`))

    // Projekt, který nasazuje uživatel (commit-only): pokyny k nasazení ani pravidla cílů v zadání nejsou.
    const co = await spust({ blok: 'blok-kolecko', args: argsKolecko({ deploy_mode: 'commit-only', hypotezy: { nasazeni: POKYN } }), odpoved: () => null })
    const c = kontrola(co.volani)
    c.neobsahuje(c.jeden('deploy:kolečko:1'), 'POKYN-256', 'pokyn k nasazení v režimu commit-only'); c.neobsahuje(c.jeden('deploy:kolečko:1'), 'Cíle nasazení urči', 'pravidla cílů v režimu commit-only')
    k.chyby.push(...c.chyby.map(x => `commit-only: ${x}`))

    // Nad mez 1 500 znaků blok pokyny nekrátí (jdou doslova): chyba vstupu, nic se nespustí.
    const dlouhe = await spust({ blok: 'blok-kolecko', args: argsKolecko({ hypotezy: { nasazeni: 'x'.repeat(1501) } }), odpoved: () => null })
    k.ok(dlouhe.vysledek && dlouhe.vysledek.ok === false && /hypotezy\.nasazeni nad 1 500 znaků/.test(S(dlouhe.vysledek.duvod)), `nad mez: ${JSON.stringify(dlouhe.vysledek)}`)
    k.rovno(dlouhe.volani.map(x => x.label), [], 'nad mez: žádné volání')
    const naMezi = await spust({ blok: 'blok-kolecko', args: argsKolecko({ hypotezy: { nasazeni: 'y'.repeat(1500) } }), odpoved: () => null })
    k.ok(naMezi.vysledek && naMezi.vysledek.vysledek === 'hotovo' && naMezi.volani.some(x => x.label === 'deploy:kolečko:1' && x.prompt.includes('y'.repeat(1500))), 'na mezi: celé znění v zadání')

    // Ze souboru kolečka: objekt hypotezy se opíše přes _pole a _delky; zkrácený opis blok pozná a načte znovu.
    const SOUBOR = { ...argsKolecko({ hypotezy: { nasazeni: POKYN } }), rez: 'kolecko' }
    const zeSouboru = { ...SOUBOR, _pole: Object.keys(SOUBOR).sort(), _delky: Object.fromEntries(Object.keys(SOUBOR).map(x => [x, JSON.stringify(SOUBOR[x]).length])) }
    const f = await spust({ blok: 'blok-kolecko', args: { cwd: CWD, plugin_root: PLUGIN, args_file: 'docs/.kolecko.json' }, odpoved: (l, p, o, st) => {
      if (l !== 'args:kolečko') return null
      return st.pocty[l] === 1 ? { ...zeSouboru, hypotezy: { nasazeni: POKYN.slice(0, 40) } } : zeSouboru
    } })
    const fk = kontrola(f.volani)
    fk.navrat(f.vysledek, { ok: true, vysledek: 'hotovo' })
    const nacteni = fk.pocet(/^args:/, 2, 'zkrácený opis hypotezy vede k druhému načtení')
    fk.pole(nacteni[0], ['hypotezy'], 'ARGS'); fk.obsahuje(nacteni[1], 'jiný obsah než v souboru měla pole: hypotezy', 'druhé načtení jmenuje pole')
    fk.obsahuje(fk.jeden('deploy:kolečko:1'), `doslova: „${POKYN}“`, 'pokyn ze souboru kolečka celý')
    k.chyby.push(...fk.chyby.map(x => `ze souboru: ${x}`))
    return k.chyby
  },
}
