// 305 · stavba · 1.13.0 (spec E4): limit účtu před nasazením pole nasazeni_mozne nenese (agent nasazení se nespustil) a historie nasazení je
// prázdná. Druhá půlka položky: návrat po obnově, která review přeskočila a ze zastaveného běhu ho nepřevzala (po limitu soubor zastavení
// nevzniká), nese review.z_preruseneho_behu „nepreneseno“ místo nul; se souborem zastavení se počty převezmou a značka chybí. Malý řez
// obnovený od deploye přes cache bere počty review ze souboru zastavení (opravu po E2E a její review cache nepřehraje).
import { argsStavby, casti, kontrola, stub, e2ePass, oprava, hash, souborZastaveni, obnovaStavZeSouboru, NIC } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const limitOd = re => l => (re.test(l.replace(/^sonda:/, '')) ? NIC : null)
const AGENTI = { ok: true, vysledek: 'zastaveno', faze: 'agenti', infra: true, infra_trida: 'ucet', pokusy: 1 }
const NASAZENO = { commit_rezu: hash('rez 305'), head_shodny: true, nasazeni_dolozeno: true, provedene_kroky: [] }
const FAIL = e2ePass(8, { vysledek: 'fail', pass: 7, fail: 1, fail_kriteria: [{ kriterium: 'AK3 Automat výmazu', selhani: '500 na /zbytky' }] })

export default {
  nazev: 'limit účtu před nasazením: bez nasazeni_mozne; review nepřenesené přes obnovu',
  blok: 'blok-stavby',
  args: argsStavby(),
  odpoved: limitOd(/^verify:/),
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, AGENTI)
    k.ok(v && !('nasazeni_mozne' in v), `limit u brány: návrat bez nasazeni_mozne (${JSON.stringify(v && v.nasazeni_mozne)})`)
    k.rovno(v && v.nasazeni, [], 'historie nasazení prázdná')
    k.nic(/^deploy:/, 'nasazení před limitem neběželo')
    for (const re of [/^implement:/, /^review:/]) {
      const b = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: limitOd(re) })
      k.ok(b.vysledek && b.vysledek.faze === 'agenti' && !('nasazeni_mozne' in b.vysledek), `limit u ${re}: bez nasazeni_mozne`)
    }

    // Obnova bez cache nad doloženým nasazením přeskočí implementaci, review i bránu; soubor zastavení není, review není odkud převzít.
    const bezSouboru = await spust({ blok: 'blok-stavby', args: argsStavby({ obnova: { od_faze: 'deploy', znacka: 'Z305', pokus: 1, bez_cache: true } }), odpoved: l => l === 'obnova-stav:řez 05' ? NASAZENO : null })
    const m = kontrola(bezSouboru.volani)
    m.navrat(bezSouboru.vysledek, { ok: true, vysledek: 'hotovo' })
    m.nic(/^(implement|review|thermo|verify):/, 'přeskočené fáze')
    m.rovno(bezSouboru.vysledek && bezSouboru.vysledek.review, { z_preruseneho_behu: 'nepreneseno', security_commity: [] }, 'review nepřenesené místo nul')
    m.ok(bezSouboru.logy.some(l => /review zastaveného běhu není odkud převzít/.test(l)), 'log nepřeneseného review')
    k.chyby.push(...m.chyby.map(x => `obnova bez souboru: ${x}`))
    // Se souborem zastavení se počty převezmou a značka chybí.
    const seSouborem = await spust({ blok: 'blok-stavby', args: argsStavby({ obnova: { od_faze: 'deploy', znacka: 'Z305', pokus: 1, bez_cache: true } }), odpoved: l => l === 'obnova-stav:řez 05' ? { ...NASAZENO, review: { kola: 2, nalezu: 5, blokujicich: 1, fix_agentu: 3 } } : null })
    k.rovno(seSouborem.vysledek && seSouborem.vysledek.review, { kola: 2, nalezu: 5, blokujicich: 1, fix_agentu: 3, security_commity: [] }, 'review převzaté ze souboru zastavení')
    // Řez s částmi podle stavu, soubor nese jen části (bez pole review): části se převezmou, review je nepřenesené.
    const C = casti([['K1'], ['K2']])
    const jenCasti = await spust({ blok: 'blok-stavby', args: argsStavby({ casti: C, kontrakt_potreba: true, obnova: { od_faze: 'deploy', znacka: 'Z305', pokus: 1 } }),
      odpoved: l => l === 'obnova-stav:řez 05' ? { ...NASAZENO, brana_nad_head: true, strom_cisty: true, casti: [{ id: 'K1', hotovo: true, zrevidovano: true }, { id: 'K2', hotovo: true, zrevidovano: true }] } : null })
    k.rovno(jenCasti.vysledek && jenCasti.vysledek.review, { z_preruseneho_behu: 'nepreneseno', security_commity: [] }, 'soubor bez pole review: nepřeneseno')
    // Zastavení v běhu, který review nepřevzal, nese značku dál do návratu i do souboru zastavení.
    const zastaveno = await spust({ blok: 'blok-stavby', args: argsStavby({ obnova: { od_faze: 'deploy', znacka: 'Z305', pokus: 1, bez_cache: true } }),
      odpoved: l => l === 'obnova-stav:řez 05' ? { ...NASAZENO, bez_review: [{ commit: hash('x'), popis: 'oprava po E2E bez review' }] } : l === 'deploy:řez 05:1' ? stub(l, { stav: 'odlozeno', nejdriv: '2026-10-07T02:30:00+02:00', duvod: 'okno', commit: '' }) : null })
    k.rovno(zastaveno.vysledek && zastaveno.vysledek.review, { z_preruseneho_behu: 'nepreneseno' }, 'zastavený návrat: review nepřenesené')
    k.rovno((souborZastaveni(zastaveno.volani) || {}).review, { z_preruseneho_behu: 'nepreneseno' }, 'soubor zastavení nese značku dál')

    // Malý řez, odklad nasazení opravy po E2E, obnova od deploye přes cache: review před deployem z cache, opravu po E2E a její review
    // cache nepřehraje; počty jsou ze souboru zastavení (fix agent opravy po E2E se neztratí).
    const stavba = l => l === 'e2e:řez 05:1' ? FAIL : l === 'fix-e2e:řez 05:1' ? oprava({ zmenena_mista: ['apps/sucho/automat.ts: spust'] })
      : l === 'review:řez 05:oprava-e2e' ? stub(l, { nalezu: 2, blokujicich: 0 }) : l === 'deploy:řez 05:2' ? stub(l, { stav: 'odlozeno', nejdriv: '2026-10-07T02:30:00+02:00', duvod: 'okno', commit: '' }) : null
    const odklad = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: stavba })
    const soubor = souborZastaveni(odklad.volani)
    k.rovno(soubor && soubor.review, { kola: 1, nalezu: 2, blokujicich: 0, fix_agentu: 1 }, 'soubor zastavení: počty review s opravou po E2E')
    const obnova = await spust({ blok: 'blok-stavby', args: argsStavby({ obnova: { od_faze: 'deploy', znacka: 'Z305c', pokus: 1 } }), odpoved: l => l === 'obnova-stav:řez 05' ? obnovaStavZeSouboru(soubor) : l === 'e2e:řez 05:2' ? e2ePass(1, { pass_kriteria: ['AK3'] }) : null }, { cache: odklad.volani })
    k.rovno(obnova.vysledek && obnova.vysledek.review, { kola: 1, nalezu: 2, blokujicich: 0, fix_agentu: 1, security_commity: [] }, 'obnova přes cache: počty review ze souboru zastavení')
    // Tatáž obnova, soubor bez pole review (opis ho vynechal): oprava po E2E proběhla a její review není odkud vzít.
    const { review: _, ...bezReview } = soubor || {}
    const bezPoli = await spust({ blok: 'blok-stavby', args: argsStavby({ obnova: { od_faze: 'deploy', znacka: 'Z305d', pokus: 1 } }), odpoved: l => l === 'obnova-stav:řez 05' ? obnovaStavZeSouboru(bezReview) : l === 'e2e:řez 05:2' ? e2ePass(1, { pass_kriteria: ['AK3'] }) : null }, { cache: odklad.volani })
    k.rovno(bezPoli.vysledek && bezPoli.vysledek.review, { kola: 1, nalezu: 0, blokujicich: 0, fix_agentu: 0, z_preruseneho_behu: 'nepreneseno', security_commity: [] }, 'obnova přes cache bez pole review: počty přehraného review a značka')
    return k.chyby
  },
}
