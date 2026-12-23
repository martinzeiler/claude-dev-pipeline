// 371 · kolečko · projekt bez stálého pole slot se nemění: žádné zadání kolečka nezmiňuje slot, skript dálkového řízení ani snímky,
// schéma E2E pole snimky nenese a návrat ani soubor výsledku nenesou slot ani snímky, ani když je agenti vrátí. Projektem se slotem je
// jen objekt slot s neprázdným tabulka: prázdný objekt i objekt bez tabulka dávají do písmene stejná zadání jako args bez pole.
import { argsKolecko, kontrola, stub, e2ePass, oprava, snimek, souborVysledku, SLOT, VETY_SLOTU, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

// Nevěrní agenti: nasazení vrací jméno slotu a verifikátor snímky, ačkoli je zadání nežádalo.
const odpoved = l => {
  if (/^deploy:kolečko:[12]$/.test(l)) return stub(l, { slot: 'zk9' })
  if (l === 'e2e:kolečko:1') return e2ePass(5, { vysledek: 'fail', pass: 4, fail: 1, fail_kriteria: ['AK3 Export: prázdný řádek'], snimky: [snimek('export', 'pred', 'desktop', 'kolecko')] })
  if (l === 'fix-e2e:kolečko:1') return oprava({ zmenena_mista: ['apps/api/export.ts: radky'] })
  if (l === 'e2e:kolečko:2') return e2ePass(1, { pass_kriteria: ['AK3'], snimky: [snimek('export', 'po', 'desktop', 'kolecko')] })
  return null
}

export default {
  nazev: 'kolečko bez slotu: zadání nasazení a E2E beze změny, návrat bez slotu a snímků',
  blok: 'blok-kolecko',
  args: argsKolecko(),
  odpoved,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', review_passed: true })
    for (const x of volani) k.ok(!VETY_SLOTU.test(x.prompt), `${x.label}: zadání projektu bez slotu zmiňuje slot nebo snímky`)
    k.obsahuje(k.jeden('deploy:kolečko:1'), 'Úkol: nasazení kolečka (běh 1). Po kontrole okna (níž) commit zbylých změn na vize větvi', 'začátek zadání nasazení bez věty o slotu')
    k.obsahuje(k.jeden('deploy:kolečko:1'), 'a vrať dva nezávislé doklady, že běží. Cíle nasazení urči podle mapy cesta → cíl z runbooku', 'zadání nasazení bez věty o čistém stromu')
    for (const e of volani.filter(x => /^e2e:/.test(x.label))) {
      k.ok(!e.klice.includes('snimky'), `${e.label}: schéma E2E projektu bez slotu nese snimky`)
      k.obsahuje(e, `Stránku pastí ověřování ${CWD}/docs/e2e/pasti.md, když existuje, přečti dřív, než začneš. Prohlížeč: každé volání \`agent-browser --session sucho-kol\`. Neověřuješ kód:`, 'zadání E2E bez vložené věty o slotu')
    }
    k.ok(v && !['slot', 'snimky_pocet', 'snimky'].some(p => p in v) && !(v.deploy && 'slot' in v.deploy), `návrat projektu bez slotu nese pole slotu: ${JSON.stringify(v && Object.keys(v).filter(p => /slot|snimky/.test(p)))}`)
    const soubor = souborVysledku(volani, 'závěr:kolečko')
    k.ok(!!soubor && !('slot' in soubor) && !('snimky' in soubor), `soubor výsledku projektu bez slotu nese slot nebo snimky: ${JSON.stringify(soubor && Object.keys(soubor).filter(p => /slot|snimky/.test(p)))}`)

    const zadani = b => b.volani.map(x => `${x.label}\n${x.prompt}`)
    for (const [jmeno, slot] of [['prázdný objekt', {}], ['objekt bez tabulka', { stav: SLOT.stav, jmeno: 'zk1' }], ['řetězec', 'zk1']]) {
      const b = await spust({ blok: 'blok-kolecko', args: argsKolecko({ slot }), odpoved })
      k.rovno(zadani(b), zadani({ volani }), `slot jako ${jmeno}: zadání`)
      k.rovno(b.vysledek, v, `slot jako ${jmeno}: návrat`)
    }
    // Projekt se slotem, který nasazuje uživatel (commit-only): kolečko nenasazuje nikam, tedy ani na slot. Žádné zadání slot nezmiňuje
    // a návrat pole slotu nenese.
    const commitOnly = await spust({ blok: 'blok-kolecko', args: argsKolecko({ slot: SLOT, deploy_mode: 'commit-only' }), odpoved: () => null })
    for (const x of commitOnly.volani) k.ok(!VETY_SLOTU.test(x.prompt), `commit-only, ${x.label}: zadání zmiňuje slot nebo snímky`)
    k.ok(commitOnly.volani.some(x => x.label === 'deploy:kolečko:1'), 'commit-only: volání nasazení (commit) chybí')
    k.ok(commitOnly.vysledek && commitOnly.vysledek.vysledek === 'hotovo' && !['slot', 'snimky_pocet', 'snimky'].some(p => p in commitOnly.vysledek), `commit-only: návrat nese pole slotu: ${JSON.stringify(commitOnly.vysledek && Object.keys(commitOnly.vysledek).filter(p => /slot|snimky/.test(p)))}`)
    return k.chyby
  },
}
