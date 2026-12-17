// 315 · stavba · 1.13.0 (spec E3): scratchpad sdílejí souběžní agenti a pomocné soubory stejného jména si přepisovali. Rámec každého agenta
// stavby nese větu, že pomocné soubory patří do scratchpadu jen pod podsložku podle jeho labelu; jméno podsložky dosazuje blok (label
// bez diakritiky, oddělovače jako pomlčky). Souběžní agenti (části, review a thermo) mají různé podsložky, opakované zadání i nástupce
// po předávce stejnou jako předchůdce. Načítací agent args a sonda rámec nemají.
import { argsStavby, casti, kontrola, rozhrani, stub, NIC, CWD, PLUGIN, S } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const veta = slozka => `Pomocné soubory (skripty, výpisy, dočasná data) piš do scratchpadu jen pod podsložku ${slozka}/: scratchpad sdílíš se souběžnými agenty a soubor stejného jména by si přepsali.`
const podslozka = v => { const m = /jen pod podsložku (\S+)\/: scratchpad sdílíš/.exec(v.prompt); return m ? m[1] : null }
const PREDAVKA = `${CWD}/docs/reviews/predavka-a315.md`

export default {
  nazev: 'stavba: rámec posílá pomocné soubory do podsložky scratchpadu podle labelu',
  blok: 'blok-stavby',
  args: argsStavby({ casti: casti([['K1'], ['K2']]), kontrakt_potreba: true }),
  odpoved: () => null,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo' })
    const bez = volani.filter(x => !podslozka(x)).map(x => x.label)
    k.ok(!bez.length, `zadání bez věty o podsložce scratchpadu: ${bez.join(', ')}`)
    k.ok(!volani.some(x => /<podsložka agenta>/.test(x.prompt)), 'nedosazený zástupný text podsložky v zadání')
    for (const [label, slozka] of [['implement:řez 05:kontrakt:1', 'implement-rez-05-kontrakt-1'], ['implement:řez 05:část K1:1', 'implement-rez-05-cast-k1-1'], ['implement:řez 05:integrace:1', 'implement-rez-05-integrace-1'],
      ['review:řez 05:část K2:1', 'review-rez-05-cast-k2-1'], ['thermo:řez 05:integrace', 'thermo-rez-05-integrace'], ['verify:řez 05:1', 'verify-rez-05-1'], ['deploy:řez 05:1', 'deploy-rez-05-1'],
      ['e2e:řez 05:1', 'e2e-rez-05-1'], ['uzavření:řez 05', 'uzavreni-rez-05']]) k.obsahuje(k.jeden(label), veta(slozka), `větu s podsložkou ${slozka}`)
    // Souběžní agenti mají různé podsložky; různé labely nikdy nesdílejí podsložku.
    const c1 = k.jeden('implement:řez 05:část K1:1'), c2 = k.jeden('implement:řez 05:část K2:1')
    k.soubezne(c1, c2); k.ok(c1 && c2 && podslozka(c1) !== podslozka(c2), `souběžné části sdílejí podsložku: ${c1 && podslozka(c1)}`)
    k.ok(new Set(volani.map(podslozka)).size === new Set(volani.map(x => x.label)).size, 'různé labely, různé podsložky')
    rozhrani(k, volani)

    // Opakované zadání (agent nevrátil výsledek) i nástupce po předávce pracují v podsložce předchůdce; věta je v zadání jednou.
    const stafeta = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: (l, p, o, st) => {
      if (l === 'implement:řez 05:1') return st.pocty[l] === 1 ? NIC : stub(l, { stav: 'castecne', predavka: PREDAVKA })
      return null
    } })
    const s = kontrola(stafeta.volani)
    s.navrat(stafeta.vysledek, { ok: true, vysledek: 'hotovo' })
    const im = s.pocet(/^implement:řez 05:1$/, 2, 'první zadání a opakování')
    for (const x of [...im, s.jeden('implement:řez 05:1:n2')]) { s.obsahuje(x, veta('implement-rez-05-1'), 'podsložku předchůdce'); s.ok(x && x.prompt.split('jen pod podsložku').length === 2, `${x && x.label}: věta o podsložce jednou`) }
    k.chyby.push(...s.chyby.map(c => `opakování a předávka: ${c}`))

    // Obnova: obnova-stav má rámec i podsložku; načítací agent args a sonda rámec nemají a větu nenesou.
    const obnova = await spust({ blok: 'blok-stavby', args: argsStavby({ obnova: { od_faze: 'deploy', znacka: 'Z315', pokus: 1 } }), odpoved: () => null })
    k.obsahuje(obnova.volani.find(x => x.label === 'obnova-stav:řez 05'), veta('obnova-stav-rez-05'), 'podsložku obnova-stav')
    const nacteni = await spust({ blok: 'blok-stavby', args: { cwd: CWD, plugin_root: PLUGIN, rez: 5, args_file: 'docs/.stavba-05.json' }, odpoved: l => (/^implement:/.test(l) ? NIC : null) })
    const bezRamce = nacteni.volani.filter(x => /^(args|sonda):/.test(x.label))
    k.ok(bezRamce.length >= 2 && bezRamce.every(x => !/scratchpad/.test(x.prompt)), `args a sonda bez věty o scratchpadu: ${bezRamce.map(x => `${x.label}:${/scratchpad/.test(S(x.prompt))}`).join(', ')}`)
    return k.chyby
  },
}
