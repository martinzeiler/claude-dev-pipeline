// 374 · stavba · projekt se zkušebním slotem a řez s dokladem před migrací: slot má vlastní databázi a migrace řezu se použije na ni,
// proto doklad patří k datům slotu, ne produkce. Běh si slot bere už před dokladem: po commitu řezu bez nasazení (běh 0, slot nebere)
// dostane agent dokladu jako první krok dalkove.py slot vezmi se všemi výsledky (kódy 0, 4, 2 a cokoli jiného), větu, že doklad pořizuje
// nad daty drženého slotu a produkci nečte, a jméno slotu do hlavičky dokladu. Schéma dokladu nese slot a bez_slotu. Jméno slotu z dokladu
// platí, i když ho nasazení potom nevrátí. Chyba skriptu jiná než kód 4 je selhání dokladu jako chybějící přístup (jeden pokus navíc,
// pak selhání fáze doklad). Projekt bez slotu má zadání i schéma dokladu beze změny a bez_slotu v něm blok nezastaví.
import { argsStavby, kontrola, rozhrani, stub, hash, deploySeSlotem, SLOT, SLOT_JMENO, VETY_SLOTU, CWD, PLUGIN } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const C0 = hash('commit řezu před dokladem 374'), DOKLAD = `${CWD}/docs/e2e/rez-05-doklad-pred.md`, PRISTUP = 'PRISTUP-374 databáze přes wrangler d1'
const VEZMI = `Jako první krok spusť mimo sandbox \`python3 ${PLUGIN}/scripts/dalkove.py slot vezmi ${CWD} --nasazeni\``
const odpoved = (dokladSlot = SLOT_JMENO, nasazeni = deploySeSlotem) => l => {
  if (l === 'deploy:řez 05:0') return stub(l, { stav: 'commit-only', commit: C0, commit_zapisu: '', report_path: '', health: '' })
  if (l === 'doklad:řez 05') return { ok: true, path: DOKLAD, souhrn: 'tabulka zajezdy: 412 řádků', ...(dokladSlot ? { slot: dokladSlot } : {}) }
  if (l === 'deploy:řez 05:1') return nasazeni(l, { commit: C0 })
  return null
}

export default {
  nazev: 'slot: doklad před migrací nad daty slotu, slot se bere už před dokladem',
  blok: 'blok-stavby',
  args: argsStavby({ slot: SLOT, doklad_pred: true, app_pristup: PRISTUP }),
  odpoved: odpoved(),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', pokusy: 1, commit: C0, commit_hlavni: C0, slot: SLOT_JMENO, doklad_pred: DOKLAD })
    const d0 = k.jeden('deploy:řez 05:0'), dk = k.jeden('doklad:řez 05'), d1 = k.jeden('deploy:řez 05:1')
    k.pred(d0, dk); k.pred(dk, d1)
    k.pocet(/^doklad:/, 1, 'doklad jednou')
    for (const t of ['Běh nasazuje na zkušební slot a migrace řezu se použije na databázi slotu: doklad pořizuješ nad daty drženého slotu, produkci nečteš.',
      `${VEZMI} (skript jen zapíše záznam o drženém slotu, nic nenasazuje).`,
      'Kód 0: výstup nese řádek „slot: <jméno> …“ a pod ním adresy slotu; slot drží tento běh, jeho jméno vrať v poli slot a zapiš do hlavičky dokladu.',
      'Kód 4: běh slot nemá (žádný není volný, nebo držený slot nese cizí commit); doklad nepiš a vrať ok: false, bez_slotu: true a poslední řádek výstupu v duvod.',
      'Kód 2, jakýkoli jiný kód, pád skriptu nebo výstup bez řádku „slot:“: doklad nepiš a vrať ok: false s výstupem příkazu v duvod, bez_slotu nevyplňuj.',
      'K datům slotu se dostaneš podle CLAUDE.md projektu a pokynů k prostředí z tohoto zadání.',
      `(pokyny majitele k prostředí: ${PRISTUP})`,
      `čas, revize (commit řezu ${C0}), jméno slotu, každý dotaz doslova a jeho výsledek`]) k.obsahuje(dk, t)
    // Slot se bere dřív, než agent sáhne na data: věta stojí před pokyny k dotazům.
    if (dk) k.ok(dk.prompt.indexOf(VEZMI) > 0 && dk.prompt.indexOf(VEZMI) < dk.prompt.indexOf('má sekci „Doklad před nasazením“'), 'slot vezmi stojí před pokyny k dokladu')
    k.pole(dk, ['slot', 'bez_slotu', 'ok', 'path'], 'DOKLAD')
    k.agent(dk, 'dev-pipeline:doklad', 'sonnet', 'medium')
    // Commit před dokladem slot nebere; nasazení si ho bere znovu (skript slot, který běh drží, vrátí).
    k.ok(!!d0 && !VETY_SLOTU.test(d0.prompt), 'commit řezu před dokladem zmiňuje slot')
    k.obsahuje(d1, `dalkove.py slot vezmi ${CWD}`, 'nasazení si bere slot'); k.obsahuje(d1, `migraci aplikuj jen když existuje ${DOKLAD}`, 'nasazení s dokladem slotu')
    rozhrani(k, volani)

    // Nasazení jméno slotu nevrátilo: platí slot, který vzal doklad.
    const zDokladu = await spust({ blok: 'blok-stavby', args: this.args, odpoved: odpoved(SLOT_JMENO, stub) })
    k.navrat(zDokladu.vysledek, { ok: true, vysledek: 'hotovo', slot: SLOT_JMENO })
    k.ok(zDokladu.logy.some(l => l === `deploy běh 1: projekt má zkušební slot a nasazení jméno slotu nevrátilo (platí ${SLOT_JMENO}, který běh už drží)`), `log: ${JSON.stringify(zDokladu.logy.filter(l => /slot/.test(l)))}`)

    // Chyba skriptu jiná než kód 4 (ok: false bez bez_slotu): jeden pokus navíc a pak selhání fáze doklad, blok nezastavuje.
    const chyba = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT, doklad_pred: true, max_pokusu: 1 }), odpoved: l => l === 'doklad:řez 05' ? { ok: false, path: '', duvod: 'slot vezmi skončil kódem 2: tabulka slotů nejde přečíst' } : odpoved()(l) })
    const m = kontrola(chyba.volani)
    m.navrat(chyba.vysledek, { ok: true, vysledek: 'selhalo', faze: 'doklad', pokusy: 1 })
    m.ok(/^doklad před migrací nejde pořídit: slot vezmi skončil kódem 2/.test((chyba.vysledek && chyba.vysledek.detail) || ''), `detail: ${chyba.vysledek && chyba.vysledek.detail}`)
    m.pocet(/^doklad:/, 2, 'doklad s jedním pokusem navíc'); m.nic(/^(deploy:řez 05:1$|uzavření:řez 05:zastaveno)/, 'bez dokladu se nenasazuje ani nezastavuje')
    k.chyby.push(...m.chyby.map(c => `chyba skriptu: ${c}`))

    // Projekt bez slotu: zadání i schéma dokladu beze změny; bez_slotu z agenta v něm není čekání na slot, doklad prostě selhal.
    const bez = await spust({ blok: 'blok-stavby', args: argsStavby({ doklad_pred: true, app_pristup: PRISTUP }), odpoved: odpoved('') })
    const b = bez.volani.find(x => x.label === 'doklad:řez 05')
    k.ok(!!b && !VETY_SLOTU.test(b.prompt) && !b.klice.includes('slot') && !b.klice.includes('bez_slotu'), 'doklad projektu bez slotu zmiňuje slot nebo nese jeho pole')
    k.obsahuje(b, `Úkol: doklad stavu před nasazením řezu 05. PRD (${CWD}/docs/prd/rez-05-sucho.md) má sekci „Doklad před nasazením“`, 'začátek zadání dokladu bez věty o slotu')
    k.obsahuje(b, `čas, revize (commit řezu ${C0}), každý dotaz doslova a jeho výsledek`, 'hlavička dokladu bez jména slotu')
    const bezStop = await spust({ blok: 'blok-stavby', args: argsStavby({ doklad_pred: true, max_pokusu: 1 }), odpoved: l => l === 'doklad:řez 05' ? { ok: false, path: '', bez_slotu: true, duvod: 'slot: zadny volny' } : odpoved('')(l) })
    k.navrat(bezStop.vysledek, { ok: true, vysledek: 'selhalo', faze: 'doklad' })
    k.ok(!logy.some(l => /jméno slotu nevrátilo/.test(l)), 'log o chybějícím jménu slotu při vráceném slotu')
    return k.chyby
  },
}
