// 376 · stavba · projekt se zkušebním slotem, řez selhal až za E2E, které pořídilo snímky: slot i snímky patří do souboru výsledku
// selhání. Když soubor nevznikl (uzavření selhání nevrátilo výsledek, nebo vůbec neběželo), nese návrat selhaného řezu celý seznam snimky
// vedle snimky_pocet, stejně jako hotový řez bez zapsaných seznamů; nad mezí návratu se snímky ubírají jako první a návrat to hlásí ve
// zkraceno. Se zapsaným souborem nese návrat jen počet.
import { argsStavby, kontrola, stub, e2ePass, oprava, deploySeSlotem, snimek, souborVysledku, SLOT, SLOT_JMENO, NIC, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const SNIMKY = [snimek('detail', 'pred'), snimek('detail', 'po'), snimek('detail', 'pred', 'mobil'), snimek('detail', 'po', 'mobil')]
const MNOHO = Array.from({ length: 20 }, (_, i) => [snimek(`stranka-${String(i).padStart(2, '0')}`, 'pred'), snimek(`stranka-${String(i).padStart(2, '0')}`, 'po')]).flat()
const FAIL = { vysledek: 'fail', pass: 7, fail: 1, fail_kriteria: [{ kriterium: 'AK3 Detail zájezdu', selhani: 'cena chybí' }] }
// E2E selže v kole 1 i po opravě: řez s jedním pokusem končí selháním ve fázi e2e a uzavření selhání běží (krok pastí ověřování).
const selhaniE2E = (snimky, uzavreni) => l => {
  if (/^deploy:řez 05:[12]$/.test(l)) return deploySeSlotem(l)
  if (l === 'e2e:řez 05:1') return e2ePass(8, { ...FAIL, snimky })
  if (l === 'fix-e2e:řez 05:1') return oprava({ zmenena_mista: ['apps/sucho/detail.ts: cena'] })
  if (l === 'e2e:řez 05:2') return e2ePass(1, { vysledek: 'fail', pass: 0, fail: 1, fail_kriteria: [{ kriterium: 'AK3 Detail zájezdu', selhani: 'cena pořád chybí' }], pass_kriteria: [] })
  if (l === 'uzavření:řez 05:selhání') return uzavreni
  return null
}

export default {
  nazev: 'slot: selhaný řez nese snímky v návratu, když soubor výsledku nevznikl',
  blok: 'blok-stavby',
  args: argsStavby({ slot: SLOT, max_pokusu: 1 }),
  odpoved: selhaniE2E(SNIMKY, NIC),
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'selhalo', faze: 'e2e', pokusy: 1, seznamy_zapsane: false, slot: SLOT_JMENO, snimky_pocet: 4, snimky: SNIMKY })
    k.ok(v && !('vysledek_soubor' in v), 'návrat bez zapsaného souboru výsledku')
    // Zadání uzavření selhání neslo slot i snímky pro soubor výsledku; jen se nezapsaly.
    const soubor = souborVysledku(volani, 'uzavření:řez 05:selhání')
    k.rovno(soubor && [soubor.vysledek, soubor.slot, soubor.snimky], ['selhalo', SLOT_JMENO, SNIMKY], 'JSON souboru výsledku selhání: slot a snimky')

    // Uzavření selhání soubor zapsalo: návrat nese jen počet snímků.
    const zapsano = await spust({ blok: 'blok-stavby', args: this.args, odpoved: selhaniE2E(SNIMKY, stub('uzavření:řez 05:selhání', { vysledek_soubor: `${CWD}/docs/.vysledek-stavba-05.json` })) })
    k.navrat(zapsano.vysledek, { ok: true, vysledek: 'selhalo', faze: 'e2e', seznamy_zapsane: true, slot: SLOT_JMENO, snimky_pocet: 4, vysledek_soubor: `${CWD}/docs/.vysledek-stavba-05.json` })
    k.ok(zapsano.vysledek && !('snimky' in zapsano.vysledek), 'návrat se zapsaným souborem nese seznam snímků')

    // Hodně snímků a nezapsaný soubor: návrat drží mez, snímky ubírá jako první a hlásí to ve zkraceno; počet zůstává celý.
    const mnoho = await spust({ blok: 'blok-stavby', args: this.args, odpoved: selhaniE2E(MNOHO, NIC) })
    const m = mnoho.vysledek
    k.navrat(m, { ok: true, vysledek: 'selhalo', faze: 'e2e', slot: SLOT_JMENO, snimky_pocet: 40 })
    k.ok(JSON.stringify(m || {}).length <= 5800, `návrat selhání má ${JSON.stringify(m || {}).length} znaků`)
    k.ok(m && Array.isArray(m.snimky) && m.snimky.length < 40 && m.zkraceno && m.zkraceno.snimky === 40 - m.snimky.length, `snímky ubrané jako první: ${JSON.stringify(m && [m.snimky && m.snimky.length, m.zkraceno])}`)

    // Selhání, po kterém uzavření selhání vůbec neběží (E2E prošlo se snímky, druhé nasazení po dorovnání prostředí selhalo a pokus
    // nenechal follow-upy ani FAIL z E2E): soubor výsledku nevznikne a snímky nese návrat.
    const bezUzavreni = await spust({ blok: 'blok-stavby', args: this.args, odpoved: (l, p, o, st) => {
      if (l === 'deploy:řez 05:1') return deploySeSlotem(l)
      if (l === 'e2e:řez 05:1') { st.data.e = (st.data.e || 0) + 1; return st.data.e === 1 ? e2ePass(8, { snimky: SNIMKY, prostredi_nasazeni: 'nasazená revize není commit řezu' }) : e2ePass(8, { snimky: SNIMKY }) }
      if (l === 'deploy:řez 05:2') return deploySeSlotem(l, { stav: 'failed', duvod: 'nasazovací příkaz skončil kódem 1' })
      return null
    } })
    const b = kontrola(bezUzavreni.volani)
    b.navrat(bezUzavreni.vysledek, { ok: true, vysledek: 'selhalo', faze: 'deploy', slot: SLOT_JMENO, snimky_pocet: 4, snimky: SNIMKY })
    b.nic(/^uzavření:/, 'uzavření selhání bez seznamů neběží')
    k.chyby.push(...b.chyby.map(c => `bez uzavření selhání: ${c}`))

    // Projekt bez slotu: selhaný návrat snímky nenese, ani když je verifikátor vrátil.
    const bez = await spust({ blok: 'blok-stavby', args: argsStavby({ max_pokusu: 1 }), odpoved: selhaniE2E(SNIMKY, NIC) })
    k.ok(bez.vysledek && bez.vysledek.vysledek === 'selhalo' && !['slot', 'snimky', 'snimky_pocet'].some(p => p in bez.vysledek), `selhaný návrat projektu bez slotu nese pole slotu: ${JSON.stringify(bez.vysledek && Object.keys(bez.vysledek).filter(p => /slot|snimky/.test(p)))}`)
    return k.chyby
  },
}
