// 360 · stavba · projekt se zkušebním slotem (args nesou stálé pole slot): běh nasazuje na slot, ne na produkci. Zadání nasazení nese
// věty o slotu: slot si agent bere jako první krok skriptem dalkove.py (kódy 0, 4 a 2 i každý jiný výsledek), strom musí být čistý a commit řezu bere celé
// docs/ (věta o netrackovaných dokumentech jiných řezů neplatí), do zápisu nasazení se opisuje poslední řádek nasazovacího příkazu a řádek
// zkoušky kritických cest. Schéma DEPLOY zná stav bez-slotu a pole slot; jméno slotu z návratu nasazení nese návrat bloku, historie
// nasazení i soubor výsledku. Agenti mimo nasazení a E2E o slotu nevědí. Nasazení, které jméno slotu nevrátí, blok zaloguje.
import { argsStavby, kontrola, rozhrani, deploySeSlotem, souborVysledku, SLOT, SLOT_JMENO, VETY_SLOTU, CWD, PLUGIN } from '../stuby.mjs'
import { spust } from '../harness.mjs'

export default {
  nazev: 'slot: nasazení na slot, návrat i soubor výsledku nesou slot',
  blok: 'blok-stavby',
  args: argsStavby({ slot: SLOT }),
  odpoved: l => l === 'deploy:řez 05:1' ? deploySeSlotem(l) : null,
  async over(v, volani, logy) {
    const k = kontrola(volani)
    k.navrat(v, { ok: true, vysledek: 'hotovo', pokusy: 1, deploy: 'success', slot: SLOT_JMENO, snimky_pocet: 0 })
    k.rovno(v && v.nasazeni && v.nasazeni.map(x => x.slot), [SLOT_JMENO], 'historie nasazení nese slot')
    const d = k.jeden('deploy:řez 05:1')
    const VEZMI = `spusť mimo sandbox \`python3 ${PLUGIN}/scripts/dalkove.py slot vezmi ${CWD} --nasazeni\``
    for (const t of ['Běh nasazuje na zkušební slot projektu: na produkci nesaháš, do main nic neslučuješ a nasazovací příkaz runbooku pouštíš jen s prostředím slotu.',
      `Jako úplně první krok, před oknem, podmínkami i commitem, ${VEZMI}`,
      'Kód 0: výstup nese řádek „slot: <jméno> …“ a pod ním adresy slotu; slot drží tento běh, i když ho nástroj projektu hlásí jako obsazený',
      'jméno slotu vrať v poli slot',
      'Kód 4: běh slot nemá (žádný není volný, nebo držený slot nese cizí commit); nic necommituj ani nenasazuj a vrať stav bez-slotu s posledním řádkem výstupu v duvod.',
      'Kód 2 (stav slotu nejde přečíst), jakýkoli jiný kód, pád skriptu nebo výstup bez řádku „slot:“: nic necommituj ani nenasazuj a vrať failed s infra: true, infra_trida: clovek a výstupem příkazu v duvod.',
      'do commitu vezmi i zbytek docs/ včetně rozpracovaných PRD a scénářů jiných řezů, strom musí být před nasazením na slot čistý.',
      'Nasazení na slot chce po celou dobu čistý strom a brána nasazení počítá i nesledované soubory: před nasazovacím příkazem ověř, že `git status --porcelain` je prázdný',
      'commitni zprávou „docs: dokumenty běhu“',
      'Skončí-li nasazovací příkaz kvůli změně stromu a změna je jen v docs/, commitni ji stejnou zprávou a nasazení zopakuj, nejvýš dvakrát.',
      'Do zápisu nasazení opiš doslova poslední řádek nasazovacího příkazu a řádek zkoušky kritických cest.']) k.obsahuje(d, t)
    k.neobsahuje(d, 'nech netrackované, commituje je jejich řez', 'věta o netrackovaných dokumentech jiných řezů')
    // Slot se bere dřív než cokoli jiného: věta stojí před pokyny ke commitu i před pravidlem odkladu.
    if (d) k.ok(d.prompt.indexOf(VEZMI) > 0 && d.prompt.indexOf(VEZMI) < d.prompt.indexOf('Jeden commit na vize větvi') && d.prompt.indexOf(VEZMI) < d.prompt.indexOf('Nese-li runbook, pokyn nebo zadání zakázané okno'), 'slot vezmi stojí před commitem a před pravidlem odkladu')
    k.pole(d, ['slot', 'stav', 'kriticke_cesty'], 'DEPLOY')
    k.rovno(d && d.schema.properties.stav.enum, ['success', 'failed', 'commit-only', 'odlozeno', 'bez-slotu', 'srovnat-main'], 'DEPLOY.stav')
    const soubor = souborVysledku(volani, 'uzavření:řez 05')
    k.rovno(soubor && [soubor.slot, soubor.snimky, soubor.nasazeni[0].slot], [SLOT_JMENO, [], SLOT_JMENO], 'soubor výsledku: slot, snimky, slot v historii nasazení')
    for (const x of volani.filter(x => /^(implement|review|thermo|verify):/.test(x.label))) k.ok(!VETY_SLOTU.test(x.prompt), `${x.label}: zadání mimo nasazení a E2E zmiňuje slot`)
    k.ok(!logy.some(l => /jméno slotu nevrátilo/.test(l)), 'log o chybějícím jménu slotu při vráceném slotu')
    rozhrani(k, volani)

    // Agent nasazení jméno slotu nevrátil: řez doběhne, návrat nese prázdný slot a log to řekne.
    const bez = await spust({ blok: 'blok-stavby', args: this.args, odpoved: () => null })
    k.navrat(bez.vysledek, { ok: true, vysledek: 'hotovo', slot: '', snimky_pocet: 0 })
    k.ok(bez.logy.some(l => l === 'deploy běh 1: projekt má zkušební slot a nasazení jméno slotu nevrátilo'), `log o chybějícím jménu slotu: ${JSON.stringify(bez.logy.filter(l => /slot/.test(l)))}`)

    // Uzavření zapsalo soubor výsledku: návrat nese slot a počet snímků, seznam snímků ani historii nasazení ne.
    const zapsano = await spust({ blok: 'blok-stavby', args: this.args, odpoved: l => l === 'deploy:řez 05:1' ? deploySeSlotem(l) : l === 'uzavření:řez 05' ? { ok: true, thermo_nesesouhlaseno: 0, chybejici_doklady: [], vysledek_soubor: `${CWD}/docs/.vysledek-stavba-05.json` } : null })
    k.navrat(zapsano.vysledek, { ok: true, vysledek: 'hotovo', slot: SLOT_JMENO, snimky_pocet: 0, seznamy_zapsane: true, vysledek_soubor: `${CWD}/docs/.vysledek-stavba-05.json` })
    k.ok(zapsano.vysledek && !('snimky' in zapsano.vysledek) && !('nasazeni' in zapsano.vysledek), `návrat se zapsaným souborem nenese seznamy: ${JSON.stringify(zapsano.vysledek && Object.keys(zapsano.vysledek))}`)
    return k.chyby
  },
}
