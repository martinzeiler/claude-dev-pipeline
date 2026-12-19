// 367 · stavba · projekt se zkušebním slotem: věty o slotu nese jen zadání nasazení, které opravdu nasazuje. Commit řezu před dokladem
// (běh 0), commit opravy po E2E mimo kód aplikace, řez bez runtime dopadu a projekt, který nasazuje uživatel (commit-only), slot neberou
// a dokumenty jiných řezů nechávají netrackované; v řezu s dokladem si slot bere už agent dokladu (ne commit před ním) a nasazení pak
// doklad commituje před nasazením, protože strom musí být čistý. Řez bez runtime dopadu neměří proti slotu a snímky nepořizuje; návrat nese prázdný slot a nula snímků.
import { argsStavby, kontrola, stub, e2ePass, oprava, hash, deploySeSlotem, SLOT, SLOT_JMENO, VETY_SLOTU, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const C0 = hash('commit řezu před dokladem 367')
const VEZMI = `dalkove.py slot vezmi ${CWD}`, NETRACKOVANE = 'nech netrackované, commituje je jejich řez'
// Řez s dokladem: běh 0 jen commitne, běh 1 nasadí na slot; kolo 1 E2E selže a oprava změní jen docs/ (commit bez nasazení).
const odpoved = l => {
  if (l === 'deploy:řez 05:0') return stub(l, { stav: 'commit-only', commit: C0, commit_zapisu: '', report_path: '', health: '' })
  if (l === 'deploy:řez 05:1') return deploySeSlotem(l, { commit: C0 })
  if (l === 'e2e:řez 05:1') return e2ePass(8, { vysledek: 'fail', pass: 7, fail: 1, fail_kriteria: ['AK3: scénář zastaral'] })
  if (l === 'fix-e2e:řez 05:1') return oprava({ zmenena_mista: ['docs/e2e/rez-05.md: AK3'] })
  if (l === 'deploy:řez 05:2') return stub(l, { stav: 'commit-only', commit_zapisu: '', report_path: '', health: '' })
  return null
}

export default {
  nazev: 'slot: varianty zadání nasazení, které nenasazují, slot neberou',
  blok: 'blok-stavby',
  args: argsStavby({ slot: SLOT, doklad_pred: true }),
  odpoved,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', pokusy: 1, slot: SLOT_JMENO })
    const d0 = k.jeden('deploy:řez 05:0'), d1 = k.jeden('deploy:řez 05:1'), d2 = k.jeden('deploy:řez 05:2')
    // Commit před dokladem a commit opravy mimo kód: bez slotu, jako v projektu bez něj.
    for (const [x, proc] of [[d0, 'commit řezu před dokladem'], [d2, 'commit opravy po E2E mimo kód aplikace']]) {
      k.ok(!!x && !VETY_SLOTU.test(x.prompt), `${proc}: zadání bez nasazení zmiňuje slot`)
      k.obsahuje(x, NETRACKOVANE, `${proc}: dokumenty jiných řezů zůstávají netrackované`)
    }
    k.obsahuje(d0, 'teď jen commitni řez, doklad vznikne nad tímto commitem a nasazení přijde potom', 'zadání commitu před dokladem'); k.obsahuje(d2, 'jen commitni, nic nenasazuj', 'zadání commitu opravy')
    // Nasazení řezu s dokladem: slot, čistý strom, doklad do commitu před nasazením (ne až se zápisem nasazení).
    k.obsahuje(d1, VEZMI, 'nasazení si bere slot'); k.neobsahuje(d1, NETRACKOVANE, 'věta o netrackovaných dokumentech v nasazení na slot')
    k.obsahuje(d1, `Commit řezu už existuje (${C0})`, 'commit řezu už existuje')
    k.obsahuje(d1, 'v poli commit vrať tento hash a doklad (jen docs/) commitni před nasazením s ostatními dokumenty běhu.', 'doklad se commituje před nasazením na slot')
    k.obsahuje(d1, 'co v docs/ ještě zbývá (i když commit řezu už existuje), commitni zprávou „docs: dokumenty běhu“', 'zbytek docs/ před nasazením')
    // Slot si běh v řezu s dokladem bere už před dokladem (agent dokladu, scénář 374), ne commitem před ním.
    k.pred(d0, k.jeden('doklad:řez 05')); k.obsahuje(k.jeden('doklad:řez 05'), VEZMI, 'doklad si bere slot')

    // Projekt bez slotu: doklad se commituje se zápisem nasazení jako dřív.
    const bez = await spust({ blok: 'blok-stavby', args: argsStavby({ doklad_pred: true }), odpoved })
    k.obsahuje(bez.volani.find(x => x.label === 'deploy:řez 05:1'), 'v poli commit vrať tento hash a doklad (jen docs/) commitni se zápisem nasazení.', 'projekt bez slotu: doklad se zápisem nasazení')

    // Řez bez runtime dopadu: jen commit, kritéria bez prohlížeče; nic o slotu ani snímcích, návrat s prázdným slotem.
    const bezDopadu = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT, runtime_dopad: false }), odpoved: () => null })
    const m = kontrola(bezDopadu.volani)
    m.navrat(bezDopadu.vysledek, { ok: true, vysledek: 'hotovo', slot: '', snimky_pocet: 0 })
    for (const x of bezDopadu.volani.filter(x => /^(deploy|kriteria):/.test(x.label))) m.ok(!VETY_SLOTU.test(x.prompt), `${x.label}: zadání řezu bez runtime dopadu zmiňuje slot nebo snímky`)
    m.obsahuje(m.jeden('deploy:řez 05:1'), NETRACKOVANE, 'dokumenty jiných řezů zůstávají netrackované'); m.jeden('kriteria:řez 05:1')
    m.ok(!bezDopadu.logy.some(l => /jméno slotu nevrátilo/.test(l)), 'commit bez nasazení se na jméno slotu neptá')
    k.chyby.push(...m.chyby.map(c => `bez runtime dopadu: ${c}`))

    // Projekt nasazuje uživatel (commit-only): běh nenasazuje nikam, tedy ani na slot. Žádné zadání slot nezmiňuje a návrat pole slotu nenese.
    const commitOnly = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT, deploy_mode: 'commit-only' }), odpoved: () => null })
    const c = commitOnly.volani.find(x => x.label === 'deploy:řez 05:1')
    k.ok(!!c && !c.prompt.includes(VEZMI) && c.prompt.includes(NETRACKOVANE) && c.prompt.includes('Projekt nasazuje uživatel nebo řez nemá runtime dopad: skonči commitem'), 'commit-only: zadání commitu bere slot')
    for (const x of commitOnly.volani) k.ok(!VETY_SLOTU.test(x.prompt), `commit-only, ${x.label}: zadání zmiňuje slot nebo snímky`)
    k.ok(commitOnly.vysledek && commitOnly.vysledek.vysledek === 'hotovo' && !['slot', 'snimky_pocet', 'snimky'].some(p => p in commitOnly.vysledek), `commit-only: návrat nese pole slotu: ${JSON.stringify(commitOnly.vysledek && Object.keys(commitOnly.vysledek).filter(p => /slot|snimky/.test(p)))}`)
    return k.chyby
  },
}
