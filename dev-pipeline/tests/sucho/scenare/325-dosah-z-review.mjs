// 325 · stavba · 1.13.0 (spec A6): bezpečnostní dosah řezu určuje i code-review stavby. Schéma REVIEW nese povinné bezpecnostni_dosah
// (boolean) a bezpecnostni_dosah_duvod; zadání review to říká jednou větou. Návrat stavby nese bezpecnostni_dosah {ano, duvod}: „ano“
// platí od kteréhokoli review řezu, i od review opravy po E2E, a i když PRD řeklo „ne“. Zastavení zapíše dosah z review do souboru
// zastavení a obnova, která review nepřehrává, ho odtud převezme. Stejný objekt jde i do souboru výsledku hotového řezu
// (docs/.vysledek-stavba-NN.json): orchestrátor ho po compactu nebo při startu rovnou finální fází z notifikace nemá.
import { argsStavby, casti, kontrola, stub, e2ePass, oprava, hash, souborZastaveni, obnovaStavZeSouboru } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const PRD_NE = { ano: false, duvod: 'PRD-NE-325 jen výpis za přihlášením' }
const FAIL = e2ePass(8, { vysledek: 'fail', pass: 7, fail: 1, fail_kriteria: [{ kriterium: 'AK3 Automat výmazu', selhani: '500 na /zbytky' }] })
const sDosahem = (l, duvod) => stub(l, { bezpecnostni_dosah: true, bezpecnostni_dosah_duvod: duvod })
const bezDosahu = l => /^review:/.test(l) ? stub(l, { bezpecnostni_dosah: false, bezpecnostni_dosah_duvod: '' }) : null

export default {
  nazev: 'bezpečnostní dosah z review: návrat stavby ho nese',
  blok: 'blok-stavby',
  args: argsStavby({ bezpecnostni_dosah: PRD_NE }),
  odpoved: l => l === 'review:řez 05:1' ? sDosahem(l, 'DOSAH-325 apps/api/auth.ts mění ověření tokenu') : null,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', bezpecnostni_dosah: { ano: true, duvod: 'review: DOSAH-325 apps/api/auth.ts mění ověření tokenu' } })
    const r = k.jeden('review:řez 05:1')
    k.pole(r, ['bezpecnostni_dosah', 'bezpecnostni_dosah_duvod'], 'REVIEW')
    k.ok(r && r.povinne.includes('bezpecnostni_dosah') && r.schema.properties.bezpecnostni_dosah.type === 'boolean', `REVIEW.bezpecnostni_dosah povinný boolean: ${r && r.povinne.join(', ')}`)
    k.ok(r && /přihlášení, oprávnění nebo vstupy od návštěvníka/.test(r.schema.properties.bezpecnostni_dosah.description), 'popis pole v schématu REVIEW')
    k.obsahuje(r, 'Vrať i bezpecnostni_dosah s důvodem, i když nález nemáš.', 'věta o dosahu v zadání review')
    // Soubor výsledku (JSON v zadání uzavření) nese totéž pole ve tvaru návratu.
    const vSouboru = b => { const u = b.volani.find(x => x.label === 'uzavření:řez 05'); const m = u && /přesně tento JSON, beze změny a bez zkracování: (\{.*\}); cestu vrať ve vysledek_soubor/s.exec(u.prompt); return m ? JSON.parse(m[1]).bezpecnostni_dosah : undefined }
    k.rovno(vSouboru({ volani }), v && v.bezpecnostni_dosah, 'soubor výsledku: bezpecnostni_dosah jako v návratu')
    k.rovno(vSouboru({ volani }), { ano: true, duvod: 'review: DOSAH-325 apps/api/auth.ts mění ověření tokenu' }, 'soubor výsledku: dosah z review')
    // Návrat se zapsaným souborem výsledku (jen počty seznamů) pole nese dál nahoře.
    const zapsano = await spust({ blok: 'blok-stavby', args: argsStavby({ bezpecnostni_dosah: PRD_NE }), odpoved: l => l === 'uzavření:řez 05' ? stub(l, { vysledek_soubor: 'docs/.vysledek-stavba-05.json' }) : this.odpoved(l) })
    k.rovno(zapsano.vysledek && zapsano.vysledek.bezpecnostni_dosah, { ano: true, duvod: 'review: DOSAH-325 apps/api/auth.ts mění ověření tokenu' }, 'návrat se zapsaným souborem: pole zůstává')

    // Review oprav: dosah najde až review opravy po E2E, ostatní review řekla „ne“.
    const poE2E = await spust({ blok: 'blok-stavby', args: argsStavby({ bezpecnostni_dosah: PRD_NE }), odpoved: l => l === 'e2e:řez 05:1' ? FAIL : l === 'fix-e2e:řez 05:1' ? oprava({ zmenena_mista: ['apps/api/role.ts: smiZapsat'] })
      : l === 'review:řez 05:oprava-e2e' ? sDosahem(l, 'DOSAH-325b oprava mění kontrolu role') : bezDosahu(l) })
    k.navrat(poE2E.vysledek, { ok: true, vysledek: 'hotovo', bezpecnostni_dosah: { ano: true, duvod: 'review: DOSAH-325b oprava mění kontrolu role' } })
    k.obsahuje(poE2E.volani.find(x => x.label === 'review:řez 05:oprava-e2e'), 'Vrať i bezpecnostni_dosah s důvodem', 'věta o dosahu v review opravy')
    // Řez s částmi: stačí review jedné části; důvody víc review se spojí.
    const C = { casti: casti([['K1'], ['K2']]), kontrakt_potreba: true }
    const sCastmi = await spust({ blok: 'blok-stavby', args: argsStavby(C), odpoved: l => l === 'review:řez 05:část K2:1' ? sDosahem(l, 'K2 čte vstup z formuláře') : l === 'review:řez 05:integrace:1' ? sDosahem(l, 'registrace tras bez kontroly role') : bezDosahu(l) })
    const d = sCastmi.vysledek && sCastmi.vysledek.bezpecnostni_dosah
    k.ok(d && d.ano === true && /K2 čte vstup z formuláře/.test(d.duvod) && /registrace tras bez kontroly role/.test(d.duvod), `řez s částmi: ${JSON.stringify(d)}`)
    // Všechna review i PRD řekly „ne“: návrat nese ne s důvodem PRD.
    const ne = await spust({ blok: 'blok-stavby', args: argsStavby({ bezpecnostni_dosah: PRD_NE }), odpoved: bezDosahu })
    k.navrat(ne.vysledek, { ok: true, vysledek: 'hotovo', bezpecnostni_dosah: { ano: false, duvod: 'PRD: PRD-NE-325 jen výpis za přihlášením' } })
    k.rovno(vSouboru(ne), { ano: false, duvod: 'PRD: PRD-NE-325 jen výpis za přihlášením' }, 'soubor výsledku: dosah „ne“')
    // Dosah neurčil nikdo (PRD pole neposlalo, review ho nevrátilo): návrat nese ano s důvodem „nezjištěno“.
    const nikdo = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: () => null })
    k.navrat(nikdo.vysledek, { ok: true, vysledek: 'hotovo', bezpecnostni_dosah: { ano: true, duvod: 'nezjištěno: PRD ani review stavby dosah nevrátily' } })
    k.rovno(vSouboru(nikdo), { ano: true, duvod: 'nezjištěno: PRD ani review stavby dosah nevrátily' }, 'soubor výsledku: nezjištěný dosah jako ano')

    // Zastavení a obnova bez přehrání review (bez_cache nad doloženým nasazením): dosah z review nese soubor zastavení.
    const zast = await spust({ blok: 'blok-stavby', args: argsStavby({ bezpecnostni_dosah: PRD_NE }), odpoved: l => l === 'review:řez 05:1' ? sDosahem(l, 'DOSAH-325c') : l === 'deploy:řez 05:1' ? stub(l, { stav: 'odlozeno', nejdriv: '2026-10-07T02:30:00+02:00', duvod: 'okno', commit: '' }) : null })
    const soubor = souborZastaveni(zast.volani)
    k.rovno(soubor && soubor.bezpecnostni_dosah, { ano: true, duvod: 'DOSAH-325c' }, 'soubor zastavení: dosah z review')
    const obnova = await spust({ blok: 'blok-stavby', args: argsStavby({ bezpecnostni_dosah: PRD_NE, obnova: { od_faze: 'deploy', znacka: 'Z325', pokus: 1, bez_cache: true } }),
      odpoved: l => l === 'obnova-stav:řez 05' ? obnovaStavZeSouboru(soubor, { commit_rezu: hash('r325'), head_shodny: true, nasazeni_dolozeno: true }) : null })
    const o = kontrola(obnova.volani)
    o.nic(/^review:/, 'review se po obnově nepřehrává')
    o.navrat(obnova.vysledek, { ok: true, vysledek: 'hotovo', bezpecnostni_dosah: { ano: true, duvod: 'review: DOSAH-325c' } })
    o.rovno(vSouboru(obnova), { ano: true, duvod: 'review: DOSAH-325c' }, 'soubor výsledku po obnově: dosah z review přerušeného běhu')
    o.pole(o.jeden('obnova-stav:řez 05'), ['bezpecnostni_dosah'], 'OBNOVA_STAV')
    k.chyby.push(...o.chyby.map(x => `obnova: ${x}`))
    // Bez review v běhu a bez souboru nese soubor zastavení null (starší hodnotu přepíše).
    const bezReview = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: l => l === 'deploy:řez 05:1' ? stub(l, { stav: 'odlozeno', nejdriv: '2026-10-07T02:30:00+02:00', duvod: 'okno', commit: '' }) : null })
    k.ok((souborZastaveni(bezReview.volani) || {}).bezpecnostni_dosah === null, 'soubor zastavení bez odpovědi review: null')
    return k.chyby
  },
}
