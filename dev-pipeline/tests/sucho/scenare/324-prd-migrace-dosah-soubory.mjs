// 324 · PRD · 1.13.0 (spec A2, A6): architekt vrací migrace (řez přidává nebo mění migraci databáze), bezpecnostni_dosah {ano, duvod}
// (změna sáhne na přihlášení, oprávnění nebo vstupy od návštěvníka) a u řezu bez částí soubory. Návrat bloku nese nahoře migrace
// a bezpecnostni_dosah, ve stavba totéž bezpecnostni_dosah a soubory_rezu (u řezu s částmi sjednocení souborů částí); čte je skript
// cesty běhu a stavba. Zapracování nálezů je smí změnit, jinak platí hodnota architekta; režim zapracování a od_faze „autori“ je
// přebírají z puvodni. Hodnotu, kterou blok nezná (architekt ji nevrátil, starší puvodni), návrat nenese.
import { argsPrd, kontrola, stub, prdCasti, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'
import { CASTI3 } from './17-prd-tri-casti.mjs'

const DOSAH = { ano: true, duvod: 'DOSAH-324 mění ověření tokenu v apps/api/auth.ts' }
const SOUBORY = ['apps/api/auth.ts', 'apps/api/auth.test.ts', 'packages/db/migrations/0042_tokeny.sql']
const maly = l => l === 'prd:řez 05' ? stub(l, { migrace: true, bezpecnostni_dosah: DOSAH, soubory: SOUBORY }) : null
const PRD_PATH = `${CWD}/docs/prd/rez-05-sucho.md`

export default {
  nazev: 'PRD: návrat nese migrace, bezpecnostni_dosah a stavba.soubory_rezu',
  blok: 'blok-prd',
  args: argsPrd(),
  odpoved: maly,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, rez: '05', migrace: true, bezpecnostni_dosah: DOSAH })
    k.rovno(v && v.stavba && v.stavba.bezpecnostni_dosah, DOSAH, 'stavba.bezpecnostni_dosah')
    k.rovno(v && v.stavba && v.stavba.soubory_rezu, SOUBORY, 'stavba.soubory_rezu (řez bez částí: seznam architekta)')
    const ar = k.jeden('prd:řez 05')
    k.pole(ar, ['migrace', 'bezpecnostni_dosah', 'soubory'], 'schéma architekta')
    k.ok(ar && ['migrace', 'bezpecnostni_dosah'].every(p => ar.povinne.includes(p)) && !ar.povinne.includes('soubory'), `povinná pole architekta: ${ar && ar.povinne.join(', ')}`)
    const sp = ar ? ar.schema.properties : {}
    k.ok(/přidává nebo mění migraci databáze/.test(sp.migrace && sp.migrace.description || ''), 'popis pole migrace')
    k.ok(/přihlášení, oprávnění nebo vstupy od návštěvníka/.test(sp.bezpecnostni_dosah && sp.bezpecnostni_dosah.properties.ano.description || ''), 'popis pole bezpecnostni_dosah.ano')
    k.ok(/jen u řezu bez částí.*cesty od kořene projektu/.test(sp.soubory && sp.soubory.description || ''), 'popis pole soubory')

    // Řez s částmi: soubory_rezu je sjednocení souborů částí, seznam architekta se nečte.
    const sCastmi = await spust({ blok: 'blok-prd', args: argsPrd(), odpoved: l => l === 'prd:řez 05' ? stub(l, { kriteria: 10, casti: CASTI3, odhad_radku: 3500, kontrakt_potreba: true, migrace: false, bezpecnostni_dosah: { ano: false, duvod: 'jen rozpočty za přihlášením' }, soubory: ['NECIST/soubor.ts'] }) : null })
    const c = sCastmi.vysledek
    k.navrat(c, { ok: true, migrace: false, bezpecnostni_dosah: { ano: false, duvod: 'jen rozpočty za přihlášením' } })
    k.rovno(c && c.stavba && c.stavba.soubory_rezu, ['packages/db/rozpocty/**', 'apps/api/src/rozpocty/**', 'apps/web/src/rozpocty/**'], 'stavba.soubory_rezu (sjednocení souborů částí)')
    k.rovno(c && c.stavba && c.stavba.bezpecnostni_dosah, { ano: false, duvod: 'jen rozpočty za přihlášením' }, 'stavba.bezpecnostni_dosah u řezu s částmi')

    // Zapracování nálezů (nálezy kontroly): hodnoty od zapracování platí; prázdný seznam souborů architektův nepřepíše.
    const sNalezy = l => l === 'prd-check:řez 05:1' ? { verdikt: 'needs-fixes', nalezu: 1, blokujicich: 1, osy: ['B'], report_path: `${CWD}/docs/reviews/rez-05-prd-check-kolo-1.md`, nalezy_ids: ['N1'] } : maly(l)
    const zmeneno = await spust({ blok: 'blok-prd', args: argsPrd(), odpoved: l => l === 'prd-fix:řez 05' ? stub(l, { zmenena_mista: ['AK2'], migrace: false, bezpecnostni_dosah: { ano: false, duvod: 'ověření tokenu zůstává, mění se jen výpis' }, soubory: [] }) : sNalezy(l) })
    k.navrat(zmeneno.vysledek, { ok: true, migrace: false, bezpecnostni_dosah: { ano: false, duvod: 'ověření tokenu zůstává, mění se jen výpis' } })
    k.rovno(zmeneno.vysledek && zmeneno.vysledek.stavba.soubory_rezu, SOUBORY, 'prázdný seznam od zapracování architektův nepřepíše')
    // Zapracování, které pole nevrátí: platí hodnota architekta.
    const beze = await spust({ blok: 'blok-prd', args: argsPrd(), odpoved: l => l === 'prd-fix:řez 05' ? stub(l, { zmenena_mista: ['AK2'] }) : sNalezy(l) })
    k.navrat(beze.vysledek, { ok: true, migrace: true, bezpecnostni_dosah: DOSAH })

    // Režim zapracování a od_faze „autori“ berou hodnoty z puvodni (tvar, jaký vkládá args-bloku.py: pole stavby ve stavba).
    const PUVODNI = { rez: '05', kriteria: 8, migrace: true, stavba: { prd_path: PRD_PATH, casti: [], bezpecnostni_dosah: DOSAH, soubory_rezu: SOUBORY } }
    const zapr = await spust({ blok: 'blok-prd', args: argsPrd({ rezim: 'zapracovani', prd_path: PRD_PATH, nalezy: ['N-324: doplň F2'], puvodni: PUVODNI }), odpoved: l => l === 'prd-fix:řez 05' ? stub(l, { zmenena_mista: ['AK2'] }) : null })
    k.navrat(zapr.vysledek, { ok: true, rezim: 'zapracovani', migrace: true, bezpecnostni_dosah: DOSAH })
    k.rovno(zapr.vysledek && zapr.vysledek.stavba.soubory_rezu, SOUBORY, 'režim zapracování: soubory_rezu z puvodni')
    const PU_CASTI = { rez: '05', kriteria: 30, cil: 'CIL-324', souhrn: 'S', migrace: false, lesen: false, zapis_do_ziveho: false, runtime_dopad: true, odhad_radku: 3500, kontrakt_potreba: true,
      stavba: { prd_path: PRD_PATH, e2e_path: `${CWD}/docs/e2e/rez-05.md`, casti: CASTI3.map(x => ({ ...x, prd_path: prdCasti(x.id) })), kontrakt_potreba: true, bezpecnostni_dosah: DOSAH } }
    const autori = await spust({ blok: 'blok-prd', args: argsPrd({ od_faze: 'autori', puvodni: PU_CASTI }), odpoved: () => null })
    k.navrat(autori.vysledek, { ok: true, migrace: false, bezpecnostni_dosah: DOSAH })
    k.rovno(autori.vysledek && autori.vysledek.stavba.soubory_rezu, ['packages/db/rozpocty/**', 'apps/api/src/rozpocty/**', 'apps/web/src/rozpocty/**'], 'od_faze autori: sjednocení souborů částí')

    // Architekt pole nevrátil (ani starší puvodni je nenese): návrat je nenese, skript cesty běhu je vede jako nezjištěné.
    const bez = await spust({ blok: 'blok-prd', args: argsPrd(), odpoved: () => null })
    const b = bez.vysledek || {}
    k.ok(b.ok === true && !('migrace' in b) && !('bezpecnostni_dosah' in b) && b.stavba && !('bezpecnostni_dosah' in b.stavba) && !('soubory_rezu' in b.stavba), `neznámé hodnoty v návratu: ${JSON.stringify([b.migrace, b.bezpecnostni_dosah, b.stavba && b.stavba.soubory_rezu])}`)
    return k.chyby
  },
}
