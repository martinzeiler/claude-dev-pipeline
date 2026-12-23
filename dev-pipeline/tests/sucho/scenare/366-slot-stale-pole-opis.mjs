// 366 · všechny bloky · stálé pole běhu slot (objekt {tabulka, stav, doklad, jmeno}) v kontrole opisu args ze souboru: schéma načítacího
// agenta ho zná a blok ho bere jako ostatní stálá pole. Opis zkrácený proti _delky (agent vypustil klíč objektu) a opis bez pole, které
// _pole jmenuje, znamenají nové načtení, které pole jmenuje; napodruhé vadný opis blok nespustí. Pole doplněné do docs/.run-args.json až po
// složení souboru (není v _pole) není „navíc“. Slot ze souboru dojde tam, kam patří: do zadání nasazení stavby a kolečka a do rámce bloku PRD.
import { argsStavby, argsKolecko, argsPrd, kontrola, SLOT, CWD, PLUGIN } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const zSouboru = (o, mimoPole = []) => { const data = { ...o }; return { ...data, _pole: Object.keys(data).filter(k => !mimoPole.includes(k)).sort(), _delky: Object.fromEntries(Object.keys(data).filter(k => !mimoPole.includes(k)).map(k => [k, JSON.stringify(data[k]).length])) } }
const { doklad: _, ...ZKRACENY } = SLOT
const BLOKY = {
  'blok-stavby': { volani: { cwd: CWD, plugin_root: PLUGIN, rez: 5, args_file: 'docs/.stavba-05.json' }, data: { ...argsStavby({ slot: SLOT }), rez: '05' }, args: 'args:řez 05', cil: 'deploy:řez 05:1', veta: `dalkove.py slot vezmi ${CWD}`, hotovo: { ok: true, vysledek: 'hotovo' }, chybelo: 'minule chybělo: slot' },
  'blok-kolecko': { volani: { cwd: CWD, plugin_root: PLUGIN, args_file: 'docs/.kolecko.json' }, data: { ...argsKolecko({ slot: SLOT }), rez: 'kolecko' }, args: 'args:kolečko', cil: 'deploy:kolečko:1', veta: `dalkove.py slot vezmi ${CWD}`, hotovo: { ok: true, vysledek: 'hotovo' }, chybelo: 'minule chybělo: slot' },
  'blok-prd': { volani: { cwd: CWD, plugin_root: PLUGIN, rez: 5, args_file: 'docs/.prd-05.json' }, data: { ...argsPrd({ slot: SLOT, rez: '05' }) }, args: 'args:řez 05', cil: 'prd:řez 05', veta: 'Běh nasazuje na zkušební slot projektu, ne na produkci', hotovo: { ok: true, rez: '05' }, chybelo: 'Minule chybělo: slot' },
}
// Načítací agent vrátí napoprvé a napodruhé daný opis; ostatní agenti výchozí stuby.
const beh = (blok, prvni, druhe) => spust({ blok, args: BLOKY[blok].volani, odpoved: (l, p, o, st) => {
  if (l !== BLOKY[blok].args) return null
  st.data.n = (st.data.n || 0) + 1
  return st.data.n === 1 ? prvni : druhe
} })

export default {
  nazev: 'stálé pole slot v kontrole opisu args všech bloků',
  blok: 'blok-stavby',
  args: BLOKY['blok-stavby'].volani,
  odpoved: (l, p, o, st) => {
    if (l !== 'args:řez 05') return null
    st.data.n = (st.data.n || 0) + 1
    const soubor = zSouboru(BLOKY['blok-stavby'].data)
    return st.data.n === 1 ? { ...soubor, slot: ZKRACENY } : soubor
  },
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo' })
    k.pocet(/^args:řez 05$/, 2, 'zkrácený objekt slot: načtení a jedno nové načtení')
    k.ok(logy.some(l => l.includes(`jiný obsah: slot (čekáno ${JSON.stringify(SLOT).length} znaků, vráceno ${JSON.stringify(ZKRACENY).length})`)), `log rozdílu: ${logy.filter(l => /opis args nesedí/.test(l)).join(' | ')}`)
    k.obsahuje(volani[1], 'jiný obsah než v souboru měla pole: slot', 'druhé načtení jmenuje pole slot')

    for (const [blok, b] of Object.entries(BLOKY)) {
      const soubor = zSouboru(b.data), bezSlotu = Object.fromEntries(Object.entries(soubor).filter(([kl]) => kl !== 'slot'))
      const over = (jmeno, r, nacteni, extra = () => {}) => {
        const m = kontrola(r.volani)
        m.navrat(r.vysledek, b.hotovo)
        m.pocet(new RegExp(`^${b.args}$`), nacteni, 'počet načtení args')
        m.obsahuje(m.jeden(b.cil), b.veta, 'slot ze souboru v zadání')
        extra(m, r)
        k.chyby.push(...m.chyby.map(c => `${blok}, ${jmeno}: ${c}`))
      }
      // Opis sedí: jedno načtení, schéma načítacího agenta pole slot zná jako objekt.
      over('opis sedí', await beh(blok, soubor, soubor), 1, (m, r) => {
        const a = r.volani.find(x => x.label === b.args)
        m.pole(a, ['slot'], 'ARGS'); m.rovno(a && a.schema.properties.slot.type, 'object', 'ARGS.slot.type')
        m.rovno(a && Object.keys(a.schema.properties.slot.properties), ['tabulka', 'stav', 'doklad', 'jmeno', 'rezervuj', 'pust'], 'ARGS.slot klíče')
      })
      // Agent pole vynechal, ačkoli ho _pole jmenuje: nové načtení ho jmenuje.
      over('pole vynecháno', await beh(blok, bezSlotu, soubor), 2, (m, r) => m.obsahuje(r.volani.filter(x => x.label === b.args)[1], b.chybelo, 'druhé načtení jmenuje chybějící pole'))
      // Pole doplněné po složení souboru (_pole ani _delky ho neznají) není „navíc“.
      over('pole mimo _pole', await beh(blok, zSouboru(b.data, ['slot']), soubor), 1)
      // Vadný opis i napodruhé: blok nic nespustí.
      const dvakrat = await beh(blok, { ...soubor, slot: ZKRACENY }, { ...soubor, slot: ZKRACENY })
      k.ok(dvakrat.vysledek && dvakrat.vysledek.ok === false && /jiný obsah: slot/.test(dvakrat.vysledek.duvod || ''), `${blok}, vadný opis napodruhé: ${JSON.stringify(dvakrat.vysledek)}`)
      k.rovno(dvakrat.volani.map(x => x.label), [b.args, b.args], `${blok}, vadný opis napodruhé: nic se nespustilo`)
    }
    return k.chyby
  },
}
