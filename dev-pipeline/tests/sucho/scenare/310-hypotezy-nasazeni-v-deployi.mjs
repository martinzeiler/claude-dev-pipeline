// 310 · stavba · 1.13.0 (spec E5): pokyny orchestrátora k nasazení (hypotezy.nasazeni) jdou do zadání deploye doslova a celé, i do nasazení
// opravy po E2E; implementace je nedostane a commit-only nasazení taky ne. Cíle nasazení určuje mapa cesta → cíl z runbooku, pravidlo
// „apps packages“ je jen záloha; zadání žádá příkazy doslova a doklad prostředí a zápis nasazení nese u každého cíle řádek s příkazem.
// Rozpor pokynu s runbookem vrací deploy jako failed s infra: true (clovek): blok zastaví bez spotřeby pokusu a důvod jde orchestrátorovi.
import { argsStavby, kontrola, stub, e2ePass, oprava } from '../stuby.mjs'
import { spust } from '../harness.mjs'

// 1 500 znaků (mez args-bloku.py): blok nic neusekává, konec textu musí v zadání být.
const POKYN = `Nasaď i worker úloh (apps/ulohy) a API jen s --env production; ${'x'.repeat(1400)} KONEC-POKYNU-310`.padEnd(1500, '.')
const FAIL = e2ePass(8, { vysledek: 'fail', pass: 7, fail: 1, fail_kriteria: [{ kriterium: 'AK2 Fronta úloh', selhani: 'úloha se nespustí' }] })
const ARGS = { hypotezy: { text: 'TEXT-ORCHESTRATORA-310', nasazeni: POKYN } }

export default {
  nazev: 'hypotezy.nasazeni v zadání deploye, cíle podle mapy runbooku',
  blok: 'blok-stavby',
  args: argsStavby(ARGS),
  odpoved(label) {
    if (label === 'e2e:řez 05:1') return FAIL
    if (label === 'fix-e2e:řez 05:1') return oprava({ zmenena_mista: ['apps/ulohy/fronta.ts: spust'] })
    return null
  },
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', pokusy: 1 })
    k.rovno(POKYN.length, 1500, 'délka pokynu ve scénáři')
    for (const l of ['deploy:řez 05:1', 'deploy:řez 05:2']) {
      const d = k.jeden(l)
      k.obsahuje(d, `Pokyny orchestrátora k tomuto nasazení, doslova: „${POKYN}“`, 'pokyny orchestrátora doslova a celé')
      k.obsahuje(d, 'když runbooku nebo pokynům majitele odporují, mezi nimi nevybírej: nic nenasazuj a vrať failed s infra: true, infra_trida: clovek a důvodem', 'rozpor s runbookem je failed s důvodem')
      k.neobsahuje(d, 'TEXT-ORCHESTRATORA-310', 'volný text hypotéz (patří implementaci)')
    }
    const d1 = k.jeden('deploy:řez 05:1')
    k.obsahuje(d1, 'Cíle nasazení (aplikace, worker, úloha) urči z mapy cesta → cíl v runbooku nad git diff --stat <báze>..HEAD a nasaď každý cíl, do jehož cest diff sahá', 'cíle podle mapy runbooku')
    k.obsahuje(d1, 'jen když runbook mapu nemá, platí záloha git diff --stat <báze>..HEAD -- apps packages a importy změněných balíčků', 'pravidlo apps packages jen jako záloha')
    k.obsahuje(d1, 'každý spuštěný nasazovací příkaz vrať doslova v prikazy (cil, prikaz)', 'příkazy doslova')
    k.obsahuje(d1, 'po nasazení pořiď za každý nasazený cíl doklad prostředí, který runbook předepisuje', 'doklad prostředí')
    k.obsahuje(d1, 'u každého cíle řádek „příkaz: <nasazovací příkaz doslova>“ s hodnotou tajemství nahrazenou jménem proměnné', 'řádek příkazu v zápisu nasazení')
    k.neobsahuje(d1, 'Co nasadit, urči podle git diff --stat <báze>..HEAD -- apps packages', 'staré pravidlo jako hlavní')
    k.pole(d1, ['prikazy', 'kriticke_cesty'], 'DEPLOY')
    const pr = d1 && d1.schema.properties.prikazy
    k.rovno(pr && pr.items && pr.items.required, ['cil', 'prikaz'], 'DEPLOY.prikazy: položka {cil, prikaz}')
    const im = k.jeden('implement:řez 05:1')
    k.obsahuje(im, 'TEXT-ORCHESTRATORA-310', 'volný text hypotéz v implementaci'); k.neobsahuje(im, 'KONEC-POKYNU-310', 'pokyny k nasazení v implementaci')

    // Commit-only: blok nenasazuje, pokyny k nasazení v zadání nejsou.
    const co = await spust({ blok: 'blok-stavby', args: argsStavby({ ...ARGS, deploy_mode: 'commit-only' }), odpoved: () => null })
    const m = kontrola(co.volani)
    m.navrat(co.vysledek, { ok: true, vysledek: 'hotovo' })
    m.neobsahuje(m.jeden('deploy:řez 05:1'), 'KONEC-POKYNU-310', 'pokyny k nasazení u commit-only'); m.neobsahuje(m.jeden('deploy:řez 05:1'), 'z mapy cesta → cíl', 'cíle nasazení u commit-only')
    k.chyby.push(...m.chyby.map(x => `commit-only: ${x}`))

    // Bez pokynů věta v zadání není.
    const bez = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: () => null })
    const b = kontrola(bez.volani)
    b.neobsahuje(b.jeden('deploy:řez 05:1'), 'Pokyny orchestrátora k tomuto nasazení', 'věta o pokynech bez pokynů')
    k.chyby.push(...b.chyby.map(x => `bez pokynů: ${x}`))

    // Rozpor s runbookem: zastavení bez pokusu, důvod v detailu, nic dalšího neběží.
    const ROZPOR = 'rozpor pokynu s runbookem: pokyn žádá --env production, runbook (Nasazení, API) předepisuje --env prod'
    const roz = await spust({ blok: 'blok-stavby', args: argsStavby(ARGS), odpoved: l => l === 'deploy:řez 05:1' ? stub(l, { stav: 'failed', infra: true, infra_trida: 'clovek', duvod: ROZPOR, commit: '' }) : null })
    const r = kontrola(roz.volani)
    r.navrat(roz.vysledek, { ok: true, vysledek: 'zastaveno', faze: 'deploy-infra', infra: true, detail: ROZPOR, pokusy: 1 })
    r.nic(/^(e2e:|implement:řez 05:2|diagnose:)/, 'rozpor nespotřebuje pokus')
    k.chyby.push(...r.chyby.map(x => `rozpor s runbookem: ${x}`))
    return k.chyby
  },
}
