// 260 · kolečko · 1.13.0 (spec A4): args.faze ["bezpecnost"] s bezpečnostní opravou, která změnila strom: brána, commit s fix(security),
// nasazení, E2E scénáře a E2E kolečka, závěr. Thermo, code-review ani dluh neběží; brána před nasazením se po zelené bráně vlny neopakuje.
import { argsKolecko, kontrola, parsujLabel, oprava, hash, CWD } from '../stuby.mjs'

const SEC = hash('fix(security) kolečko 260')

export default {
  nazev: 'kolečko: faze ["bezpecnost"] s opravou, brána, fix(security), nasazení a E2E',
  blok: 'blok-kolecko',
  args: argsKolecko({ faze: ['bezpecnost'] }),
  odpoved(label) {
    const l = parsujLabel(label)
    const bezp = /bezpe/.test(l.dalsi[0] || '')
    if (label === 'security:kolečko:čočka') return { nalezu: 1, blokujicich: 1, report_path: `${CWD}/docs/reviews/kolecko-security-cocka.md`, balicky: [{ soubory: ['apps/api/auth.ts'], nalezy: ['S1'], security: true }], follow_up_ids: [], metodika: 'vlastní průchod' }
    if (l.typ === 'fix' && bezp) return oprava({ security: true, opravene_ids: ['S1'], zmenena_mista: ['apps/api/auth.ts: overOpravneni'] })
    if (l.typ === 'commit' && bezp) return { stav: 'commit-only', commit: hash('kolecko: bezpečnost 260'), security_commity: [SEC], duvod: '' }
    return null
  },
  over(v, volani, logy, beh) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', review_passed: true, thermo: null, review: { kolo1: null } })
    k.rovno(volani.map(x => x.label), ['security:kolečko:čočka', 'security:kolečko:security-review', 'fix:kolečko:bezpečnost:1', 'verify:kolečko:bezpečnost:1', 'commit:kolečko:bezpečnost',
      'deploy:kolečko:1', 'e2e-scénáře:kolečko', 'e2e:kolečko:1', 'závěr:kolečko', 'commit:kolečko:závěr'], 'volání kolečka v pořadí')
    k.nic(/^(thermo|fix-thermo|oblasti|review|dluh):/, 'agent přeskočené fáze')
    k.nic(/^verify:kolečko:před nasazením/, 'brána před nasazením po zelené bráně bezpečnostní vlny')
    // Commit vlny nese bezpečnostní opravu a pokyn k samostatnému commitu fix(security); hash jde do návratu a k ověření do závěru.
    const c = k.jeden('commit:kolečko:bezpečnost')
    k.obsahuje(c, 'apps/api/auth.ts', 'soubory bezpečnostní opravy'); k.obsahuje(c, 'fix(security)', 'commit fix(security)')
    k.ok(v && v.security && v.security.commity.includes(SEC) && v.commity.includes(SEC), `bezpečnostní commit v návratu: ${JSON.stringify(v && v.security)}`)
    k.obsahuje(k.jeden('závěr:kolečko'), SEC, 'bezpečnostní commit k ověření v závěru')
    // Nasazení a E2E proběhly: návrat nese jejich skutečné stavy, ne „nevztahuje-se“.
    k.rovno(v && v.deploy && v.deploy.stav, 'success', 'návrat.deploy.stav'); k.rovno(v && v.e2e && v.e2e.vysledek, 'pass', 'návrat.e2e.vysledek')
    k.ok(!logy.some(l => /nasazení a E2E se nevztahují/.test(l)), 'log „nevztahují se“ po opravě')
    k.rovno(beh.faze, ['Bezpečnost', 'Deploy a E2E', 'Závěr'], 'fáze ohlášené runtime')
    k.obsahuje(k.jeden('závěr:kolečko'), 'thermo přeskočeno; kolo 1 přeskočeno; dluh přeskočen; bezpečnost 1 nálezů, 1 blokujících, commity 1', 'kola v journalu')
    return k.chyby
  },
}
