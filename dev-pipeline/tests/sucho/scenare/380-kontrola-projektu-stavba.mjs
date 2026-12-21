// 380 · stavba · stálé pole kontrola (1.15.0, spec A): brána pustí jen celou kontrolu projektu, jejíž doklad bere nasazení, a nasazení ji
// znovu nepouští (jen když nástroj doklad odmítne). Měřidla kritérií brána pouští navíc jako dřív. Platí i pro bránu po opravě po E2E.
// Bez pole je zadání brány i nasazení beze změny.
import { argsStavby, kontrola, rozhrani, e2ePass, oprava } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const PRIKAZ = 'node provoz/nasad.mjs kontrola'
const E2E_FAIL = l => l === 'e2e:řez 05:1' ? e2ePass(8, { vysledek: 'fail', pass: 7, fail: 1, fail_kriteria: ['AK3: prázdný řádek'] })
  : l === 'fix-e2e:řez 05:1' ? oprava({ zmenena_mista: ['apps/sucho/export.ts: radky'] }) : null

export default {
  nazev: 'pole kontrola: brána je celá kontrola projektu, nasazení ji neopakuje',
  blok: 'blok-stavby',
  args: argsStavby({ kontrola: PRIKAZ }),
  odpoved: E2E_FAIL,
  async over(v, volani) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo' })
    const brany = volani.filter(x => /^verify:řez 05/.test(x.label))
    k.ok(brany.length === 2, `brána řezu a brána po opravě po E2E: ${brany.map(x => x.label).join(', ')}`)
    for (const b of brany) {
      k.obsahuje(b, `spusť celou kontrolu projektu jediným příkazem \`${PRIKAZ}\``, 'příkaz kontroly')
      k.obsahuje(b, 'Typecheck, testy ani kontroly pre-commitu zvlášť nepouštěj', 'bez druhého měření')
      k.obsahuje(b, 'postup v sekci Celá kontrola projektu tvých pokynů', 'odkaz na postup')
      k.obsahuje(b, 'Spusť měřidla kritérií', 'měřidla kritérií zůstávají')
      k.obsahuje(b, 'Je to poslední příkaz brány: měřidla kritérií a hledání pahýlů udělej před ním', 'kontrola až po měřidlech')
      k.ok(/typecheck z cache sem nepatří/.test(b.schema.properties.z_cache.description), `${b.label}: z_cache platí jen pro testy`)
      k.neobsahuje(b, 'spusť typecheck a testy projektu podle CLAUDE.md', 'staré znění brány')
    }
    for (const d of volani.filter(x => /^deploy:řez 05/.test(x.label))) k.obsahuje(d, `Celou kontrolu projektu (\`${PRIKAZ}\`) pustila brána nad týmž stromem a doklad zapsala: znovu ji nepouštěj.`, 'nasazení kontrolu neopakuje')
    rozhrani(k, volani)

    const bez = await spust({ blok: 'blok-stavby', args: argsStavby(), odpoved: E2E_FAIL })
    for (const x of bez.volani) k.ok(!/celou kontrolu projektu|Celou kontrolu projektu/i.test(x.prompt), `bez pole kontrola, ${x.label}: zadání ji zmiňuje`)
    k.obsahuje(bez.volani.find(x => x.label === 'verify:řez 05:1'), 'spusť typecheck a testy projektu podle CLAUDE.md', 'bez pole: znění brány')
    k.ok(/testů nebo typechecku z cache/.test(bez.volani.find(x => x.label === 'verify:řez 05:1').schema.properties.z_cache.description), 'bez pole: z_cache i pro typecheck')
    return k.chyby
  },
}
