// 373 · stavba · projekt se zkušebním slotem, okraje: verifikátor vrátí víc snímků, než blok za řez drží (strop 40): nadbytečné se
// vynechají s logem a soubor výsledku jich nese 40. Když uzavření seznamy nezapíše a návrat by přesáhl mez runtime, ubírají se snímky
// jako první (leží na disku ve složce snímků řezu) a návrat to řekne ve zkraceno; snimky_pocet zůstává celý. Stranu a zařízení snímku,
// které návrat nenese nebo nese s diakritikou, blok dočte ze jména souboru. Limit účtu po nasazení na slot: zastavení s fází agenti nese slot.
import { argsStavby, kontrola, e2ePass, deploySeSlotem, snimek, souborVysledku, SLOT, SLOT_JMENO, NIC } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const MNOHO = Array.from({ length: 25 }, (_, i) => [snimek(`stranka-${String(i).padStart(2, '0')}`, 'pred'), snimek(`stranka-${String(i).padStart(2, '0')}`, 'po')]).flat()
const snimky = xs => l => l === 'deploy:řez 05:1' ? deploySeSlotem(l) : l === 'e2e:řez 05:1' ? e2ePass(8, { snimky: xs }) : null

export default {
  nazev: 'slot: strop snímků, návrat pod mezí, limit účtu nese slot',
  blok: 'blok-stavby',
  args: argsStavby({ slot: SLOT }),
  odpoved: snimky(MNOHO),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', slot: SLOT_JMENO, snimky_pocet: 40 })
    const soubor = souborVysledku(volani, 'uzavření:řez 05')
    k.rovno(soubor && soubor.snimky.length, 40, 'soubor výsledku: počet snímků na stropu')
    k.rovno(soubor && soubor.snimky.slice(0, 2), [MNOHO[0], MNOHO[1]], 'soubor výsledku: první stránka před a po')
    k.ok(logy.some(l => l.startsWith('E2E 1: 10 snímků nad strop 40 za řez vynecháno: docs/.dalkove/snimky/rez-05/stranka-20-pred-desktop.png')), `log stropu snímků: ${JSON.stringify(logy.filter(l => /sním/.test(l)))}`)

    // Uzavření nevrátilo výsledek: návrat nese seznamy sám, drží se pod mezí a snímky ubírá jako první.
    const bez = await spust({ blok: 'blok-stavby', args: this.args, odpoved: l => l === 'uzavření:řez 05' ? NIC : snimky(MNOHO)(l) })
    const b = bez.vysledek
    k.navrat(b, { ok: true, vysledek: 'hotovo', seznamy_zapsane: false, slot: SLOT_JMENO, snimky_pocet: 40 })
    k.ok(JSON.stringify(b || {}).length <= 5800, `návrat bez uzavření má ${JSON.stringify(b || {}).length} znaků`)
    k.ok(b && Array.isArray(b.snimky) && b.snimky.length < 40 && b.zkraceno && b.zkraceno.snimky === 40 - b.snimky.length, `snímky ubrané jako první: ${JSON.stringify(b && [b.snimky && b.snimky.length, b.zkraceno])}`)
    k.ok(bez.logy.some(l => /^návrat nad limitem: snimky bez \d+ položek/.test(l)), 'log ubraných snímků')

    // Strana a zařízení ze jména souboru, když je návrat nenese; hodnota s diakritikou se čte bez ní.
    const zeJmena = await spust({ blok: 'blok-stavby', args: this.args, odpoved: snimky([{ cesta: 'docs/.dalkove/snimky/rez-05/kosik-pred-mobil.png', popis: 'košík' }, { cesta: 'docs/.dalkove/snimky/rez-05/kosik-nove.png', popis: 'košík po změně', strana: 'po', zarizeni: 'mobil' }, { cesta: './docs/.dalkove/snimky/rez-05/kosik-stary.png', strana: 'Před', zarizeni: 'Desktop' }]) })
    k.rovno((souborVysledku(zeJmena.volani, 'uzavření:řez 05') || {}).snimky, [
      { cesta: 'docs/.dalkove/snimky/rez-05/kosik-nove.png', popis: 'košík po změně', strana: 'po', zarizeni: 'mobil' },
      { cesta: 'docs/.dalkove/snimky/rez-05/kosik-stary.png', popis: '', strana: 'pred', zarizeni: 'desktop' },
      { cesta: 'docs/.dalkove/snimky/rez-05/kosik-pred-mobil.png', popis: 'košík', strana: 'pred', zarizeni: 'mobil' },
    ], 'strana a zařízení ze jména souboru a bez diakritiky')

    // Limit účtu po nasazení na slot (verifikátor ani sonda neodpovídají): zastavení s fází agenti nese slot, který běh drží.
    const limit = await spust({ blok: 'blok-stavby', args: this.args, odpoved: l => l === 'deploy:řez 05:1' ? deploySeSlotem(l) : /^(sonda:)?e2e:/.test(l) ? NIC : null })
    k.navrat(limit.vysledek, { ok: true, vysledek: 'zastaveno', faze: 'agenti', infra: true, infra_trida: 'ucet', slot: SLOT_JMENO })
    return k.chyby
  },
}
