// 272 · kolečko · 1.13.0 (spec A4, review B2): kolečko s args.faze přeskočí nasazení a E2E jen v průchodu bez obnovy, který fáze
// oprav proběhl sám a žádná oprava v něm strom nezměnila. Při obnově se nepřeskakuje: obnova, která cache mine (jiná verze skriptu),
// opravy přerušeného běhu znovu nenajde, a přeskočení by nechalo commitnutou bezpečnostní opravu nenasazenou s návratem hotovo.
// Obnova od „e2e“ je obnova od nasazení.
import { argsKolecko, kontrola, parsujLabel, oprava, hash, CWD } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const SEC = hash('fix(security) kolečko 272')
// Přerušený průchod: čočka najde blokující nález, oprava se commitne jako fix(security) a nasazení se odloží.
const prvni = label => {
  const l = parsujLabel(label)
  const bezp = /bezpe/.test(l.dalsi[0] || '')
  if (label === 'security:kolečko:čočka') return { nalezu: 1, blokujicich: 1, report_path: `${CWD}/docs/reviews/kolecko-security-cocka.md`, balicky: [{ soubory: ['apps/api/auth.ts'], nalezy: ['S1'], security: true }], follow_up_ids: [] }
  if (l.typ === 'fix' && bezp) return oprava({ security: true, opravene_ids: ['S1'], zmenena_mista: ['apps/api/auth.ts: overOpravneni'] })
  if (l.typ === 'commit' && bezp) return { stav: 'commit-only', commit: hash('kolecko: bezpečnost 272'), security_commity: [SEC], duvod: '' }
  if (label === 'deploy:kolečko:1') return { stav: 'odlozeno', commit: hash('kolecko: bezpečnost 272'), nejdriv: '2030-01-01T06:00:00+01:00', duvod: 'zakázané okno do rána' }
  return null
}
const NASAZENI = ['verify:kolečko:před nasazením:1', 'deploy:kolečko:1', 'e2e-scénáře:kolečko', 'e2e:kolečko:1', 'závěr:kolečko', 'commit:kolečko:závěr']
const ARGS = obnova => argsKolecko({ faze: ['bezpecnost'], ...(obnova ? { obnova } : {}) })

export default {
  nazev: 'kolečko: s args.faze obnova nasazuje a měří vždy, i když cache mine',
  blok: 'blok-kolecko',
  args: ARGS(),
  odpoved: prvni,
  async over(v, volani) {
    const k = kontrola(volani)
    // Přerušený průchod končí odkladem nasazení; bezpečnostní oprava je commitnutá, ne nasazená.
    k.navrat(v, { ok: true, vysledek: 'zastaveno', faze: 'deploy-odklad', obnova_od: 'deploy', nejdriv: '2030-01-01T06:00:00+01:00' })
    k.ok(v && v.security.commity.includes(SEC), `bezpečnostní commit v návratu: ${JSON.stringify(v && v.security)}`)

    // Obnova od nasazení bez cache (po aktualizaci pluginu): metodiky nad opraveným kódem nic nenajdou, žádná oprava v tomto průchodu
    // strom nezmění. Kolečko přesto nasazuje a měří: brána před nasazením, nasazení, scénáře, E2E, závěr.
    const bezCache = await spust({ blok: 'blok-kolecko', args: ARGS({ od_faze: 'deploy', znacka: 'Z272' }), odpoved: () => null })
    const b = kontrola(bezCache.volani)
    b.navrat(bezCache.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true })
    b.rovno(bezCache.volani.map(x => x.label), ['security:kolečko:čočka', 'security:kolečko:security-review', ...NASAZENI], 'obnova bez cache: volání')
    b.rovno(bezCache.vysledek && [bezCache.vysledek.deploy.stav, bezCache.vysledek.e2e.vysledek], ['success', 'pass'], 'obnova bez cache: nasazeno a změřeno, ne „nevztahuje-se“')
    b.obsahuje(b.jeden('deploy:kolečko:1'), 'Obnova běhu (Z272)', 'značka obnovy v nasazení')
    b.ok(!bezCache.logy.some(l => /nasazení a E2E se nevztahují/.test(l)), 'log přeskočení při obnově')
    k.chyby.push(...b.chyby.map(c => `obnova od deploy bez cache: ${c}`))

    // Obnova od nasazení s cache: fáze bezpečnosti z cache, nasazení živě (jako dřív).
    const sCache = await spust({ blok: 'blok-kolecko', args: ARGS({ od_faze: 'deploy', znacka: 'Z272c' }), odpoved: () => null }, { cache: volani })
    const s = kontrola(sCache.volani)
    s.navrat(sCache.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true })
    s.rovno(sCache.volani.map(x => `${x.label}${x.z_cache ? ' (cache)' : ''}`), ['security:kolečko:čočka (cache)', 'security:kolečko:security-review (cache)', 'fix:kolečko:bezpečnost:1 (cache)', 'verify:kolečko:bezpečnost:1 (cache)', 'commit:kolečko:bezpečnost (cache)', ...NASAZENI], 'obnova s cache: volání')
    k.chyby.push(...s.chyby.map(c => `obnova od deploy s cache: ${c}`))

    // Obnova od „e2e“ je obnova od nasazení: stejný průchod, log to řekne, brána bezpečnosti se nepřeměřuje.
    const odE2e = await spust({ blok: 'blok-kolecko', args: ARGS({ od_faze: 'e2e', znacka: 'Z272e' }), odpoved: () => null }, { cache: volani })
    k.rovno(odE2e.volani.filter(x => !x.z_cache).map(x => x.label), NASAZENI, 'obnova od e2e: živě jen nasazení a dál')
    k.ok(odE2e.logy.some(l => l === 'obnova: E2E patří do fáze nasazení, obnova jde od deploy') && odE2e.logy.some(l => /^obnova od fáze deploy \(značka Z272e\)/.test(l)), `obnova od e2e: logy ${odE2e.logy.filter(l => /^obnova/.test(l)).join(' | ')}`)

    // Obnova od dřívější fáze bez cache se také nepřeskakuje: oprava přerušeného běhu může ležet necommitnutá ve stromu a metodiky ji
    // už nenajdou; přeskočení by ji smetlo do commitu závěru bez brány a bez nasazení.
    const odBezp = await spust({ blok: 'blok-kolecko', args: ARGS({ od_faze: 'bezpecnost', znacka: 'Z272b' }), odpoved: () => null })
    k.rovno(odBezp.volani.map(x => x.label), ['security:kolečko:čočka', 'security:kolečko:security-review', ...NASAZENI], 'obnova od bezpečnosti bez cache: volání')
    k.rovno(odBezp.vysledek && odBezp.vysledek.deploy && odBezp.vysledek.deploy.stav, 'success', 'obnova od bezpečnosti bez cache: nasazeno')

    // Bez obnovy a bez opravy se nasazení a E2E dál přeskakují (průchod fáze oprav proběhl sám a strom nezměnil).
    const bezObnovy = await spust({ blok: 'blok-kolecko', args: ARGS(), odpoved: () => null })
    k.navrat(bezObnovy.vysledek, { ok: true, vysledek: 'hotovo', review_passed: true, deploy: { stav: 'nevztahuje-se' }, e2e: { vysledek: 'nevztahuje-se' } })
    k.rovno(bezObnovy.volani.map(x => x.label), ['security:kolečko:čočka', 'security:kolečko:security-review', 'závěr:kolečko', 'commit:kolečko:závěr'], 'bez obnovy: volání')
    return k.chyby
  },
}
