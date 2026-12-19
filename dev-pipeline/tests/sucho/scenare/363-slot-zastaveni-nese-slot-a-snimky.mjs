// 363 · stavba · projekt se zkušebním slotem: blok se zastaví až při druhém nasazení (oprava po E2E), kdy běh slot už drží a kolo 1 E2E
// pořídilo snímky. Skript slot nevrátil (držený slot nese cizí commit, kód 4): agent vrací bez-slotu, blok zastaví s fází ceka-na-slot
// a návrat i soubor zastavení nesou slot z prvního nasazení; soubor nese i snímky kola 1 vedle jeho verdiktů. Obnova od deploye je přes
// obnova-stav převezme (schéma i zadání obnova-stav je v projektu se slotem jmenují): kolo 1 se neměří znovu, soubor výsledku nese snímky
// kola 1 doplněné o snímek z kola 2 a návrat nese slot, i když nasazení po obnově jeho jméno nevrátilo.
import { argsStavby, kontrola, stub, e2ePass, oprava, deploySeSlotem, deployBezSlotu, snimek, souborZastaveni, souborVysledku, obnovaStavZeSouboru, SLOT, SLOT_JMENO, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const Z = 'ZNACKA-363', CIZI = 'slot: zk1 nese cizí commit 9f3c2aa · větev vize/jina'
const R1 = `${CWD}/docs/reviews/rez-05-p1-e2e-kolo-1.md`, R2 = `${CWD}/docs/reviews/rez-05-p1-e2e-kolo-2.md`
const KOLO1 = [snimek('vypis', 'pred'), snimek('vypis', 'po'), snimek('detail', 'pred'), snimek('detail', 'po')]
const PO_OPRAVE = { ...snimek('detail', 'po'), popis: 'detail po opravě' }
const FAIL = e2ePass(8, { vysledek: 'fail', pass: 7, fail: 1, fail_kriteria: [{ kriterium: 'AK3 Detail zájezdu', selhani: 'cena chybí' }], report_path: R1, snimky: KOLO1 })

export default {
  nazev: 'slot: zastavení při druhém nasazení nese slot a snímky, obnova je převezme',
  blok: 'blok-stavby',
  args: argsStavby({ slot: SLOT }),
  odpoved(label) {
    if (label === 'deploy:řez 05:1') return deploySeSlotem(label)
    if (label === 'e2e:řez 05:1') return FAIL
    if (label === 'fix-e2e:řez 05:1') return oprava({ zmenena_mista: ['apps/sucho/detail.ts: cena'] })
    if (label === 'deploy:řez 05:2') return deployBezSlotu(label, { duvod: CIZI })
    return null
  },
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'zastaveno', faze: 'ceka-na-slot', obnova_od: 'deploy', detail: CIZI, pokusy: 1, slot: SLOT_JMENO })
    k.ok(v && !('infra' in v) && !('nejdriv' in v), 'zastavení bez infra a bez nejdriv')
    const soubor = souborZastaveni(volani)
    k.ok(!!soubor, 'zadání uzavření zastaveno nenese JSON souboru zastavení')
    if (!soubor) return k.chyby
    k.rovno([soubor.faze, soubor.slot], ['ceka-na-slot', SLOT_JMENO], 'soubor zastavení: fáze a slot')
    k.rovno(soubor.snimky, [KOLO1[2], KOLO1[3], KOLO1[0], KOLO1[1]], 'soubor zastavení: snímky kola 1 po stránkách')
    k.rovno(soubor.e2e_kolo1 && soubor.e2e_kolo1.fail_kriteria, ['AK3 Detail zájezdu: cena chybí'], 'soubor zastavení: verdikty kola 1')

    const beh = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT, obnova: { od_faze: 'ceka-na-slot', znacka: Z, pokus: 1 } }),
      odpoved: l => l === 'obnova-stav:řez 05' ? obnovaStavZeSouboru(soubor, { slot: soubor.slot, snimky: soubor.snimky })
        : l === 'e2e:řez 05:2' ? e2ePass(1, { pass_kriteria: ['AK3'], report_path: R2, snimky: [PO_OPRAVE] }) : null }, { cache: volani })
    const o = kontrola(beh.volani)
    // Nasazení po obnově jméno slotu nevrátilo (výchozí stub): platí slot ze souboru zastavení.
    o.navrat(beh.vysledek, { ok: true, vysledek: 'hotovo', pokusy: 1, slot: SLOT_JMENO, snimky_pocet: 4 })
    o.rovno(beh.volani.filter(x => !x.z_cache).map(x => x.label), ['obnova-stav:řez 05', 'deploy:řez 05:2', 'e2e:řez 05:2', 'uzavření:řez 05'], 'živá volání obnovy')
    const os = o.jeden('obnova-stav:řez 05')
    o.pole(os, ['slot', 'snimky', 'e2e_kolo1'], 'OBNOVA_STAV'); o.obsahuje(os, 'slot a snimky z téhož souboru beze změny (všechny položky; jen když je soubor nese)', 'obnova-stav vrací slot a snímky')
    o.obsahuje(o.jeden('deploy:řez 05:2'), `dalkove.py slot vezmi ${CWD}`, 'slot vezmi v nasazení po obnově')
    o.obsahuje(o.jeden('e2e:řez 05:2'), 'V kole 2 pořiď znovu jen snímky „po“ stránek, které přeměřuješ; ostatní snímky kola 1 platí.', 'kolo 2 po obnově fotí jen přeměřované')
    o.rovno((souborVysledku(beh.volani, 'uzavření:řez 05') || {}).snimky, [KOLO1[2], PO_OPRAVE, KOLO1[0], KOLO1[1]], 'soubor výsledku: snímky kola 1 ze souboru zastavení a snímek kola 2')
    o.rovno((souborVysledku(beh.volani, 'uzavření:řez 05') || {}).slot, SLOT_JMENO, 'soubor výsledku: slot ze souboru zastavení')
    k.chyby.push(...o.chyby.map(c => `obnova: ${c}`))

    // Zápis souboru zastavení selhal: návrat zastavení nese snímky sám (slot nese vždy).
    const nezapsano = await spust({ blok: 'blok-stavby', args: this.args, odpoved: l => l === 'uzavření:řez 05:zastaveno' ? { ok: false, poznamka: 'disk plný' } : this.odpoved(l) })
    k.navrat(nezapsano.vysledek, { ok: true, vysledek: 'zastaveno', faze: 'ceka-na-slot', slot: SLOT_JMENO, snimky: [KOLO1[2], KOLO1[3], KOLO1[0], KOLO1[1]] })
    k.ok(nezapsano.vysledek && !('zastaveno_soubor' in nezapsano.vysledek) && v && !('snimky' in v), 'snímky v návratu jen bez zapsaného souboru zastavení')

    // Projekt bez slotu: obnova-stav pole slot a snimky ve schématu ani v zadání nemá.
    const bez = await spust({ blok: 'blok-stavby', args: argsStavby({ obnova: { od_faze: 'deploy', znacka: Z, pokus: 1 } }), odpoved: () => null })
    const bs = bez.volani.find(x => x.label === 'obnova-stav:řez 05')
    k.ok(!!bs && !bs.klice.includes('slot') && !bs.klice.includes('snimky') && !/slot a snimky/.test(bs.prompt), 'obnova-stav projektu bez slotu nese slot nebo snimky')
    return k.chyby
  },
}
