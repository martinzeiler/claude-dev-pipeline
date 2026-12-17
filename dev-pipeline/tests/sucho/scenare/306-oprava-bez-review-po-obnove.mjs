// 306 · stavba · 1.13.0 (spec E14, nález review A1): oprava po E2E, kterou review neprošlo (review nevrátilo výsledek, nebo nechalo
// blokující nález), jde do bez_review i tehdy, když ji commitne až nasazení po obnově. Zastavení na nasazení opravy zapíše do souboru
// zastavení oprava_po_e2e.bez_review: true; cesta s převzatým kolem 1 pak commit opravy přidá do bez_review stejně jako běh bez
// přerušení (stejný popis), takže ho kolečko dostane k review. Oprava, která review prošla, příznak nenese a do bez_review nejde.
import { argsStavby, kontrola, stub, e2ePass, oprava, hash, souborZastaveni, obnovaStavZeSouboru, NIC } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const KDY = '2026-10-07T02:30:00+02:00', OPRAVA = hash('oprava-306'), REZ = hash('rez-306')
const FAIL = e2ePass(8, { vysledek: 'fail', pass: 7, fail: 1, fail_kriteria: [{ kriterium: 'AK3 Automat výmazu', selhani: '500 na /zbytky' }] })
const POPIS = /^oprava po E2E \(pokus 1\) bez review: apps\/sucho\/automat\.ts: spust$/
const ODKLAD = l => stub(l, { stav: 'odlozeno', nejdriv: KDY, duvod: 'zakázané okno', commit: '' })
// review opravy: NIC = bez výsledku, null = výchozí stub (bez nálezů), objekt = vlastní návrat.
const stavba = (review, d2) => l => l === 'e2e:řez 05:1' ? FAIL : l === 'fix-e2e:řez 05:1' ? oprava({ zmenena_mista: ['apps/sucho/automat.ts: spust'] })
  : l === 'review:řez 05:oprava-e2e' ? review : l === 'deploy:řez 05:1' ? stub(l, { commit: REZ }) : l === 'deploy:řez 05:2' ? d2(l) : null
const obnova = (soubor, cache, extra = {}) => spust({ blok: 'blok-stavby', args: argsStavby({ obnova: { od_faze: 'deploy-odklad', znacka: extra.znacka || 'Z306', pokus: 1 } }),
  odpoved: l => l === 'obnova-stav:řez 05' ? obnovaStavZeSouboru(soubor, extra.stav) : l === 'deploy:řez 05:2' ? (extra.d2 || (x => stub(x, { commit: OPRAVA })))(l) : l === 'e2e:řez 05:2' ? e2ePass(1, { pass_kriteria: ['AK3'] }) : null }, { cache })

export default {
  nazev: 'oprava po E2E bez review: commit z nasazení po obnově jde do bez_review',
  blok: 'blok-stavby',
  args: argsStavby(),
  odpoved: stavba(NIC, ODKLAD),
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'zastaveno', faze: 'deploy-odklad', bez_review: [] })
    const soubor = souborZastaveni(volani)
    k.rovno(soubor && soubor.oprava_po_e2e, { zmenena_mista: ['apps/sucho/automat.ts: spust'], bez_review: true }, 'soubor zastavení: oprava_po_e2e s příznakem bez_review')
    if (!soubor) return k.chyby

    // Běh bez přerušení: commit opravy bez review v bez_review.
    const cely = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: stavba(NIC, l => stub(l, { commit: OPRAVA })) })
    const brCely = (cely.vysledek && cely.vysledek.bez_review) || []
    k.ok(brCely.length === 1 && brCely[0].commit === OPRAVA && POPIS.test(brCely[0].popis), `běh bez přerušení: ${JSON.stringify(brCely)}`)
    // Obnova od deploye: druhé nasazení opravu commitne a návrat ji vede v bez_review se stejným popisem.
    const po = await obnova(soubor, volani)
    const m = kontrola(po.volani)
    m.navrat(po.vysledek, { ok: true, vysledek: 'hotovo' })
    m.rovno(po.vysledek && po.vysledek.bez_review, brCely, 'po obnově stejné bez_review jako v běhu bez přerušení')
    m.pole(m.jeden('obnova-stav:řez 05'), ['oprava_po_e2e'], 'OBNOVA_STAV')
    m.ok(m.jeden('obnova-stav:řez 05') && 'bez_review' in m.jeden('obnova-stav:řez 05').schema.properties.oprava_po_e2e.properties, 'OBNOVA_STAV.oprava_po_e2e.bez_review')
    m.obsahuje(m.jeden('uzavření:řez 05'), `"bez_review":[{"commit":"${OPRAVA}"`, 'bez_review v souboru výsledku')
    k.chyby.push(...m.chyby.map(x => `obnova: ${x}`))

    // Nasazení po obnově je odložené znovu: nic se necommitlo, bez_review prázdné, příznak v souboru zůstává; třetí běh commit zapíše.
    const druhe = await obnova(soubor, volani, { d2: ODKLAD })
    k.navrat(druhe.vysledek, { ok: true, vysledek: 'zastaveno', faze: 'deploy-odklad', bez_review: [] })
    const s2 = souborZastaveni(druhe.volani)
    k.rovno(s2 && s2.oprava_po_e2e, soubor.oprava_po_e2e, 'druhé zastavení: příznak bez_review v souboru zůstává')
    // Nová značka jako u každé další obnovy: se stejnou by cache vrátila odklad druhého běhu.
    const treti = await obnova(s2, druhe.volani, { znacka: 'Z306-3' })
    k.rovno(treti.vysledek && treti.vysledek.bez_review, brCely, 'třetí běh: commit opravy v bez_review')
    // Nasazení po obnově vrátí commit, který byl posledním commitem řezu už před obnovou: oprava commitnutá není, nic se nezapíše.
    const stejny = await obnova(soubor, volani, { stav: { commit_pokusu: REZ }, d2: l => stub(l, { commit: REZ }) })
    k.rovno(stejny.vysledek && stejny.vysledek.bez_review, [], 'commit shodný s commitem před obnovou: bez zápisu')

    // Review opravy nechalo blokující nález neopravený: příznak i zápis jako u review bez výsledku.
    const BLOK = stub('review:řez 05:oprava-e2e', { nalezu: 1, blokujicich: 1, balicky: [] })
    const blok = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: stavba(BLOK, ODKLAD) })
    const sb = souborZastaveni(blok.volani)
    k.ok(sb && sb.oprava_po_e2e && sb.oprava_po_e2e.bez_review === true, `blokující nález po review opravy: ${JSON.stringify(sb && sb.oprava_po_e2e)}`)
    const poBlok = await obnova(sb, blok.volani)
    k.ok(((poBlok.vysledek && poBlok.vysledek.bez_review) || []).some(x => x.commit === OPRAVA && POPIS.test(x.popis)), `po obnově s blokujícím nálezem: ${JSON.stringify(poBlok.vysledek && poBlok.vysledek.bez_review)}`)
    // Oprava, která review prošla: bez příznaku a bez zápisu.
    const zrev = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: stavba(null, ODKLAD) })
    const sz = souborZastaveni(zrev.volani)
    k.rovno(sz && sz.oprava_po_e2e, { zmenena_mista: ['apps/sucho/automat.ts: spust'] }, 'zrevidovaná oprava: soubor bez příznaku')
    const poZrev = await obnova(sz, zrev.volani)
    k.rovno(poZrev.vysledek && poZrev.vysledek.bez_review, [], 'zrevidovaná oprava: bez_review prázdné')
    return k.chyby
  },
}
