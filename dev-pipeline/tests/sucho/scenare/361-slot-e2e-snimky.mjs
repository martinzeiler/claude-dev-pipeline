// 361 · stavba · projekt se zkušebním slotem: E2E měří proti adresám slotu (vypíše je dalkove.py slot stav) a verifikátor pořizuje snímky
// pro hlášení, „před“ z produkce a „po“ ze slotu, do docs/.dalkove/snimky/rez-NN/. Schéma E2E nese pole snimky. Blok snímky slučuje přes
// skupiny verifikátorů i kola: stejná cesta jednou a pozdější návrat vyhrává; cesta je od kořene projektu, snímek mimo projekt nebo bez
// strany a zařízení (ani ve jménu souboru) se nebere. Celý seznam jde do souboru výsledku seřazený po stránkách, návrat nese snimky_pocet;
// když uzavření seznamy nezapíše, nese návrat i seznam. Druhé nasazení (oprava po E2E) si bere slot stejně a commituje i dokumenty jiných řezů.
import { argsStavby, kontrola, stub, e2ePass, oprava, odSkupiny, deploySeSlotem, snimek, souborVysledku, SLOT, SLOT_JMENO, NIC, CWD, PLUGIN } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const SEKCE = [{ nazev: 'Web', kriterii: 7 }, { nazev: 'Admin', kriterii: 7 }]
const S = (stranka, strana, zarizeni) => snimek(stranka, strana, zarizeni)
const ABSOLUTNI = { cesta: `${CWD}/docs/.dalkove/snimky/rez-05/admin-filtr-po-desktop.png`, popis: 'filtr v adminu' }
const SNIMKY_A = [S('detail', 'pred'), S('detail', 'po'), S('detail', 'pred', 'mobil'), S('detail', 'po', 'mobil')]
const SNIMKY_B = [S('admin-prehled', 'po'), S('admin-prehled', 'pred'), ABSOLUTNI, { cesta: '/tmp/mimo-projekt-po-desktop.png', strana: 'po', zarizeni: 'desktop' }, { cesta: 'docs/.dalkove/snimky/rez-05/bez-udaju.png', popis: 'bez strany a zařízení' }]
const PO_OPRAVE = { ...S('detail', 'po'), popis: 'detail po opravě' }
const CEKANE = [
  { cesta: 'docs/.dalkove/snimky/rez-05/admin-filtr-po-desktop.png', popis: 'filtr v adminu', strana: 'po', zarizeni: 'desktop' },
  S('admin-prehled', 'pred'), S('admin-prehled', 'po'), S('detail', 'pred'), PO_OPRAVE, S('detail', 'pred', 'mobil'), S('detail', 'po', 'mobil'),
]
const odpoved = extra => l => {
  if (l === 'deploy:řez 05:1') return deploySeSlotem(l)
  if (l === 'e2e:řez 05:1:a') return e2ePass(7, { vysledek: 'fail', pass: 6, fail: 1, fail_kriteria: [{ kriterium: 'AK3 Detail zájezdu', selhani: 'cena chybí' }], snimky: SNIMKY_A })
  if (l === 'e2e:řez 05:1:b') return e2ePass(7, { snimky: SNIMKY_B }, odSkupiny('b'))
  if (l === 'fix-e2e:řez 05:1') return oprava({ zmenena_mista: ['apps/sucho/detail.ts: cena'] })
  if (l === 'e2e:řez 05:2') return e2ePass(1, { pass_kriteria: ['AK3'], snimky: [PO_OPRAVE] })
  return extra ? extra(l) : null
}

export default {
  nazev: 'slot: E2E proti slotu, snímky před a po v souboru výsledku',
  blok: 'blok-stavby',
  args: argsStavby({ slot: SLOT, kriteria: 14, e2e_sekce: SEKCE }),
  odpoved: odpoved(),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', pokusy: 1, slot: SLOT_JMENO, snimky_pocet: 7 })
    const a = k.jeden('e2e:řez 05:1:a'), b = k.jeden('e2e:řez 05:1:b'), e2 = k.jeden('e2e:řez 05:2')
    for (const x of [a, b, e2]) {
      for (const t of ['Běh nasazuje na zkušební slot: měř proti adresám slotu, ne proti produkci.',
        `Jméno a adresy drženého slotu vypíše \`python3 ${PLUGIN}/scripts/dalkove.py slot stav ${CWD}\``,
        'za přístupovou bránu slotu se dostaneš podle CLAUDE.md projektu a pokynů k přístupu z tohoto zadání',
        'pořiď snímek „před“ z produkce (jen čtení, nic tam neměň) a „po“ ze slotu, desktop vždy a mobil tam, kde se vzhled mění.',
        `Ulož je jako PNG do ${CWD}/docs/.dalkove/snimky/rez-05/ pod jmény <stránka>-<pred|po>-<desktop|mobil>.png (výjimka z pravidla, že pomocné soubory patří do scratchpadu)`,
        'každý vrať v snimky s cestou od kořene projektu, popisem, stranou a zařízením. Řez bez viditelné změny snímky nemá.']) k.obsahuje(x, t)
      k.pole(x, ['snimky'], 'E2E')
    }
    k.obsahuje(a, 'Snímky pro hlášení: pro každou stránku svých sekcí, kterou řez viditelně mění', 'verifikátor skupiny fotí stránky svých sekcí')
    k.obsahuje(e2, 'Snímky pro hlášení: pro každou stránku, kterou řez viditelně mění', 'jeden verifikátor fotí všechny stránky řezu')
    k.obsahuje(e2, 'V kole 2 pořiď znovu jen snímky „po“ stránek, které přeměřuješ; ostatní snímky kola 1 platí.', 'kolo 2 fotí jen přeměřované'); k.neobsahuje(a, 'V kole 2 pořiď znovu', 'věta kola 2 v kole 1')
    const polozka = a && a.schema.properties.snimky.items
    k.rovno(polozka && [polozka.required, polozka.properties.strana.enum, polozka.properties.zarizeni.enum], [['cesta', 'strana', 'zarizeni'], ['pred', 'po'], ['desktop', 'mobil']], 'E2E.snimky položka')
    // Soubor výsledku: sloučeno přes skupiny a kola, po stránkách, desktop před mobilem, „před“ před „po“; pozdější snímek téže cesty vyhrál.
    const soubor = souborVysledku(volani, 'uzavření:řez 05')
    k.rovno(soubor && soubor.snimky, CEKANE, 'soubor výsledku: snimky')
    k.rovno(soubor && soubor.slot, SLOT_JMENO, 'soubor výsledku: slot')
    k.ok(logy.some(l => l === 'E2E 1 verifikátor b: 2 snímků vynecháno (cesta mimo projekt, nebo bez strany a zařízení)'), `log vynechaných snímků: ${JSON.stringify(logy.filter(l => /sním/.test(l)))}`)
    // Druhé nasazení: slot si bere stejně, commit bere i dokumenty jiných řezů; jméno slotu nevrátilo, platí slot prvního nasazení.
    const d2 = k.jeden('deploy:řez 05:2')
    k.obsahuje(d2, `dalkove.py slot vezmi ${CWD}`, 'slot vezmi i ve druhém nasazení'); k.obsahuje(d2, 'patří řezu a commitují se s ním. Dokumenty jiných řezů v docs/ jdou do commitu také.', 'dokumenty jiných řezů do commitu')
    k.neobsahuje(d2, 'Cizí jsou jen rozpracované soubory jiných řezů', 'věta o cizích rozpracovaných souborech')
    k.ok(logy.some(l => l === `deploy běh 2: projekt má zkušební slot a nasazení jméno slotu nevrátilo (platí ${SLOT_JMENO}, který běh už drží)`), 'log druhého nasazení bez jména slotu')

    // Uzavření nevrátilo výsledek: seznamy nejsou zapsané a návrat nese celý seznam snímků.
    const bez = await spust({ blok: 'blok-stavby', args: this.args, odpoved: odpoved(l => l === 'uzavření:řez 05' ? NIC : null) })
    k.navrat(bez.vysledek, { ok: true, vysledek: 'hotovo', seznamy_zapsane: false, slot: SLOT_JMENO, snimky_pocet: 7, snimky: CEKANE })

    // Řez bez viditelné změny: verifikátor snímky nevrátí, soubor výsledku nese prázdný seznam.
    const zadne = await spust({ blok: 'blok-stavby', args: argsStavby({ slot: SLOT }), odpoved: l => l === 'deploy:řez 05:1' ? deploySeSlotem(l) : null })
    k.navrat(zadne.vysledek, { ok: true, vysledek: 'hotovo', snimky_pocet: 0 })
    k.rovno((souborVysledku(zadne.volani, 'uzavření:řez 05') || {}).snimky, [], 'řez bez viditelné změny: snimky v souboru výsledku')
    return k.chyby
  },
}
