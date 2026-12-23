// 368 · kolečko · projekt se zkušebním slotem: kolečko nasazuje na slot a měří E2E proti němu. Zadání nasazení nese věty o slotu (slot
// vezmi jako první krok, kódy 0, 4 a 2, čistý strom s celým docs/, opis řádků do zápisu), zadání commitu bez nasazení ne. Autor scénářů
// kolečka ví, že scénáře míří na slot; verifikátor měří proti adresám slotu a pořizuje snímky do docs/.dalkove/snimky/kolecko/. Snímky
// se slučují přes kola (stejná cesta jednou, pozdější vyhrává); soubor výsledku kolečka nese slot a snimky, návrat slot a snimky_pocet,
// celý seznam jen když ho závěr do souboru nezapsal.
import { argsKolecko, kontrola, rozhrani, stub, e2ePass, oprava, deploySeSlotem, snimek, souborVysledku, SLOT, SLOT_JMENO, VETY_SLOTU, CWD, PLUGIN } from '../stuby.mjs'
import { spust } from '../harness.mjs'

const K = (stranka, strana, zarizeni) => snimek(stranka, strana, zarizeni, 'kolecko')
const KOLO1 = [K('export', 'po'), K('export', 'pred'), K('export', 'po', 'mobil'), K('export', 'pred', 'mobil')]
const PO_OPRAVE = { ...K('export', 'po'), popis: 'export po opravě' }
const CEKANE = [K('export', 'pred'), PO_OPRAVE, K('export', 'pred', 'mobil'), K('export', 'po', 'mobil')]
const odpoved = extra => l => {
  if (l === 'deploy:kolečko:1') return deploySeSlotem(l)
  if (l === 'e2e:kolečko:1') return e2ePass(5, { vysledek: 'fail', pass: 4, fail: 1, fail_kriteria: ['AK3 Export: prázdný řádek'], snimky: KOLO1 })
  if (l === 'fix-e2e:kolečko:1') return oprava({ zmenena_mista: ['apps/api/export.ts: radky'] })
  if (l === 'e2e:kolečko:2') return e2ePass(1, { pass_kriteria: ['AK3'], snimky: [PO_OPRAVE] })
  return extra ? extra(l) : null
}

export default {
  nazev: 'kolečko se slotem: nasazení na slot, E2E proti slotu, snímky v souboru výsledku',
  blok: 'blok-kolecko',
  args: argsKolecko({ slot: SLOT }),
  odpoved: odpoved(),
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', review_passed: true, slot: SLOT_JMENO, snimky_pocet: 4, snimky: CEKANE })
    k.rovno(v && v.deploy && v.deploy.stav, 'success', 'návrat.deploy.stav')
    const d1 = k.jeden('deploy:kolečko:1'), d2 = k.jeden('deploy:kolečko:2')
    const VEZMI = `pusť mimo sandbox \`python3 ${PLUGIN}/scripts/dalkove.py slot vezmi ${CWD} --nasazeni\``
    for (const d of [d1, d2]) for (const t of ['V projektu se zkušebním slotem jde nasazení kolečka na slot: produkce se nedotýkej, větev do main neslučuj a příkaz nasazení z runbooku spouštěj výhradně s prostředím slotu.',
      `Dřív než cokoli jiného (před oknem i commitem) ${VEZMI}`,
      'Při kódu 0 vypíše řádek „slot: <jméno> …“ a adresy slotu: slot patří tomuto běhu, i když ho nástroj projektu vede jako obsazený',
      'jeho jméno vrať v poli slot',
      'Při kódu 4 běh slot nemá (žádný volný, nebo držený slot nese cizí commit): necommituj, nenasazuj a vrať stav bez-slotu s posledním řádkem výstupu v duvod.',
      'Při kódu 2 (stav slotu nejde přečíst), při jakémkoli jiném kódu, pádu skriptu nebo výstupu bez řádku „slot:“ necommituj, nenasazuj a vrať failed s infra: true, infra_trida: clovek a výstupem příkazu v duvod.',
      'Brána nasazení na slot počítá i nesledované soubory a strom musí zůstat čistý po celé nasazení: do commitu kolečka vezmi celé docs/ včetně rozpracovaných dokumentů řezů a před příkazem nasazení ověř prázdný `git status --porcelain`.',
      'commitni ji zprávou „docs: dokumenty běhu“ a nasazení pusť znovu, nejvýš dvakrát.',
      'Poslední řádek příkazu nasazení a řádek zkoušky kritických cest opiš do zápisu nasazení doslova.']) k.obsahuje(d, t)
    if (d1) k.ok(d1.prompt.indexOf(VEZMI) > 0 && d1.prompt.indexOf(VEZMI) < d1.prompt.indexOf('Po kontrole okna (níž) commit zbylých změn'), 'slot vezmi stojí před commitem kolečka')
    k.pole(d1, ['slot'], 'DEPLOY'); k.rovno(d1 && d1.schema.properties.stav.enum, ['success', 'failed', 'commit-only', 'odlozeno', 'bez-slotu', 'srovnat-main'], 'DEPLOY.stav')
    // Commit bez nasazení (po fázích oprav a v závěru) slot nebere.
    const commity = volani.filter(x => /^commit:kolečko:/.test(x.label))
    k.ok(commity.length > 0, 'kolečko bez commitu bez nasazení')
    for (const c of commity) k.ok(!VETY_SLOTU.test(c.prompt), `${c.label}: commit bez nasazení zmiňuje slot`)
    for (const x of volani.filter(x => /^(thermo|review|security|verify|dluh|oblasti|fix-e2e):/.test(x.label))) k.ok(!VETY_SLOTU.test(x.prompt), `${x.label}: zadání mimo nasazení a E2E zmiňuje slot`)
    // Scénáře kolečka míří na slot a adresu nenesou napevno.
    k.obsahuje(k.jeden('e2e-scénáře:kolečko'), 'Nasazeno je na zkušebním slotu, ne na produkci: scénáře piš proti slotu a jeho adresu do nich nepiš napevno (verifikátor si ji zjistí); krok, který smí proběhnout až na produkci, do scénářů nepatří.', 'scénáře kolečka míří na slot')
    const e1 = k.jeden('e2e:kolečko:1'), e2 = k.jeden('e2e:kolečko:2')
    for (const e of [e1, e2]) {
      for (const t of ['Nasazeno je na zkušebním slotu, ne na produkci: scénáře měř proti adresám slotu.',
        `Který slot běh drží a jeho adresy řekne \`python3 ${PLUGIN}/scripts/dalkove.py slot stav ${CWD}\``,
        'přístupovou bránou slotu projdeš podle CLAUDE.md projektu a pokynů k přístupu v tomto zadání',
        'Pro hlášení pořiď snímky: u každé stránky, kterou opravy kolečka viditelně mění, snímek „před“ z produkce (jen čtení, nic tam neměň) a „po“ ze slotu; desktop vždy, mobil jen kde se vzhled mění.',
        `Soubory PNG ulož do ${CWD}/docs/.dalkove/snimky/kolecko/ se jménem <stránka>-<pred|po>-<desktop|mobil>.png (sem, ne do scratchpadu) a vrať je v snimky (cesta od kořene projektu, popis, strana, zarizeni).`]) k.obsahuje(e, t)
      k.pole(e, ['snimky'], 'E2E')
    }
    k.obsahuje(e2, 'V kole 2 foť znovu jen „po“ u stránek, které přeměřuješ; ostatní snímky kola 1 platí.', 'kolo 2 fotí jen přeměřované'); k.neobsahuje(e1, 'V kole 2 foť znovu', 'věta kola 2 v kole 1')
    const soubor = souborVysledku(volani, 'závěr:kolečko')
    k.rovno(soubor && [soubor.slot, soubor.snimky], [SLOT_JMENO, CEKANE], 'soubor výsledku kolečka: slot a snimky')
    // Druhé nasazení jméno slotu nevrátilo: platí slot prvního.
    k.ok(logy.some(l => l === `deploy: projekt má zkušební slot a nasazení jméno slotu nevrátilo (platí ${SLOT_JMENO} z dřívějšího nasazení)`), `log druhého nasazení bez jména slotu: ${JSON.stringify(logy.filter(l => /slot/.test(l)))}`)
    rozhrani(k, volani)

    // Závěr soubor výsledku zapsal: návrat nese slot a počet snímků, seznam ne.
    const zapsano = await spust({ blok: 'blok-kolecko', args: this.args, odpoved: odpoved(l => l === 'závěr:kolečko' ? stub(l, { vysledek_soubor: `${CWD}/docs/.vysledek-kolecko.json` }) : null) })
    k.navrat(zapsano.vysledek, { ok: true, vysledek: 'hotovo', slot: SLOT_JMENO, snimky_pocet: 4, vysledek_soubor: `${CWD}/docs/.vysledek-kolecko.json` })
    k.ok(zapsano.vysledek && !('snimky' in zapsano.vysledek), 'návrat se zapsaným souborem nese seznam snímků')

    // Kolečko, které podle args.faze nenasazovalo (žádná oprava nezměnila strom): hotový návrat nese prázdný slot a nula snímků.
    const bezNasazeni = await spust({ blok: 'blok-kolecko', args: argsKolecko({ slot: SLOT, faze: ['bezpecnost'] }), odpoved: () => null })
    k.navrat(bezNasazeni.vysledek, { ok: true, vysledek: 'hotovo', slot: '', snimky_pocet: 0 })
    k.ok(!bezNasazeni.volani.some(x => /^(deploy|e2e):/.test(x.label)), 'kolečko s args.faze bez změny stromu nasazovalo')
    k.rovno((souborVysledku(bezNasazeni.volani, 'závěr:kolečko') || {}).snimky, [], 'kolečko bez nasazení: snimky v souboru výsledku')
    return k.chyby
  },
}
