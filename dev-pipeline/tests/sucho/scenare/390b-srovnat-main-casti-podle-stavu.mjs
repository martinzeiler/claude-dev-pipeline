// 390b · stavba · řez s částmi, který po commitu stál na srovnání s hlavní větví: obnova s od_faze srovnat-main (obnova_od z návratu) jde
// podle stavu. První volání je obnova-stav; commit řezu ve větvi dokládá implementaci i review, takže se nic nestaví znovu (cache by po
// předávce hotové části přehrála živě) a běží brána, nasazení, E2E a uzavření. Bez commitu řezu běží pokus celý. Samotné od_faze brana jde
// dál přes cache. Červená brána po srovnání vede do pokusu 2 s opravou, hotové části se nestaví. Doklad před migrací se pořídí, když chybí.
// Malý řez s bez_cache (plugin se mezitím změnil) jde stejně, bez refreshe PRD.
import { argsStavby, casti, kontrola, hash, stub, deploySeSlotem, SLOT, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const Z = 'ZNACKA-390b', C = hash('commit řezu 390b'), DOKLAD = `${CWD}/docs/e2e/rez-05-doklad-pred.md`
const CASTI = { casti: casti([['K1'], ['K2']]), kontrakt_potreba: true }
const HOTOVE = [{ id: 'K1', hotovo: true, zrevidovano: true }, { id: 'K2', hotovo: true, zrevidovano: true }]
const STAV = { commit_rezu: '', commit_pokusu: C, head_shodny: false, nasazeni_dolozeno: false, provedene_kroky: [], brana_nad_head: false, strom_cisty: true, casti: HOTOVE, review: { kola: 2, nalezu: 5, blokujicich: 0, fix_agentu: 3 } }
const beh = (stav, x = {}, odpoved = () => null, volby = {}) => spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT, ...CASTI, ...x, obnova: { od_faze: 'srovnat-main', znacka: Z, pokus: 1, ...(x.obnova || {}) } }),
  odpoved: (l, ...r) => odpoved(l, ...r) || (l === 'obnova-stav:řez 05' ? stav : l === 'deploy:řez 05:1' ? deploySeSlotem(l, { commit: C }) : null) }, volby)
const labely = b => b.volani.map(x => x.label)

export default {
  nazev: 'řez s částmi po srovnání s hlavní větví: obnova od brány podle stavu, části se nestaví znovu',
  blok: 'blok-stavby',
  args: argsStavby({ slot: SLOT, ...CASTI, obnova: { od_faze: 'srovnat-main', znacka: Z, pokus: 1 } }),
  odpoved: l => l === 'obnova-stav:řez 05' ? STAV : l === 'deploy:řez 05:1' ? deploySeSlotem(l, { commit: C }) : null,
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', pokusy: 1, commit_hlavni: C })
    k.ok(v && v.review.kola === 2 && v.review.nalezu === 5 && v.review.fix_agentu === 3, `review přerušeného běhu v návratu: ${JSON.stringify(v && v.review)}`)
    k.rovno(volani.map(x => x.label), ['obnova-stav:řez 05', 'verify:řez 05:1', 'deploy:řez 05:1', 'e2e:řez 05:1', 'uzavření:řez 05'], 'volání obnovy')
    k.obsahuje(k.jeden('verify:řez 05:1'), Z, 'značku obnovy v bráně')
    k.ok(logy.some(l => /obnova po srovnání s hlavní větví nad commitem řezu/.test(l)), 'log obnovy po srovnání')

    const spinavy = await beh({ ...STAV, strom_cisty: false })
    k.rovno(labely(spinavy), volani.map(x => x.label), 'necommitnutý zbytek ve stromě stavbu nevrací')
    const bezCommitu = await beh({ ...STAV, commit_pokusu: '' })
    k.ok(labely(bezCommitu).includes('implement:řez 05:kontrakt:1'), 'bez commitu řezu celý pokus')

    // Od brány bez srovnání se nic nemění: první volání není obnova-stav, fáze před bránou se mají vrátit z cache.
    const odBrany = await beh(STAV, { obnova: { od_faze: 'brana' } })
    k.ok(labely(odBrany)[0] !== 'obnova-stav:řez 05' && labely(odBrany).includes('implement:řez 05:kontrakt:1'), `od_faze brana jde přes cache: ${labely(odBrany)[0]}`)

    // Brána nad sloučeným stromem je červená i po opravě: pokus 2 opravuje, části K1 a K2 se nestaví znovu. Totéž bez souboru zastavení.
    for (const [co, stav] of [['se souborem zastavení', STAV], ['bez souboru zastavení', { ...STAV, casti: [], review: undefined }]]) {
      const cervena = await beh(stav, {}, l => /^verify:řez 05:[12]$/.test(l) ? stub(l, { exit_kod: 1, zelene: false, selhavajici: ['apps/a.test.ts'] }) : null)
      const ls = labely(cervena)
      k.ok(ls.includes('fix-brana:řez 05') && ls.some(l => /^verify:řez 05:p2:1$/.test(l)), `${co}: pokus 2 s bránou: ${JSON.stringify(ls)}`)
      k.ok(!ls.some(l => /^implement:řez 05:(kontrakt|část)/.test(l)), `${co}: části se nestaví znovu: ${JSON.stringify(ls)}`)
    }

    // Zastavení přišlo z dokladu před migrací: doklad ještě není, obnova ho po bráně pořídí. Existující platí.
    const sDokladem = (stav) => beh(stav, { doklad_pred: true }, l => l === 'deploy:řez 05:0' ? stub(l, { stav: 'commit-only', commit: C, commit_zapisu: '', report_path: '', health: '' }) : l === 'doklad:řez 05' ? { ok: true, path: DOKLAD, souhrn: 's', slot: 'zk1' } : null)
    k.rovno(labely(await sDokladem(STAV)), ['obnova-stav:řez 05', 'verify:řez 05:1', 'deploy:řez 05:0', 'doklad:řez 05', 'deploy:řez 05:1', 'e2e:řez 05:1', 'uzavření:řez 05'], 'chybějící doklad se pořídí po bráně')
    k.rovno(labely(await sDokladem({ ...STAV, doklad_pred: DOKLAD })), volani.map(x => x.label), 'existující doklad platí')

    // Druhé zastavení téže obnovy: doklad nedostal slot. Implementaci cache nemá (běh šel podle stavu), od dokladu by se řez postavil znovu:
    // návrat proto vede zpátky na srovnat-main. Obnova odjinud vrací doklad jako dřív.
    const druhe = await beh(STAV, { doklad_pred: true }, l => l === 'deploy:řez 05:0' ? stub(l, { stav: 'commit-only', commit: C, commit_zapisu: '', report_path: '', health: '' }) : l === 'doklad:řez 05' ? { ok: false, path: '', bez_slotu: true, duvod: 'obsazeno' } : null)
    k.navrat(druhe.vysledek, { vysledek: 'zastaveno', faze: 'ceka-na-slot', obnova_od: 'srovnat-main' })
    const prvni = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT, ...CASTI, doklad_pred: true }), odpoved: l => l === 'doklad:řez 05' ? { ok: false, path: '', bez_slotu: true, duvod: 'obsazeno' } : null })
    k.navrat(prvni.vysledek, { vysledek: 'zastaveno', faze: 'ceka-na-slot', obnova_od: 'doklad' })

    // Malý řez: bez_cache nad commitem řezu taky od brány, bez refreshe PRD.
    const maly = await beh(STAV, { casti: [], kontrakt_potreba: false, prd_stale: ['04'], obnova: { bez_cache: true } })
    k.rovno(labely(maly), volani.map(x => x.label), 'malý řez s bez_cache')
    return k.chyby
  },
}
