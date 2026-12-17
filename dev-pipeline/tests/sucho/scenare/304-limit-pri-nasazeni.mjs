// 304 · stavba · 1.13.0 (spec E4): limit účtu během nasazení. Agent nasazení byl spuštěn a nevrátil výsledek (ani sonda neodpověděla):
// zastavení s fází agenti nese nasazeni_mozne: true a historie nasazení položku se stavem „bez výsledku“; orchestrátor pak netvrdí,
// že nasazeno nic není. Platí i pro nasazení opravy po E2E. Commit před dokladem ani commit opravy mimo kód aplikace nenasazují,
// pole proto nenesou; pozdější nasazení s výsledkem pole zruší. Nálezy review A3 a A4: pole nese i opakování nasazení po odkladu bez
// doloženého zásahu, které nevrátilo výsledek (první volání odložilo, druhé nasadit mohlo), a naopak ho nenese deploy, který se vůbec
// nespustil (limit už u obnova-stav před ním, nebo spuštění selhalo výjimkou): takové volání nejde ani do historie nasazení.
import { argsStavby, kontrola, stub, e2ePass, oprava, NIC, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

// Agenti neběží od prvního volání, jehož label sedí na vzor: bez výsledku zůstane ono i jeho sonda.
const limitOd = (re, jinak = () => null) => l => (re.test(l.replace(/^sonda:/, '')) ? NIC : jinak(l))
const AGENTI = { ok: true, vysledek: 'zastaveno', faze: 'agenti', infra: true, infra_trida: 'ucet', pokusy: 1 }
const FAIL = e2ePass(8, { vysledek: 'fail', pass: 7, fail: 1, fail_kriteria: [{ kriterium: 'AK3 Automat výmazu', selhani: '500 na /zbytky' }] })

export default {
  nazev: 'limit účtu během nasazení: návrat nese nasazeni_mozne',
  blok: 'blok-stavby',
  args: argsStavby(),
  odpoved: limitOd(/^deploy:/),
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ...AGENTI, nasazeni_mozne: true })
    k.rovno(volani.filter(x => /deploy:/.test(x.label)).map(x => x.label), ['deploy:řez 05:1', 'deploy:řez 05:1', 'deploy:řez 05:1', 'sonda:deploy:řez 05:1'], 'tři volání nasazení a sonda')
    k.rovno(((v && v.nasazeni) || []).map(x => [x.k, x.stav, x.commit]), [[1, 'bez výsledku', '']], 'historie nasazení nese volání bez výsledku')
    k.ok(/agenti neběží: deploy:řez 05:1/.test(S(v && v.detail)), `návrat.detail: ${JSON.stringify(v && v.detail)}`)
    k.nic(/^(e2e|uzavření|diagnose):/, 'po limitu při nasazení nic neběží')

    // Limit až při nasazení opravy po E2E: první nasazení má výsledek, druhé ne.
    const druhe = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: limitOd(/^deploy:řez 05:2$/, l => l === 'e2e:řez 05:1' ? FAIL : l === 'fix-e2e:řez 05:1' ? oprava({ zmenena_mista: ['apps/sucho/automat.ts: spust'] }) : null) })
    k.navrat(druhe.vysledek, { ...AGENTI, nasazeni_mozne: true })
    k.rovno(((druhe.vysledek && druhe.vysledek.nasazeni) || []).map(x => [x.k, x.stav]), [[1, 'success'], [2, 'bez výsledku']], 'historie: první nasazení a druhé bez výsledku')

    // Commit řezu před dokladem nenasazuje: limit při něm pole nenese.
    const predDokladem = await spust({ blok: 'blok-stavby', args: argsStavby({ doklad_pred: true }), odpoved: limitOd(/^deploy:řez 05:0$/) })
    k.navrat(predDokladem.vysledek, AGENTI)
    k.ok(predDokladem.vysledek && !('nasazeni_mozne' in predDokladem.vysledek), 'commit před dokladem: bez nasazeni_mozne')
    // Commit opravy po E2E mimo kód aplikace nenasazuje a první nasazení výsledek mělo: pole chybí.
    const jenCommit = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: limitOd(/^deploy:řez 05:2$/, l => l === 'e2e:řez 05:1' ? FAIL : l === 'fix-e2e:řez 05:1' ? oprava({ zmenena_mista: ['scripts/mereni.mjs: zmer'] }) : null) })
    k.navrat(jenCommit.vysledek, AGENTI)
    k.ok(jenCommit.vysledek && !('nasazeni_mozne' in jenCommit.vysledek), 'commit opravy mimo kód aplikace: bez nasazeni_mozne')
    // Commit-only projekt: blok nenasazuje vůbec.
    const commitOnly = await spust({ blok: 'blok-stavby', args: argsStavby({ deploy_mode: 'commit-only' }), odpoved: limitOd(/^deploy:/) })
    k.navrat(commitOnly.vysledek, AGENTI)
    k.ok(commitOnly.vysledek && !('nasazeni_mozne' in commitOnly.vysledek), 'commit-only: bez nasazeni_mozne')
    // Nasazení bez výsledku (sonda odpoví, pokus selže) a v dalším pokusu limit jinde, až po nasazení s výsledkem: pole se zruší.
    const pozdeji = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: (l, p, o, st) => {
      if (l === 'deploy:řez 05:1') return NIC
      if (/^(sonda:)?e2e:/.test(l)) return NIC
      return null
    } })
    k.navrat(pozdeji.vysledek, { ...AGENTI, pokusy: 2 })
    k.ok(pozdeji.vysledek && !('nasazeni_mozne' in pozdeji.vysledek), `pozdější nasazení s výsledkem pole ruší: ${JSON.stringify(pozdeji.vysledek && pozdeji.vysledek.nasazeni_mozne)}`)
    k.rovno(((pozdeji.vysledek && pozdeji.vysledek.nasazeni) || []).map(x => [x.pokus, x.stav]), [[1, 'bez výsledku'], [2, 'success']], 'historie: bez výsledku a pak úspěšné nasazení')

    // A3: první nasazení vrátí odklad s podmínkou platnou jen při zásahu a bez doloženého zásahu, deploy běží jednou znovu a to volání
    // i sonda zůstanou bez výsledku. Druhý agent nasadit mohl: návrat nese pole a historie obě volání.
    const PZ = [{ popis: 'doměření předchozího řezu čeká', kontrola: 'dotaz na zmrazené tabulky', pravidlo: 'nasazení do zmrazených tabulek nezapisuje', plati: 'pri-zasahu' }]
    const ODKLAD = { stav: 'odlozeno', commit: '', nejdriv: '2026-11-08T06:00:00+01:00', duvod: 'doměření ještě neproběhlo', podminky: [{ popis: PZ[0].popis, vysledek: 'nesplneno', zmereno: 'čas doměření ještě nenastal' }] }
    const opakovani = await spust({ blok: 'blok-stavby', args: argsStavby({ deploy_podminky: PZ }), odpoved: (l, p, o, st) => l === 'deploy:řez 05:1' ? (st.pocty[l] === 1 ? ODKLAD : NIC) : l === 'sonda:deploy:řez 05:1' ? NIC : null })
    k.navrat(opakovani.vysledek, { ...AGENTI, nasazeni_mozne: true })
    k.rovno(((opakovani.vysledek && opakovani.vysledek.nasazeni) || []).map(x => [x.k, x.stav, x.pozn]), [[1, 'odlozeno', ''], [1, 'bez výsledku', 'opakování po odkladu bez zásahu']], 'historie: odklad a opakování bez výsledku')
    k.ok(opakovani.volani.filter(x => x.label === 'deploy:řez 05:1').length === 4, 'první volání a tři pokusy opakování')
    // Opakování s výsledkem pole nenese (stav nasazení je známý).
    const opakovaniOk = await spust({ blok: 'blok-stavby', args: argsStavby({ deploy_podminky: PZ }), odpoved: (l, p, o, st) => l === 'deploy:řez 05:1' && st.pocty[l] === 1 ? ODKLAD : limitOd(/^e2e:/)(l) })
    k.navrat(opakovaniOk.vysledek, AGENTI)
    k.ok(opakovaniOk.vysledek && !('nasazeni_mozne' in opakovaniOk.vysledek), 'opakování s výsledkem: bez nasazeni_mozne')

    // A4: obnova od deploye přes cache, limit už u obnova-stav. Deploy se nespustil: návrat pole nenese a historie nasazení je prázdná.
    const odklad = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: l => l === 'deploy:řez 05:1' ? stub(l, { stav: 'odlozeno', nejdriv: '2026-10-07T02:30:00+02:00', duvod: 'okno', commit: '' }) : null })
    const obnova = await spust({ blok: 'blok-stavby', args: argsStavby({ obnova: { od_faze: 'deploy-odklad', znacka: 'Z304', pokus: 1 } }), odpoved: limitOd(/^obnova-stav:/) }, { cache: odklad.volani })
    const o = kontrola(obnova.volani)
    o.navrat(obnova.vysledek, AGENTI)
    o.ok(obnova.vysledek && !('nasazeni_mozne' in obnova.vysledek), `limit u obnova-stav: bez nasazeni_mozne (${JSON.stringify(obnova.vysledek && obnova.vysledek.nasazeni_mozne)})`)
    o.rovno(obnova.vysledek && obnova.vysledek.nasazeni, [], 'historie nasazení bez volání, které se nespustilo')
    o.nic(/^deploy:/, 'deploy se po limitu u obnova-stav nespustil')
    k.chyby.push(...o.chyby.map(x => `limit u obnova-stav: ${x}`))
    // Spuštění nasazení selhalo výjimkou s textem limitu: agent se nespustil, pole ani položka historie nevzniknou.
    const vyjimka = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: l => { if (/^deploy:/.test(l)) throw new Error("usage limit; resets at 12pm: You've hit your weekly limit"); return null } })
    k.navrat(vyjimka.vysledek, AGENTI)
    k.ok(vyjimka.vysledek && !('nasazeni_mozne' in vyjimka.vysledek) && !(vyjimka.vysledek.nasazeni || []).length, `spuštění selhalo výjimkou: ${JSON.stringify(vyjimka.vysledek && [vyjimka.vysledek.nasazeni_mozne, vyjimka.vysledek.nasazeni])}`)
    return k.chyby
  },
}
