// 383 · kolečko · pole kontrola: která brána je rychlá a která celá. Rychlá je po thermu, kole 1, dluhu i bezpečnosti; celá před nasazením a před
// každým nasazením po E2E, i u bezpečnostní opravy nálezu mimo kritéria. Obnova od bezpečnosti i od deploye pustí celou kontrolu před
// nasazením znovu, rychlá brána ji nenahradí.
import { argsKolecko, kontrola, e2ePass, oprava } from '../stuby.mjs'
import { spust } from '../harness.mjs'
import { odpovedVlny } from './19-kolecko-obnova-kolo-2.mjs'

const PRIKAZ = 'node provoz/nasad.mjs kontrola', CELA = `spusť celou kontrolu projektu jediným příkazem \`${PRIKAZ}\``, RYCHLA = 'rychlá brána mezi fázemi'
const odpoved = l => {
  if (l === 'dluh:kolečko') return { celkem: 1, balicky: [{ soubory: ['apps/d.ts'], polozky: [{ id: 'D1', text: '[řez 03 · admin] [oprava] apps/d.ts: chybí validace' }] }] }
  if (l === 'e2e:kolečko:1') return e2ePass(5, { zavazne_mimo_ak: ['SEC-383: /api/org/:id vrací cizí organizaci'] })
  if (l === 'fix-security:kolečko:e2e') return oprava({ zmenena_mista: ['apps/api/org.ts: getOrg'] })
  return odpovedVlny(l)
}
const brany = b => b.volani.filter(x => /^verify:kolečko:/.test(x.label)).map(x => [x.label.replace('verify:kolečko:', ''), x.prompt.includes(CELA) ? 'celá' : x.prompt.includes(RYCHLA) ? 'rychlá' : 'jiná'])
const CEKANE = [['thermo:1', 'rychlá'], ['kolo 1:1', 'rychlá'], ['dluh:1', 'rychlá'], ['bezpečnost:1', 'rychlá'], ['před nasazením:1', 'celá'], ['bezpečnost po E2E:1', 'celá']]

export default {
  nazev: 'pole kontrola v kolečku: druh brány po každé fázi, po E2E a při obnově',
  blok: 'blok-kolecko',
  args: argsKolecko({ kontrola: PRIKAZ }),
  odpoved,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo' })
    k.rovno(brany({ volani }), CEKANE, 'druh brány podle fáze')
    // Celá kontrola stojí bezprostředně před nasazením: mezi ní a deployem nesahá do stromu nikdo.
    for (const [brana, deploy] of [['před nasazením:1', 'deploy:kolečko:1'], ['bezpečnost po E2E:1', 'deploy:kolečko:3']]) {
      const i = volani.findIndex(x => x.label === `verify:kolečko:${brana}`)
      k.ok(i >= 0 && volani[i + 1] && volani[i + 1].label === deploy, `po bráně ${brana} jde ${volani[i + 1] && volani[i + 1].label}`)
    }
    for (const od_faze of ['bezpecnost', 'deploy']) {
      const o = await spust({ blok: 'blok-kolecko', args: argsKolecko({ kontrola: PRIKAZ, obnova: { od_faze, znacka: 'Z383' } }), odpoved })
      k.navrat(o.vysledek, { ok: true, vysledek: 'hotovo' })
      k.rovno(brany(o), CEKANE, `obnova od ${od_faze}: druh brány`)
      k.obsahuje(o.volani.find(x => x.label === 'verify:kolečko:před nasazením:1'), 'Z383', `obnova od ${od_faze}: celá kontrola běží znovu`)
    }
    return k.chyby
  },
}
