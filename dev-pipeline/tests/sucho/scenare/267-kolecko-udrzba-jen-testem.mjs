// 267 · kolečko · 1.13.0 (spec B2, kontrakty 11 a 14): v režimu údržby se Povolení nerozšiřuje a majitele se na ně běh neptá.
// Kritérium E2E, jehož živé změření by potřebovalo zápis nebo výrobu dat mimo stálé Povolení dokumentu údržby, autor scénářů vynechá
// a vrátí v jen_testem; do rozhodnuti nejde, ani když ho tam agent vrátil. Stejně verifikátor E2E: kritérium, které by takový zápis
// potřebovalo, nevrací jako vadné (šlo by majiteli jako otázka), ale ve vlastním poli jen_testem. Zadání scénářů v údržbě mluví
// o plochách oprav běhu, ne o plochách vize. Návrat bloku nese jen_testem (jen když neprázdné) a soubor
// výsledku ho nese celé spolu s počty dluhu včetně bez_testu. Mimo údržbu schéma pole nemá a kritérium jde majiteli jako otázka.
import { argsKolecko, kontrola, oprava, testyDluhu, e2ePass, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const UDRZBA = `${CWD}/docs/udrzba.md`
const P1 = '[řez 03 · api] [oprava] apps/a.ts: upomínka se neodešle po změně termínu DLUH-267-1'
const P2 = '[řez 04 · api] [oprava] apps/a.ts: souběh dvou plateb DLUH-267-2'
const JT1 = 'AK4 Odeslání upomínky: změřit jde jen odesláním e-mailu zákazníkovi, stálé Povolení ho nepokrývá JT-267-1'
const JT2 = 'AK7 Storno platby: potřebuje zápis do platební brány mimo Povolení JT-267-2'
const JT3 = 'AK2 Export faktury: ověření by smazalo cizí fakturu, mazání Povolení nepokrývá JT-267-3'
const scenare = extra => ({ e2e_path: `${CWD}/docs/e2e/kolecko.md`, kriterii: 3, plochy: ['api'], e2e_sekce: [], ...extra })
const zaklad = l => {
  if (l === 'dluh:kolečko') return { celkem: 2, balicky: [{ soubory: ['apps/a.ts'], polozky: [{ id: 'D1', text: P1, radek: 8 }, { id: 'D2', text: P2, radek: 9 }] }] }
  if (/^fix:kolečko:dluh:1$/.test(l)) return oprava({ opravene_ids: ['D1'], testy: testyDluhu(['D1']), odmitnuto: [{ id: 'D2', duvod: 'souběh nejde testem vyvolat', druh: 'bez testu' }], zmenena_mista: ['apps/a.ts: upominka'] })
  return null
}
const ARGS = extra => argsKolecko({ vize: UDRZBA, rezim: 'udrzba', faze: ['dluh', 'bezpecnost'], dluh: 'vse', varky_dluhu: 1, ...extra })

export default {
  nazev: 'údržba: kritérium E2E mimo stálé Povolení jde do jen_testem, ne majiteli',
  blok: 'blok-kolecko',
  args: ARGS(),
  // Agent jedno kritérium vrátil správně v jen_testem a druhé (proti zadání) v rozhodnuti: obojí končí v jen_testem.
  // Verifikátor vrátí další takové kritérium ve svém poli jen_testem (a jedno zopakuje: v návratu je jednou).
  odpoved: l => zaklad(l) || (l === 'e2e-scénáře:kolečko' ? scenare({ jen_testem: [JT1], rozhodnuti: [JT2] }) : l === 'e2e:kolečko:1' ? e2ePass(3, { jen_testem: [JT3, JT1] }) : null),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', review_passed: true, jen_testem: [JT1, JT2, JT3], rozhodnuti: [] })
    k.rovno(v && v.dluh && v.dluh.bez_testu, 1, 'návrat.dluh.bez_testu')
    // Zadání autora scénářů v údržbě: vynechat, vrátit v jen_testem, neptat se majitele; Povolení z dokumentu údržby.
    const se = k.jeden('e2e-scénáře:kolečko')
    for (const t of ['nebo ho nenapiš a vrať v jen_testem; za neměřitelné ho nikdy nepiš.',
      'Údržbový běh Povolení nerozšiřuje a majitele se na ně neptá, proto tu otázka pro majitele neplatí: kritérium, jehož živé změření by potřebovalo zápis nebo výrobu dat mimo Povolení dokumentu údržby, do scénářů nepiš, nevracej ho v rozhodnuti a vrať ho v jen_testem (kritérium a proč, jednou větou); jeho opravu dokládá jen test.',
      `Povolení si přečti ze sekce „Mantinely a Povolení“ vize ${UDRZBA}.`]) k.obsahuje(se, t)
    k.neobsahuje(se, 'vrať v rozhodnuti s důvodem', 'pokyn vracet kritérium v rozhodnuti')
    k.pole(se, ['jen_testem', 'rozhodnuti'], 'SESTAV v údržbě')
    k.obsahuje(se, 'smoke průchod ploch, kterých se dotkly opravy tohoto běhu (commity kolečka), nejvýš 20 kritérií', 'plochy oprav běhu místo ploch vize'); k.neobsahuje(se, 'kterých se vize dotkla', 'plochy vize v údržbě')
    // Verifikátor E2E v údržbě: kritérium mimo Povolení do jen_testem, ne mezi vadná (ta by šla majiteli jako otázka).
    const ve = k.jeden('e2e:kolečko:1')
    k.obsahuje(ve, 'V údržbovém běhu se Povolení nerozšiřuje a otázka pro majitele tu neplatí: takové kritérium nevracej ve vadna_kriteria, vrať ho v jen_testem (kritérium a který zápis Povolení nepokrývá, jednou větou) a do žádného jiného seznamu ho nedávej.', 'pokyn verifikátoru v údržbě')
    k.pole(ve, ['jen_testem', 'vadna_kriteria'], 'E2E v údržbě')
    k.ok(logy.some(l => l === 'E2E scénáře kolečka: 2 kritérií mimo stálé Povolení vynecháno, opravu dokládá jen test (jen_testem); 1 z nich agent vrátil v rozhodnuti'), `log jen_testem: ${logy.filter(l => /jen_testem/.test(l)).join(' | ')}`)
    // Závěr: žádná otázka majiteli v journalu; soubor výsledku nese jen_testem celé a počty dluhu s bez_testu.
    const z = k.jeden('závěr:kolečko')
    k.obsahuje(z, 'sporné položky a vadná kritéria k rozhodnutí uživatele: [],', 'žádné rozhodnutí pro majitele')
    k.neobsahuje(z, 'otázka: rozšířit Povolení, nebo čekat', 'otázka majiteli v údržbě')
    k.obsahuje(z, `"dluh":{"polozek":2,"opraveno":1,"odmitnuto":1,"uz_vyreseno":0,"varek":1,"citelnost":{"polozek":0,"opraveno":0,"zbyva":0},"bez_testu":1},"jen_testem":${JSON.stringify([JT1, JT2, JT3])}`, 'dluh s bez_testu a jen_testem v JSON souboru výsledku')

    // Se souborem výsledku návrat nese jen_testem dál celé (follow-upy jen počtem).
    const soub = await spust({ blok: 'blok-kolecko', args: ARGS(), odpoved: l => zaklad(l) || (l === 'e2e-scénáře:kolečko' ? scenare({ jen_testem: [JT1] }) : l === 'závěr:kolečko' ? { ok: true, review_passed: true, chybejici_commity: [], vysledek_soubor: `${CWD}/docs/.vysledek-kolecko.json` } : null) })
    k.navrat(soub.vysledek, { ok: true, vysledek: 'hotovo', jen_testem: [JT1], vysledek_soubor: `${CWD}/docs/.vysledek-kolecko.json` })

    // Údržba bez takových kritérií: návrat pole nenese, soubor výsledku nese prázdný seznam.
    const bez = await spust({ blok: 'blok-kolecko', args: ARGS(), odpoved: zaklad })
    k.ok(bez.vysledek && bez.vysledek.vysledek === 'hotovo' && !('jen_testem' in bez.vysledek), `bez kritérií: návrat bez jen_testem: ${JSON.stringify(bez.vysledek && bez.vysledek.jen_testem)}`)
    k.ok(bez.volani.some(x => x.label === 'závěr:kolečko' && x.prompt.includes('"jen_testem":[]')), 'bez kritérií: prázdné jen_testem v souboru výsledku')

    // Dlouhý seznam návrat nad limit nepustí: jen_testem se krátí jako ostatní seznamy, celý je v souboru výsledku.
    const MOC = Array.from({ length: 40 }, (_, i) => `AK${i + 10} Kritérium ${i}: zápis mimo stálé Povolení ${'x'.repeat(200)} JT-267-M${i}`)
    const moc = await spust({ blok: 'blok-kolecko', args: ARGS(), odpoved: l => zaklad(l) || (l === 'e2e-scénáře:kolečko' ? scenare({ jen_testem: MOC }) : null) })
    const mv = moc.vysledek || {}
    k.ok(JSON.stringify(mv).length <= 5800 && mv.zkraceno && mv.zkraceno.jen_testem > 0, `dlouhý seznam: ${JSON.stringify(mv).length} znaků, zkraceno ${JSON.stringify(mv.zkraceno)}`)
    k.ok(moc.volani.some(x => x.label === 'závěr:kolečko' && x.prompt.includes('JT-267-M39')), 'dlouhý seznam: soubor výsledku nese poslední položku')

    // Mimo údržbu (stejná fáze i dluh, bez rezim): schéma pole jen_testem nemá, zadání vrací kritérium v rozhodnuti a jde majiteli jako otázka.
    const mimo = await spust({ blok: 'blok-kolecko', args: argsKolecko({ faze: ['dluh', 'bezpecnost'], varky_dluhu: 1 }), odpoved: l => zaklad(l) || (l === 'e2e-scénáře:kolečko' ? scenare({ jen_testem: [JT1], rozhodnuti: [JT2] }) : null) })
    const m = kontrola(mimo.volani)
    const ms = m.jeden('e2e-scénáře:kolečko')
    m.ok(ms && !ms.klice.includes('jen_testem'), 'schéma SESTAV mimo údržbu bez jen_testem'); m.obsahuje(ms, 'nebo ho nenapiš a vrať v rozhodnuti s důvodem; za neměřitelné ho nikdy nepiš. Nic jiného needituj.', 'zadání mimo údržbu jako dřív')
    m.neobsahuje(ms, 'Údržbový běh', 'věta údržby mimo údržbu'); m.obsahuje(ms, 'smoke průchod ploch, kterých se vize dotkla (z journalu), nejvýš 20 kritérií', 'plochy vize mimo údržbu')
    const mve = m.jeden('e2e:kolečko:1')
    m.ok(mve && !mve.klice.includes('jen_testem'), 'schéma E2E mimo údržbu bez jen_testem'); m.neobsahuje(mve, 'V údržbovém běhu', 'pokyn údržby verifikátoru mimo údržbu')
    m.rovno(mimo.vysledek && mimo.vysledek.rozhodnuti, [`[E2E kolečka · Povolení] ${JT2} · otázka: rozšířit Povolení, nebo čekat`], 'mimo údržbu jde kritérium majiteli jako otázka')
    m.ok(mimo.vysledek && !('jen_testem' in mimo.vysledek), 'mimo údržbu návrat bez jen_testem')
    k.chyby.push(...m.chyby.map(c => `mimo údržbu: ${c}`))
    return k.chyby
  },
}
