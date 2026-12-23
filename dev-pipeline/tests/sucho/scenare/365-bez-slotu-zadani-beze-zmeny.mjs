// 365 · stavba · projekt bez stálého pole slot se nemění: žádné zadání bloku nezmiňuje slot, skript dálkového řízení ani snímky, zadání
// nasazení dál nechává dokumenty jiných řezů netrackované a schéma E2E pole snimky nenese. Návrat bloku, historie nasazení ani soubor
// výsledku nenesou slot ani snímky, ani když je agenti vrátí. Projektem se slotem je jen objekt slot s neprázdným tabulka: prázdný objekt,
// objekt bez tabulka i nesmyslná hodnota dávají do písmene stejná zadání jako args bez pole.
import { argsStavby, kontrola, stub, e2ePass, oprava, snimek, souborVysledku, SLOT, VETY_SLOTU, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

// Nevěrní agenti: nasazení vrací jméno slotu a verifikátor snímky, ačkoli je zadání nežádalo.
const odpoved = l => {
  if (/^deploy:řez 05:[12]$/.test(l)) return stub(l, { slot: 'zk9' })
  if (l === 'e2e:řez 05:1') return e2ePass(8, { vysledek: 'fail', pass: 7, fail: 1, fail_kriteria: [{ kriterium: 'AK3 Detail zájezdu', selhani: 'cena chybí' }], snimky: [snimek('detail', 'pred'), snimek('detail', 'po')] })
  if (l === 'fix-e2e:řez 05:1') return oprava({ zmenena_mista: ['apps/sucho/detail.ts: cena'] })
  if (l === 'e2e:řez 05:2') return e2ePass(1, { pass_kriteria: ['AK3'], snimky: [snimek('detail', 'po')] })
  return null
}

export default {
  nazev: 'projekt bez slotu: zadání nasazení a E2E beze změny, návrat bez slotu a snímků',
  blok: 'blok-stavby',
  args: argsStavby(),
  odpoved,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', pokusy: 1 })
    for (const x of volani) k.ok(!VETY_SLOTU.test(x.prompt), `${x.label}: zadání projektu bez slotu zmiňuje slot nebo snímky`)
    const d1 = k.jeden('deploy:řez 05:1'), d2 = k.jeden('deploy:řez 05:2')
    k.obsahuje(d1, 'rozpracované PRD a scénáře jiných řezů (rez-MM s jiným číslem) nech netrackované, commituje je jejich řez.', 'dokumenty jiných řezů zůstávají netrackované')
    k.obsahuje(d2, 'patří řezu a commitují se s ním. Cizí jsou jen rozpracované soubory jiných řezů (rez-MM).', 'cizí rozpracované soubory')
    k.obsahuje(d1, `Úkol: commit a nasazení řezu 05 (běh 1). Jeden commit na vize větvi`, 'začátek zadání nasazení bez věty o slotu')
    for (const e of volani.filter(x => /^e2e:/.test(x.label))) {
      k.ok(!e.klice.includes('snimky'), `${e.label}: schéma E2E projektu bez slotu nese snimky`)
      k.obsahuje(e, `s důkazy do reportu ${CWD}/docs/reviews/rez-05-p1-e2e-kolo-${e.label.endsWith(':2') ? 2 : 1}.md. Stránku pastí ověřování ${CWD}/docs/e2e/pasti.md, když existuje, přečti dřív, než začneš. Prohlížeč: každé volání \`agent-browser --session sucho-r05\`. Nejdřív ověř prostředí`, 'zadání E2E bez vložené věty o slotu')
    }
    k.ok(v && !['slot', 'snimky_pocet', 'snimky'].some(p => p in v), `návrat projektu bez slotu nese pole slotu: ${JSON.stringify(v && Object.keys(v).filter(p => /slot|snimky/.test(p)))}`)
    k.ok(v && (v.nasazeni || []).length === 2 && v.nasazeni.every(x => !('slot' in x)), 'historie nasazení projektu bez slotu nese slot')
    const soubor = souborVysledku(volani, 'uzavření:řez 05')
    k.ok(!!soubor && !('slot' in soubor) && !('snimky' in soubor), `soubor výsledku projektu bez slotu nese slot nebo snimky: ${JSON.stringify(soubor && Object.keys(soubor).filter(p => /slot|snimky/.test(p)))}`)

    // Pole slot, které z projektu projekt se slotem nedělá: zadání i návrat jsou stejné jako bez pole.
    const zadani = b => b.volani.map(x => `${x.label}\n${x.prompt}`)
    for (const [jmeno, slot] of [['prázdný objekt', {}], ['objekt bez tabulka', { stav: SLOT.stav, jmeno: 'zk1' }], ['prázdné tabulka', { ...SLOT, tabulka: '  ' }], ['řetězec', 'zk1'], ['pole', [SLOT]]]) {
      const b = await spust({ blok: 'blok-stavby', args: argsStavby({ slot }), odpoved })
      k.rovno(zadani(b), zadani({ volani }), `slot jako ${jmeno}: zadání`)
      k.rovno(b.vysledek, v, `slot jako ${jmeno}: návrat`)
    }
    // Objekt s tabulka opsaný jako řetězec JSON (args předané celé, ne ze souboru) projektem se slotem je.
    const retezec = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: JSON.stringify(SLOT) }), odpoved: () => null })
    k.obsahuje(retezec.volani.find(x => x.label === 'deploy:řez 05:1'), `dalkove.py slot vezmi ${CWD}`, 'slot jako řetězec JSON s tabulka')
    return k.chyby
  },
}
