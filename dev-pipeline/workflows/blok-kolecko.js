export const meta = {
  name: 'blok-kolecko',
  description: 'dev-pipeline závěrečné review kolečko vize a údržbový běh: thermo, code-review kolo 1, dluh z follow-ups, bezpečnost, deploy a E2E, závěr (faze je zúží, rezim udrzba přidá review várek); neúspěch vrací fázi obnovy, odklad čas nejdriv, limit účtu fázi agenti.',
  whenToUse: 'Spouští orchestrátor /dev-pipeline:orchestrate ve finální fázi vize a v údržbovém běhu, nebo uživatel výslovně nad větší sérií změn, s args {cwd, plugin_root, args_file} (soubor docs/.kolecko.json) nebo celými args; schéma: KONTRAKT.md. Bez args nic nedělá; na jeden řez jen s faze.',
  phases: [
    { title: 'Vstup', detail: 'jen s args_file: agent načte args ze souboru' },
    { title: 'Thermo', detail: 'strukturální audit větve, oprava jen BLOCKER/HIGH, brána, commit' },
    { title: 'Code-review 1', detail: 'korektnost větve po oblastech souběžně a commity bez review ze staveb, opravy po balíčcích souběžně (balíček nad 6 nálezů po dávkách ve vlnách bez společného souboru), brána, commit' },
    { title: 'Dluh', detail: 'nejdřív čitelnost z E2E řezů (položky [oprava] s textem „čitelnost:“ z docs/follow-ups.md, až pět várek po 40), pak ostatní [oprava] napříč řezy podle závažnosti, až tři várky po 40; s dluh „beh“ jen položky zapsané do follow-ups od od_commitu; oprava mimo čitelnost jen s testem (jedno doplnění, pak selhání várky); varky_citelnosti a varky_dluhu stropy várek snižují; po balíčcích, v režimu údržby po várce jedno kolo review s opravou blokujících, brána, commit; várka zastavená kontrolou testu nebo review se odloží do patche a necommituje; závěr opravené a už vyřešené přeškrtne' },
    { title: 'Bezpečnost', detail: 'bezpečnostní čočka s checklistem ∥ security-review, opravy bez commitu, brána, samostatný commit fix(security)' },
    { title: 'Deploy a E2E', detail: 's args.faze jen po opravě, která změnila strom, s args.srovnani vždy; brána (jen když se strom od poslední zelené brány změnil), nasazení se zápisem nasazení (příkazy po cílech, zkouška kritických cest; v projektu se zkušebním slotem na slot, bez volného slotu zastavení s fází ceka-na-slot, bez hlavní větve ve větvi běhu s fází srovnat-main), E2E scénáře kolečka (v režimu údržby kritérium mimo stálé Povolení jen do jen_testem), verifikátoři po skupinách sekcí, jedna oprava (oprava kódu přes jedno kolo review a bránu), čitelnost do follow-ups' },
    { title: 'Závěr', detail: 'journal, follow-ups, kontroly projektu nad docs, plné seznamy včetně rozhodnutí a sporů do docs/.vysledek-kolecko.json, docs/.review-passed, commit docs' },
  ],
}

// ---------- vstup ----------
let a = args
if (typeof a === 'string') { try { a = JSON.parse(a) } catch { a = null } }
const S = v => String(v == null ? '' : v)
// Args ze souboru (1.6.0, jako ve stavbě): orchestrátor předá jen {cwd, plugin_root, args_file}, args načte agent, protože skript
// Workflow soubory číst neumí. Soubor kolečka nese rez „kolecko“: soubor stavby (číslo řezu) blok odmítne dřív, než cokoli spustí.
if (a && typeof a === 'object' && S(a.args_file).trim()) {
  const { args_file: argsFile, ...volani } = a
  if (!volani.cwd) { log('blok-kolecko: args_file bez cwd ve volání – nic se nespustilo'); return { ok: false, duvod: 'args_file: volání musí nést cwd' } }
  const soubor = S(argsFile).trim().startsWith('/') ? S(argsFile).trim() : `${S(volani.cwd)}/${S(argsFile).trim().replace(/^\.\//, '')}`
  // Typy polí jako ve stavbě: kolečko čte řetězce, seznamy a objekt hypotéz, typ brání opisu jiné hodnoty než ze souboru.
  const t = (type, d) => ({ type, description: d || 'hodnota opsaná ze souboru beze změny' })
  const ARGS = { type: 'object', properties: {
    chyba: t('string', 'jen když soubor args chybí nebo není platný JSON: důvod; jinak nevyplňuj'),
    ...Object.fromEntries(['cwd', 'plugin_root', 'vize', 'produkt', 'rez', 'base', 'ne_cile', 'runbook', 'deploy_mode', 'deploy_okno', 'app_pristup', 'rychle_kontroly', 'kriticke_cesty_seznam', 'kontrola', 'dluh', 'od_commitu', 'rezim'].map(k => [k, t('string')])),
    // Stropy várek údržbového běhu (1.13.0, spec B2): čísla; typ dovoluje null, aby agent pole, které soubor nemá, nevyplňoval nulou.
    ...Object.fromEntries(['varky_citelnosti', 'varky_dluhu'].map(k => [k, t(['integer', 'null'], 'celé číslo přesně jako v souboru; když ho soubor nemá, nevyplňuj')])),
    // Fáze kolečka (1.13.0, spec A4) a pokyny orchestrátora k nasazení (spec E5): seznam a objekt, opis hlídá _delky jako u ostatních polí.
    faze: { type: 'array', items: { type: 'string' }, description: 'celé pole beze změny' },
    hypotezy: { type: 'object', properties: Object.fromEntries(['text', 'nasazeni'].map(k => [k, t('string')])), description: 'celý objekt beze změny' },
    // Obnova do souboru nepatří (1.7.0, jako ve stavbě): přichází jen z volání orchestrátora.
    rozhodnuti_majitele: { type: 'array', items: { type: 'string' }, description: 'celé pole beze změny' },
    // Zkušební slot projektu (jako ve stavbě): stálé pole běhu, objekt; opis hlídá seznam _pole i délka v _delky.
    slot: { type: 'object', properties: Object.fromEntries(['tabulka', 'stav', 'doklad', 'jmeno', 'rezervuj', 'pust'].map(k => [k, t('string')])), description: 'celý objekt beze změny' },
    srovnani: { type: 'object', properties: { commit: t('string'), soubory: { type: 'array', items: { type: 'string' } }, rezy: { type: 'array', items: { type: 'string' } }, skupiny: { type: 'array', items: { type: 'object', properties: { nazev: t('string'), soubory: { type: 'array', items: { type: 'string' } } } } }, rozbor: t('string') }, description: 'celý objekt beze změny' },
    bez_review: { type: 'array', items: { type: 'object', properties: { rez: { type: 'string' }, commit: { type: 'string' }, popis: { type: 'string' } } }, description: 'commity bez review ze staveb, celé pole beze změny' },
    _pole: { type: 'array', items: { type: 'string' }, description: 'seznam polí souboru (_pole) opsaný přesně' },
    _delky: { type: 'object', description: 'objekt _delky ze souboru opsaný přesně' },
  } }
  phase('Vstup')
  // Kontrola opisu proti _pole souboru (1.7.0, jako ve stavbě): chybí = pole ze _pole, které schéma bloku zná a návrat nemá
  // (nebo má prázdné).
  // Stálá pole jdou z docs/.run-args.json, které orchestrátor smí změnit po složení souboru bloku (rozhodnutí majitele, změna
  // pokynů k prostředí): _pole souboru je pak nezná. Navíc se proto nepočítají (revize 1.7.0: rozhodnutí zapsané po složení
  // souboru by blok zastavilo, nebo by ho druhé načtení „podle _pole“ vypustilo). Pole volání mají přednost, jejich opis se
  // nekontroluje. Navíc vrácené pole s prázdnou hodnotou se zahodí: soubor ho nemá a blok chybějící pole bere jako prázdné.
  // Stejná sémantika platí ve všech třech blocích, včetně kontroly obsahu podle _delky (1.11.0, spec E2): délka kompaktního JSON pole
  // v UTF-16 jednotkách se porovná s JSON.stringify; soubor bez _delky se nekontroluje.
  const VOLANI_POLE = ['cwd', 'plugin_root', 'rez', 'args_file']
  const STALA_POLE = ['app_pristup', 'runbook', 'deploy_mode', 'deploy_okno', 'ne_cile', 'mapa_vize', 'vize', 'produkt', 'rozhodnuti_majitele', 'rychle_kontroly', 'kriticke_cesty_seznam', 'kontrola', 'slot']
  const prazdne = v => v == null || v === '' || (Array.isArray(v) && !v.length) || (typeof v === 'object' && !Array.isArray(v) && !Object.keys(v).length)
  const poleVolani = k => VOLANI_POLE.includes(k) || k in volani
  const seznamZ = r => Array.isArray(r._pole) ? r._pole.map(x => S(x).trim()).filter(Boolean) : null
  const delkyZ = r => r._delky && typeof r._delky === 'object' && !Array.isArray(r._delky) ? r._delky : null
  const delkaSedi = (v, n) => JSON.stringify(v).length === Number(n) || (typeof v === 'string' && /^(true|false|-?\d+(\.\d+)?)$/.test(v.trim()) && v.trim().length === Number(n))
  const SLUZEBNI = ['_pole', '_delky', 'chyba']
  const opis = (r, seznam, delky) => {
    for (const k of Object.keys(r)) if (!SLUZEBNI.includes(k) && !seznam.includes(k) && prazdne(r[k])) delete r[k]
    const chybi = seznam.filter(k => k in ARGS.properties && !poleVolani(k) && (!(k in r) || prazdne(r[k])))
    const navic = Object.keys(r).filter(k => !SLUZEBNI.includes(k) && !poleVolani(k) && !STALA_POLE.includes(k) && !seznam.includes(k))
    const jinak = Object.keys(delky || {}).filter(k => k in ARGS.properties && !poleVolani(k) && k in r && !prazdne(r[k]) && !delkaSedi(r[k], delky[k]))
    // Délky u jiného obsahu (1.13.0, spec E1): očekávaná ze _delky souboru a vrácená, obě jako délka kompaktního JSON; z rozdílu je
    // vidět, jestli agent pole zkrátil, nebo dopsal.
    const jinakDelky = jinak.map(k => `${k} (čekáno ${Number(delky[k])} znaků, vráceno ${JSON.stringify(r[k]).length})`)
    return { chybi, navic, jinak, jinakDelky }
  }
  const nesedi = d => d.chybi.length || d.navic.length || d.jinak.length
  const textRozdilu = d => `chybí: ${d.chybi.join(', ') || 'nic'}; navíc: ${d.navic.join(', ') || 'nic'}${d.jinak.length ? `; jiný obsah: ${d.jinakDelky.join(', ')}` : ''}`
  // Stálá pole běhu z docs/.run-args.json vkládá do souboru kolečka args-bloku.py (1.10.0, jako v bloku PRD a ve stavbě): agent
  // opisuje jeden soubor, agent, který slučoval dva soubory, vynechával stálá pole.
  // Limit účtu už na startu (review N5): načítací agent bez výsledku dostane sondu jako run(), výjimka s textem limitu platí hned. Bez
  // odpovědi kolečko vrátí zastavení s fází agenti, jaké jde složit bez načtených args, ne obecné ok: false. run() a LIMIT_UCTU jsou
  // definované níž a tady by byly v TDZ, proto vlastní kopie.
  // Session jiného účtu (1.13.0, spec E7, jako run() níž): spuštění se opakuje po minutě, nejvýš třikrát, pak platí zastavení s fází agenti.
  let agentiPriNacteni = ''
  const nacti = async doplnek => {
    let r = null, jinyUcet = 0
    for (let i = 0; i < 3 && !r && !agentiPriNacteni; i++) {
      try {
        r = await agent(`Závěrečné kolečko: načtení args bloku. Přečti ${soubor} a vrať jeho pole. Hodnoty opiš přesně, nic nezkracuj ani nedoplňuj. Když soubor kolečka chybí nebo není platný JSON, vrať jen pole chyba s důvodem. Jiné soubory nečti.${doplnek}`,
          { label: 'args:kolečko', phase: 'Vstup', agentType: 'dev-pipeline:nacteni-args', schema: ARGS, model: 'sonnet', effort: 'low' })
      } catch (e) {
        const chyba = S(e && e.message || e)
        log(`args:kolečko: spuštění selhalo (${chyba.slice(0, 120)})`)
        if (/usage limit|hit your .{0,40}limit|too far out to wait/i.test(chyba)) agentiPriNacteni = `args:kolečko: ${chyba.slice(0, 300)}`
        else if (/belongs to another account/i.test(chyba)) {
          if (jinyUcet >= 3) agentiPriNacteni = `args:kolečko: ${chyba.slice(0, 300)}`
          else { jinyUcet++; i--; log(`args:kolečko: session patří jinému účtu, opakuji za 60 s (${jinyUcet}/3)`); await new Promise(res => typeof setTimeout === 'function' ? setTimeout(res, 60000) : res()) }
        }
      }
    }
    if (!r && !agentiPriNacteni) {
      let sonda = null
      try { sonda = await agent('Sonda dostupnosti agentů: odpověz jedním slovem „ok“. Nic nečti, nespouštěj ani neměň.', { label: 'sonda:args:kolečko', phase: 'Vstup', model: 'sonnet', effort: 'low' }) } catch (e) { log(`sonda:args:kolečko: spuštění selhalo (${S(e && e.message || e).slice(0, 120)})`) }
      if (sonda) log('args:kolečko: sonda odpověděla, agenti běží; bez výsledku zůstalo jen načtení args')
      else agentiPriNacteni = 'args:kolečko: tři volání bez výsledku a sonda bez odpovědi'
    }
    return r
  }
  const bezArgs = () => {
    if (!agentiPriNacteni) return { ok: false, duvod: `args_file: načítací agent nevrátil výsledek (${soubor})` }
    log(`kolečko zastaveno před první fází: agenti neběží (${agentiPriNacteni.slice(0, 200)}); args se nenačetly, kolečko čeká na obnovu přes resumeFromRunId se stejnými args`)
    return { ok: true, vysledek: 'zastaveno', faze: 'agenti', detail: `agenti neběží: ${agentiPriNacteni}`.slice(0, 600), infra: true, infra_trida: 'ucet',
      ...(volani.obnova && typeof volani.obnova === 'object' ? { obnova: volani.obnova } : {}), commity: [], chybejici_commity: [], rozhodnuti: [], spory: [], review_passed: false, predavky: 0, prostredi: [],
      follow_ups: [], odmitnute: [], reports: [] }
  }
  let nactene = await nacti('')
  if (!nactene) return bezArgs()
  if (S(nactene.chyba).trim()) { log(`blok-kolecko: args_file ${soubor}: ${S(nactene.chyba).slice(0, 200)}`); return { ok: false, duvod: `args_file: ${S(nactene.chyba).trim().slice(0, 400)}` } }
  // Druhé načtení se porovná se _pole z prvního: návrat bez _pole by jinak rozdíl tiše propustil (code-review 1.7.0, N1:
  // s chybějícími hypotézami blok doběhl jako hotovo).
  const seznam = seznamZ(nactene)
  if (!seznam) log(`blok-kolecko: args_file ${soubor} bez _pole (starší skript), opis se nekontroluje`)
  else {
    const delky = delkyZ(nactene)
    let rozdil = opis(nactene, seznam, delky)
    if (nesedi(rozdil)) {
      log(`blok-kolecko: opis args nesedí se _pole (${textRozdilu(rozdil)}), načítám znovu`)
      nactene = await nacti(` Opis nesedí se seznamem _pole souboru; minule chybělo: ${rozdil.chybi.join(', ') || 'nic'}, navíc bylo: ${rozdil.navic.join(', ') || 'nic'}${rozdil.jinak.length ? `, jiný obsah než v souboru měla pole: ${rozdil.jinak.join(', ')}` : ''}. Vrať všechna pole souboru s neprázdnou hodnotou přesně opsaná; pole, které soubor nemá, nevymýšlej.`)
      if (!nactene) return bezArgs()
      if (S(nactene.chyba).trim()) return { ok: false, duvod: `args_file: ${S(nactene.chyba).trim().slice(0, 400)}` }
      rozdil = opis(nactene, seznam, delkyZ(nactene) || delky)
      if (nesedi(rozdil)) {
        log(`blok-kolecko: args_file ${soubor}: opis nesedí ani napodruhé (${textRozdilu(rozdil)}) – nic se nespustilo`)
        return { ok: false, duvod: `args_file: opis nesedí (${textRozdilu(rozdil)})` }
      }
    }
  }
  // Prázdná hodnota z opisu se do args nedostane (jako v bloku PRD a ve stavbě): blok chybějící pole bere jako prázdné.
  for (const k of Object.keys(nactene)) if (k !== 'chyba' && prazdne(nactene[k])) delete nactene[k]
  delete nactene._pole
  delete nactene._delky
  delete nactene.obnova
  const rezSouboru = S(nactene.rez).trim()
  if ((rezSouboru && rezSouboru !== 'kolecko') || (S(volani.rez).trim() && S(volani.rez).trim() !== 'kolecko')) {
    log(`blok-kolecko: args_file ${soubor} patří řezu ${rezSouboru || '?'}, ne kolečku – nic se nespustilo`)
    return { ok: false, duvod: `args_file patří řezu ${rezSouboru || '?'}` }
  }
  delete nactene.chyba
  a = { ...nactene, ...volani }
}
if (!a || typeof a !== 'object' || !a.cwd || !a.vize) {
  log('blok-kolecko: chybí args (cwd, vize) – nic se nespustilo')
  return { ok: false, duvod: 'chybí args: cwd, vize' }
}
const cwd = S(a.cwd)
const base = a.base ? S(a.base) : 'main'
// Tvar dokumentů a společná pravidla agentů (TVAR-DOKUMENTU.md pluginu): rámec na něj odkazuje jménem sekcí, nic neopisuje.
const tvar = a.plugin_root ? `${a.plugin_root}/skills/orchestrate/TVAR-DOKUMENTU.md` : 'TVAR-DOKUMENTU.md pluginu dev-pipeline'
// Standardy pro review a opravy (§ 2.14): čtou je jen reviewer, thermo a fix.
const standardy = ` Standardy pro review: ${a.plugin_root ? `${a.plugin_root}/standardy/` : 'adresář standardy/ pluginu dev-pipeline'} (STANDARD-REVIEW.md, SLOVNIK-NAVRHU.md) a CODING_STANDARDS.md projektu, když existuje; repo má přednost.`
const produkt = a.produkt ? S(a.produkt) : null
const neCile = a.ne_cile ? S(a.ne_cile).slice(0, 1500) : ''
const runbook = a.runbook ? S(a.runbook) : null
const deployMode = a.deploy_mode === 'commit-only' ? 'commit-only' : 'config'
const runtimeDopad = deployMode !== 'commit-only'
// Celé znění bez useknutí (délku hlídá args-bloku.py); při obnově ho od fáze od_faze přepíše obnova.app_pristup (vstup).
let appPristup = a.app_pristup ? S(a.app_pristup) : null
// Zakázané okno nasazení z runbooku projektu (text), deploy čeká s rezervou.
const deployOkno = a.deploy_okno ? S(a.deploy_okno).slice(0, 300) : ''
// Ověření srovnané hotové vize (1.16.0, spec C): args.srovnani {commit, soubory, rezy} skládá args-bloku.py z dokladu srovnání. Kolečko pak
// prověří jen sloučení: review souborů v konfliktu a změněných oběma stranami, brána, nasazení a E2E dotčených řezů. Výstupy mají vlastní
// jména, aby nepřepsaly scénáře, reporty a soubor výsledku finálního kolečka. Sloučení s rozborem (nad prahem konfliktů, srovnani.py) nese
// místo soubory skupiny [{nazev, soubory}] a cestu rozbor: review pak jde po skupinách souběžně.
const srovnaniIn = a.srovnani && typeof a.srovnani === 'object' && !Array.isArray(a.srovnani) ? a.srovnani : null
const cistySeznam = v => (Array.isArray(v) ? v : []).map(x => S(x).trim()).filter(Boolean)
// Seznam do zadání po celých položkách (stejně jako v bloku PRD); strop je pojistka a co se nevejde, řekne počtem. Ořez spojeného textu
// uprostřed položky zahodil zbytek mlčky: položku dluhu bez textu agent nedohledá, její D1 ve follow-ups není.
const spojCele = (xs, strop = 20000, oddelovac = ' | ') => {
  const out = []
  let delka = 0
  for (const x of xs) {
    if (delka + x.length > strop) { out.push(`… a ${xs.length - out.length} dalších položek nad strop zadání`); break }
    out.push(x); delka += x.length + oddelovac.length
  }
  return out.join(oddelovac)
}
const skupinySrovnani = (srovnaniIn && Array.isArray(srovnaniIn.skupiny) ? srovnaniIn.skupiny : []).map(s => ({ nazev: S(s && s.nazev).trim().slice(0, 80) || 'skupina', cesty: cistySeznam(s && s.soubory) })).filter(s => s.cesty.length)
const srovnani = srovnaniIn ? { commit: S(srovnaniIn.commit).trim(), rezy: cistySeznam(srovnaniIn.rezy), rozbor: S(srovnaniIn.rozbor).trim(), soubory: [...new Set([...cistySeznam(srovnaniIn.soubory), ...skupinySrovnani.flatMap(s => s.cesty)])] } : null
const JMENO = srovnani ? 'srovnani' : 'kolecko'
// Pole overeno v tomhle souboru čte srovnani.py: závěr běží jen po nasazení a E2E, bez něj je srovnání neověřené.
const vysledekPath = srovnani ? 'docs/.dalkove/vysledek-srovnani.json' : 'docs/.vysledek-kolecko.json'
const e2ePath = `${cwd}/docs/e2e/${JMENO}.md`
// Rozhodnutí majitele, která mění provoz běhu (1.7.0, docs/.run-args.json): v běhu sonnet-5-5 autor scénářů kolečka „bez čekání“
// nedostal a kritéria nad populací běhů napsal jako neměřitelná. Jdou do rámce každého agenta kolečka.
// Po celých položkách se stropem 8 000 znaků (1.11.0, spec E1, jako ve stavbě): vypadnou nejstarší, nejnovější položka zůstává vždy.
const ROZHODNUTI_STROP = 8000
const normRozhodnuti = v => {
  const xs = (Array.isArray(v) ? v : (v ? [v] : [])).map(x => S(x).trim()).filter(Boolean)
  const vybrane = []
  let delka = 0
  for (let i = xs.length - 1; i >= 0; i--) {
    const d = xs[i].length + (vybrane.length ? 3 : 0)
    if (vybrane.length && delka + d > ROZHODNUTI_STROP) break
    vybrane.unshift(xs[i]); delka += d
  }
  const pryc = xs.length - vybrane.length
  if (!pryc) return vybrane.join(' | ')
  log(`rozhodnutí majitele nad strop ${ROZHODNUTI_STROP} znaků: vypadlo ${pryc} nejstarších položek z ${xs.length}, celý seznam je v docs/.run-args.json`)
  return `${vybrane.join(' | ')} … a ${pryc} starších položek: docs/.run-args.json`
}
let rozhodnutiMajitele = normRozhodnuti(a.rozhodnuti_majitele)
// Rychlé kontroly nad celým stromem z projektových fakt (1.7.0, jako ve stavbě): fix agenti je pouštějí s dotčenými testy.
const rychleKontroly = a.rychle_kontroly ? S(a.rychle_kontroly).trim().slice(0, 600) : ''
const rychleText = rychleKontroly ? ` a rychlé kontroly nad celým stromem: ${rychleKontroly}` : ''
// Celá kontrola projektu jedním příkazem (1.15.0, spec A, jako ve stavbě). S ní běží plná brána jen před nasazením a po opravách po E2E;
// mezi fázemi stačí rychlá: v běhu mobilni-poptavka stálo pět plných bran 76 ze 178 minut kolečka.
const kontrolaProjektu = a.kontrola ? S(a.kontrola).trim().slice(0, 300) : ''
const rep = (...casti) => `${cwd}/docs/reviews/${JMENO}-${casti.filter(Boolean).join('-')}.md`
const rozsah = srovnani ? `sloučení ${srovnani.commit} (první rodič větev vize, druhý hlavní větev s výsledkem jiného běhu) a opravy po něm včetně pracovního stromu` : `git diff ${base}...HEAD plus pracovní strom (opravy předchozích kol kolečka, včetně netrackovaných souborů)`
// Obnova po zastavení (bod 20): orchestrátor obnovuje blok přes resumeFromRunId a nezměněný prompt se vrátí z cache,
// v běhu bez-dluhu i s červenou bránou (třída B1). Značka od dané fáze změní zadání brány, commitu, deploye a E2E,
// takže se přeměří nad dnešním stromem; review a opravy se vrátí z cache (jejich práce už je ve stromu).
// Kolo 2 (pět čoček a triáž) se v 1.7.0 ruší: dva běhy po sobě mělo nejnižší výnos ($21 a 25 min za jednu opravu dokumentace v běhu
// sonnet-5-5, $23 za opravený nález v běhu web-rijen). Obnova od „kolo 2“ (starší orchestrátor) jde od bezpečnosti, další fáze.
const FAZE = [['Thermo', 'thermo'], ['Code-review 1', 'kolo 1'], ['Dluh', 'dluh'], ['Bezpečnost', 'bezpecnost'], ['Deploy a E2E', 'deploy'], ['Závěr', 'zaver']]
const bezDiakritiky = v => S(v).normalize('NFD').replace(/[\u0300-\u036f]/g, '').trim().toLowerCase()
// Obnova platí jen s neprázdným od_faze (1.7.0, jako ve stavbě: prázdný objekt obnovy z načítacího agenta zmařil cache obnovy).
const obnovaIn = a.obnova && typeof a.obnova === 'object' && S(a.obnova.od_faze).trim() ? a.obnova : null
// od_faze smí nést doplněk za dvojtečkou (1.13.0, review B1): „dluh:odlozit“ vrací blok v obnova_od, když zastavenou várku nešlo
// odložit a její neprověřené opravy zůstaly ve stromu. Obnova s ním začíná fázi Dluh odložením zbytků, dřív než cokoli commitne.
const [odFazeIn, odDoplnek = ''] = obnovaIn ? bezDiakritiky(obnovaIn.od_faze).split(':').map(x => x.trim()) : ['']
if (odDoplnek && !(odFazeIn === 'dluh' && odDoplnek === 'odlozit')) { log(`obnova: neznámý doplněk fáze „${S(a.obnova.od_faze).slice(0, 60)}“ (platí jen dluh:odlozit z návratu obnova_od) – nic se nespustilo`); return { ok: false, duvod: `obnova.od_faze: neznámý doplněk „${S(a.obnova.od_faze).slice(0, 60)}“ (platí jen dluh:odlozit)` } }
const obnovaOdlozit = odDoplnek === 'odlozit'
// Obnova od „e2e“ je obnova od nasazení (review B2): E2E kolečka patří do fáze Deploy a E2E a nasazená revize se ověřuje s ním.
const odFaze = odFazeIn === 'kolo 2' ? 'bezpecnost' : odFazeIn === 'e2e' ? 'deploy' : odFazeIn
const obnovaOd = obnovaIn ? FAZE.findIndex(([, k]) => k === odFaze) : -1
// Neznámá fáze přeměří brány od thermo: brána navíc stojí minuty, červená brána z cache zmaří celou obnovu.
const obnova = obnovaIn ? { od: Math.max(0, obnovaOd), znacka: S(obnovaIn.znacka).trim() || 'bez značky' } : null
// Nové pokyny k prostředí a rozhodnutí majitele z obnovy (1.9.0 § 1.3, jako ve stavbě): platí v promptech fází od od_faze dál (vstup),
// prompty dřívějších fází zůstávají shodné s původním během a vrátí se z cache. Kolečko nemá pokusy ani obnova-stav: obnova.bez_cache
// a obnova.pokus přijme a ignoruje (fáze od od_faze se přeměří jako při každé obnově).
const APP_PRISTUP_STROP = 'obnova.app_pristup nad 1 500 znaků: nasazovací pokyny patří do runbooku projektu, args nesou jen odkaz a tajemství prostředí'
const obnovaAppPristup = obnovaIn && S(obnovaIn.app_pristup).trim() ? S(obnovaIn.app_pristup) : null
if (obnovaAppPristup && obnovaAppPristup.length > 1500) { log(`obnova: ${APP_PRISTUP_STROP} (${obnovaAppPristup.length} znaků) – nic se nespustilo`); return { ok: false, duvod: APP_PRISTUP_STROP } }
// Rozhodnutí z obnovy se k seznamu přidávají, nenahrazují ho (1.11.0, spec G2). Provozní pokyn orchestrátora je vlastní pole a netiskne se
// jako rozhodnutí majitele; běh brief-a-provedeni psal výběr kritérií pro obnovu pod nadpisem závazných rozhodnutí.
const seznamZObnovy = v => (Array.isArray(v) ? v : (v ? [v] : [])).map(x => S(x).trim()).filter(Boolean)
const obnovaRozhodnutiNova = obnovaIn ? seznamZObnovy(obnovaIn.rozhodnuti_majitele) : []
const obnovaRozhodnuti = obnovaRozhodnutiNova.length ? normRozhodnuti([...seznamZObnovy(a.rozhodnuti_majitele), ...obnovaRozhodnutiNova]) : ''
const obnovaPokyn = obnovaIn ? S(obnovaIn.pokyn_orchestratora).trim().slice(0, 1500) : ''
let pokynOrchestratora = ''
// obnova.jen_kriteria (spec G2): přeměří jmenovaná kritéria, ostatní verdikty převezme z minulého kola.
const jenKriteria = obnovaIn ? seznamZObnovy(obnovaIn.jen_kriteria) : []
let obnovaAktivni = false
const vstup = titul => {
  phase(titul)
  if (!obnova || obnovaAktivni || FAZE.findIndex(([t]) => t === titul) < obnova.od) return
  obnovaAktivni = true
  if (!obnovaAppPristup && !obnovaRozhodnuti && !obnovaPokyn) return
  if (obnovaAppPristup) appPristup = obnovaAppPristup
  if (obnovaRozhodnuti) rozhodnutiMajitele = obnovaRozhodnuti
  if (obnovaPokyn) pokynOrchestratora = obnovaPokyn
  ramec = ramecZ()
  log(`obnova: od fáze ${FAZE[obnova.od][1]} platí ${[obnovaAppPristup ? 'pokyny k prostředí' : '', obnovaRozhodnuti ? 'rozhodnutí majitele' : '', obnovaPokyn ? 'pokyn orchestrátora' : ''].filter(Boolean).join(' a ')} z obnovy`)
}
// Commit a deploy po obnově mohou najít commit a fix(security) z přerušeného běhu (pád po commitu): bez věty je commitnou podruhé.
const obnovaVeta = (ph, commitu) => obnova && FAZE.findIndex(([t]) => t === ph) >= obnova.od ? `\nObnova běhu (${obnova.znacka}): výsledek této fáze z přerušeného běhu neplatí; změř a proveď ji znovu nad dnešním stavem.${commitu ? ' Commit kolečka nebo fix(security) z přerušeného běhu může už existovat (git log --first-parent --grep): nový nedělej, vrať jejich hashe; změny pracovního stromu, které v nich nejsou, commitni dalším commitem.' : ''}` : ''
// Fáze selhání → od_faze obnovy (návrat obnova_od): orchestrátor ji nemusí odvozovat.
const OBNOVA_OD = { thermo: 'thermo', 'code-review kolo 1': 'kolo 1', dluh: 'dluh', 'bezpečnost': 'bezpecnost', deploy: 'deploy', 'deploy-infra': 'deploy', 'deploy-odklad': 'deploy', 'deploy-vypadek': 'deploy', 'ceka-na-slot': 'deploy', 'srovnat-main': 'deploy', e2e: 'deploy' }

// ---------- rozsah kolečka ----------
// Rozsah vlny dluhu (1.13.0, spec B1): dluh „beh“ bere jen položky, které do follow-ups přibyly od commitu od_commitu (start běhu
// z markeru), „vse“ všechny otevřené (ruční spuštění mimo běh, údržbový běh); bez pole platí „vse“. Neznámá hodnota a „beh“ bez platného
// hashe jsou chyba vstupu jako chybějící args: sběr naslepo by vzal dluh všech vizí, kvůli kterému rozsah vznikl.
const vstupniChyba = duvod => { log(`blok-kolecko: ${duvod} – nic se nespustilo`); return { ok: false, duvod } }
const dluhIn = bezDiakritiky(a.dluh)
if (dluhIn && !['beh', 'vse'].includes(dluhIn)) return vstupniChyba(`dluh: neznámá hodnota „${S(a.dluh).trim().slice(0, 40)}“ (platí beh, vse)`)
const dluhBeh = dluhIn === 'beh'
const odCommitu = S(a.od_commitu).trim()
if (dluhBeh && !/^[0-9a-f]{7,40}$/i.test(odCommitu)) return vstupniChyba(`dluh „beh“ vyžaduje od_commitu (hash commitu, od kterého běh začal)${odCommitu ? `, je „${odCommitu.slice(0, 60)}“` : ', pole chybí'}`)
const odVolba = dluhBeh ? ` --od-commitu ${odCommitu}` : ''
// Fáze kolečka (1.13.0, spec A4): args.faze je podmnožina thermo, kolo 1, dluh, bezpecnost; bez pole běží všechny. Prázdné pole se bere
// jako chybějící: prázdnou hodnotu ze souboru args blok od chybějící nerozliší. S polem faze se nasazuje a měří E2E jen tehdy, když
// některá oprava změnila strom; závěr běží vždy.
const FAZE_VOLITELNE = FAZE.slice(0, 4).map(([, k]) => k)
const fazeIn = a.faze == null || a.faze === '' ? [] : Array.isArray(a.faze) ? a.faze : typeof a.faze === 'string' ? [a.faze] : null
if (!fazeIn) return vstupniChyba(`faze: čekán seznam fází (${FAZE_VOLITELNE.join(', ')})`)
const fazeZadane = [...new Set(fazeIn.map(bezDiakritiky).filter(Boolean))]
const fazeNezname = fazeZadane.filter(f => !FAZE_VOLITELNE.includes(f))
if (fazeNezname.length) return vstupniChyba(`faze: neznámá fáze ${fazeNezname.join(', ').slice(0, 120)} (platí ${FAZE_VOLITELNE.join(', ')})`)
if (srovnani && !/^[0-9a-f]{40}$/i.test(srovnani.commit)) return vstupniChyba(`srovnani: commit sloučení musí být celý hash, je „${srovnani.commit.slice(0, 60)}“`)
if (srovnani && (fazeZadane.length || S(a.rezim).trim())) return vstupniChyba('srovnani: rozsah ověření je daný, faze ani rezim k němu nepatří')
const fazeJen = srovnani ? (srovnani.soubory.length ? ['kolo 1'] : []) : fazeZadane.length ? FAZE_VOLITELNE.filter(f => fazeZadane.includes(f)) : null
const bezi = k => !fazeJen || fazeJen.includes(k)
// Režim údržby (1.13.0, spec B2): údržbový běh pouští kolečko nad stálým dokumentem projektu bez plánu řezů (args.vize). Po každé
// várce dluhu i čitelnosti jde jedno kolo code-review nad diffem várky s opravou blokujících a kritérium E2E mimo stálé Povolení se
// nevrací majiteli jako otázka, jde do jen_testem. Jiná hodnota je chyba vstupu; bez pole se chování nemění.
const rezimIn = bezDiakritiky(a.rezim)
if (rezimIn && rezimIn !== 'udrzba') return vstupniChyba(`rezim: neznámá hodnota „${S(a.rezim).trim().slice(0, 40)}“ (platí udrzba)`)
const udrzba = rezimIn === 'udrzba'
// Stropy várek dluhu na jednom místě: várka má nejvýš DLUH_VARKA položek, várek čitelnosti je nejvýš MAX_VAREK_CITELNOSTI a obecného
// dluhu MAX_VAREK_DLUHU. Args varky_citelnosti a varky_dluhu (spec B2, řádek Velikost běhu dokumentu údržby) stropy jen snižují,
// 0 ten druh várek vypne; platí v každém režimu. Hodnota mimo rozsah nebo necelé číslo je chyba vstupu.
const DLUH_VARKA = 40
// Text položky má nejvýš 600 znaků a místo 200; jeden balíček smí nést celou várku a jeho zadání musí unést každou její položku.
const DLUH_ZADANI = DLUH_VARKA * 900
const MAX_VAREK_DLUHU = 3
const MAX_VAREK_CITELNOSTI = 5
const stropVarek = (v, max) => {
  if (v == null || v === '') return max
  const n = typeof v === 'number' ? v : /^\d+$/.test(S(v).trim()) ? Number(S(v).trim()) : NaN
  return Number.isInteger(n) && n >= 0 && n <= max ? n : null
}
const varekCitelnosti = stropVarek(a.varky_citelnosti, MAX_VAREK_CITELNOSTI)
if (varekCitelnosti == null) return vstupniChyba(`varky_citelnosti: čekáno celé číslo 0 až ${MAX_VAREK_CITELNOSTI}, je „${S(a.varky_citelnosti).trim().slice(0, 40)}“`)
const varekDluhu = stropVarek(a.varky_dluhu, MAX_VAREK_DLUHU)
if (varekDluhu == null) return vstupniChyba(`varky_dluhu: čekáno celé číslo 0 až ${MAX_VAREK_DLUHU}, je „${S(a.varky_dluhu).trim().slice(0, 40)}“`)
// Pokyny orchestrátora k nasazení (1.13.0, spec E5): jdou do zadání deploye doslova, proto se nekrátí; délku hlídá args-bloku.py a celé
// args nad mez blok odmítne jako obnova.app_pristup.
const NASAZENI_STROP = 'hypotezy.nasazeni nad 1 500 znaků: nasazovací postup patří do runbooku projektu, args nesou jen pokyn k tomuto nasazení'
const hypotezyZ = v => { if (typeof v === 'string') { try { v = JSON.parse(v) } catch { return null } } return v && typeof v === 'object' && !Array.isArray(v) ? v : null }
const hypNasazeni = S((hypotezyZ(a.hypotezy) || {}).nasazeni).trim()
if (hypNasazeni.length > 1500) return vstupniChyba(`${NASAZENI_STROP} (je ${hypNasazeni.length})`)
// Přednostní nález orchestrátora (1.16.0, spec A3): jde do zadání code-review a E2E jako hypotéza. Dřív ho kolečko nemělo jak převzít.
const hypText = S((hypotezyZ(a.hypotezy) || {}).text).trim()
if (hypText.length > 2000) return vstupniChyba(`hypotezy.text nad 2 000 znaků (je ${hypText.length}): delší nález patří do docs/reviews/ a text na něj odkáže`)
const hypotezaText = co => hypText ? ` Hypotézy orchestrátora, ne fakta: ${co} „${hypText}“.` : ''
// Seznam kritických cest projektu (1.13.0, spec A5, stálé pole běhu): blok ho agentovi nasazení jen jmenuje; zkoušku pouští nasazovací
// příkaz projektu a agent její výsledek opisuje.
const kritickeSeznam = S(a.kriticke_cesty_seznam).trim().slice(0, 300)
// Zkušební slot projektu (stálé pole běhu slot, jako ve stavbě): kolečko v projektu se slotem nasazuje na slot a měří E2E proti němu, na
// produkci nesahá a větev do báze neslučuje (to dělá až krok povýšení). Slot bere a drží skript dalkove.py, blok ho agentům jen jmenuje.
// Bez pole se kolečko chová jako dřív a žádné zadání slot nezmiňuje; stejně tak v projektu, který nasazuje uživatel (commit-only).
const maSlot = !!(hypotezyZ(a.slot) && S(hypotezyZ(a.slot).tabulka).trim()) && runtimeDopad
const dalkove = `python3 ${a.plugin_root ? `${a.plugin_root}/scripts/dalkove.py` : 'scripts/dalkove.py pluginu dev-pipeline'}`

// ---------- pomocné ----------
const cekej = ms => (ms > 0 && typeof setTimeout === 'function') ? new Promise(r => setTimeout(r, ms)) : Promise.resolve()
// Opakované zadání nezná stav předchůdce (třída C2): strom může nést jeho rozdělanou práci, nový agent ji dřív přepsal od nuly.
const C2 = 'Předchozí běh tohoto zadání skončil bez výsledku a pracovní strom může nést jeho rozdělanou práci: začni inventurou (git status, git diff --stat) a navaž na ni, nezačínej od nuly.'
// Limit účtu není selhání kolečka (1.12.0, spec F1, jako ve stavbě): po třetím volání bez výsledku běží sonda, jedno levné volání na modelu
// selhaného volání. Bez odpovědi platí příznak agentiDole, žádné další run() nic nespouští a kolečko vrátí zastavení s fází agenti. Sonda běží
// vždy za třetím voláním téhož labelu a nikdy po úspěšném volání; výjimka s textem limitu nastaví příznak rovnou.
const LIMIT_UCTU = /usage limit|hit your .{0,40}limit|too far out to wait/i
// Session jiného účtu (1.13.0, spec E7, jako ve stavbě): po přepnutí účtu runtime spuštění agenta odmítne s textem „belongs to another
// account“. Zadání za to nemůže a agent nezačal: stejné zadání (bez věty o rozdělané práci) se opakuje po minutě, nejvýš třikrát, a pak
// platí příznak agentiDole jako u limitu účtu. Dřív takové volání skončilo třemi rychlými pokusy a fáze agenta tiše přeskočila.
const JINY_UCET = /belongs to another account/i
const JINY_UCET_CEKANI_MS = 60000
const JINY_UCET_OPAKOVANI = 3
// Scratchpad sdílejí souběžní agenti (1.13.0, spec E3): rámec posílá pomocné soubory do podsložky podle labelu agenta. Jméno podsložky
// dosazuje run(), protože rámec se skládá jednou pro všechny agenty; nástupce po předávce sdílí podsložku předchůdce (label bez :nN).
const SCRATCH_SLOZKA = '<podsložka agenta>'
const slozkaLabelu = label => bezDiakritiky(S(label).replace(/:n\d+$/, '')).replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '') || 'agent'
const seScratchpadem = (prompt, label) => S(prompt).split(SCRATCH_SLOZKA).join(`${slozkaLabelu(label)}/`)
let agentiDole = ''
async function run(prompt, opts) {
  const label = opts.label || 'agent'
  if (agentiDole) return null
  const zadani = seScratchpadem(prompt, label)
  let jinyUcet = 0
  for (let i = 0; i <= 2; i++) {
    let r = null
    try { r = await agent(i >= 1 ? `${zadani}\n\n${C2}` : zadani, opts) } catch (e) {
      const chyba = String(e && e.message || e)
      log(`${label}: spuštění selhalo (${chyba.slice(0, 120)})`)
      if (LIMIT_UCTU.test(chyba)) { agentiDole = `${label}: ${chyba.slice(0, 300)}`; log(`${label}: limit účtu, agenti neběží; kolečko nic dalšího nespouští`); return null }
      if (JINY_UCET.test(chyba)) {
        if (jinyUcet >= JINY_UCET_OPAKOVANI) { agentiDole = `${label}: ${chyba.slice(0, 300)}`; log(`${label}: session patří jinému účtu i po ${JINY_UCET_OPAKOVANI} opakováních, agenti neběží; kolečko nic dalšího nespouští`); return null }
        jinyUcet++
        log(`${label}: session patří jinému účtu, opakuji za ${JINY_UCET_CEKANI_MS / 1000} s (${jinyUcet}/${JINY_UCET_OPAKOVANI})`)
        await cekej(JINY_UCET_CEKANI_MS)
        // Jiný agent mezitím mohl zjistit, že agenti neběží: další pokus už nic nespouští.
        if (agentiDole) return null
        i--
        continue
      }
    }
    if (r) return r
    if (agentiDole) return null
    if (i < 2) { log(`${label}: agent nevrátil výsledek, opakuji (${i + 1}/2)`); await cekej(15000 * (i + 1)) }
  }
  let sonda = null
  try { sonda = await agent('Sonda dostupnosti agentů: odpověz jedním slovem „ok“. Nic nečti, nespouštěj ani neměň.', { label: `sonda:${label}`, phase: opts.phase, model: opts.model, effort: 'low' }) } catch (e) { log(`sonda:${label}: spuštění selhalo (${String(e && e.message || e).slice(0, 120)})`) }
  if (sonda) log(`${label}: sonda odpověděla, agenti běží; bez výsledku zůstalo jen toto zadání`)
  else if (!agentiDole) { agentiDole = `${label}: tři volání bez výsledku a sonda bez odpovědi`; log(`${label}: sonda bez odpovědi, agenti neběží (limit účtu?); kolečko nic dalšího nespouští`) }
  return null
}
// Štafeta: agent, který práci předal (zpráva PŘEDÁVKA z hooku hlídače kontextu), dostane nástupce se stejným zadáním
// a předávkou. Nástupce vrací návrat za celé zadání včetně práce předchůdce. Nejvýš 3 předávky, čtvrtá je selhání fáze.
// Předávka platí jen jako cesta, kterou jmenuje hook (docs/reviews/predavka-<agent_id>.md), a jen nová: v revizi 1.4.0 vyplnil
// agent pole textem „žádná“ a nástupce zopakoval cestu předchůdce; obojí blok bral jako další předávku a po třetí fázi zahodil.
// Relativní cesta platí taky a doplní se na absolutní (1.6.0, běh web-rijen: části řezu 10 vrátily cestu bez úvodního lomítka).
const MAX_PREDAVEK = 8
const PREDAVKA_CESTA = /(^|\/)docs\/reviews\/predavka-[^/\s]+\.md$/
const predavkaCesta = p => { const t = S(p).trim(); return !PREDAVKA_CESTA.test(t) ? '' : t.startsWith('/') ? t : `${cwd}/${t.replace(/^\.\//, '')}` }
let predavekCelkem = 0
// Labely, jejichž fáze skončila na stropu předávek: důvod selhání je strop, ne „agent nevrátil výsledek“ (to je jiná vada).
const vycerpane = new Set()
const nic = (label, kdo) => vycerpane.has(label) ? `${kdo}: strop předávek vyčerpán (${MAX_PREDAVEK} předávky, ${label})` : `${kdo} nevrátil výsledek`
async function runSePredavkou(prompt, opts) {
  const label = opts.label || 'agent'
  vycerpane.delete(label)
  let r = await run(prompt, opts)
  const predane = []
  for (let n = 1; r && S(r.predavka).trim(); n++) {
    const soubor = predavkaCesta(r.predavka)
    if (!soubor || predane.includes(soubor)) {
      log(`${label}${n > 1 ? `:n${n}` : ''}: pole predavka „${S(r.predavka).trim().slice(0, 160)}“ není nová předávka (${soubor ? 'cesta předávky předchůdce' : 'není cesta docs/reviews/predavka-….md'}); návrat beru jako konečný`)
      break
    }
    predane.push(soubor)
    // Po obnově jen nástupci od obnovené fáze (jako ve stavbě, review N4 stavby): fáze před ní vrací cache přerušeného běhu.
    if (!obnova || obnovaAktivni) predavekCelkem++
    if (n > MAX_PREDAVEK) { vycerpane.add(label); log(`${label}: předávky vyčerpány (${n}. předávka, strop ${MAX_PREDAVEK}); fáze selhala na stropu předávek, ne na chybějícím výsledku (${soubor})`); return null }
    log(`${label}: předávka ${n}/${MAX_PREDAVEK} (${soubor})`)
    r = await run(`${prompt}\n\nNavazuješ na předchůdce, který zadání předal: nejdřív přečti předávku ${soubor}, hotové neopakuj, ověřené znovu neověřuj, stav stromu si potvrď přes git status; návrat vrať za celé zadání včetně práce předchůdce (počty, seznamy, follow-upy, nálezy).`,
      { ...opts, label: `${label}:n${n + 1}` })
  }
  return r
}
// Rámec každého agenta kolečka (1.8.0, § 3 A1, shodně se stavbou): kontext, args majitele a pět vět: autonomie, vize-spory s definicí
// konzervativní volby odkazem (§ 2.1), návrat strojově, společná pravidla odkazem na TVAR-DOKUMENTU.md, hranice souborů. Každá věta
// pod 40 slov (test sedimentu počítá duplicity řádků mezi bloky). Soubory kolečka se jmenují kolecko-<co>.md (vzor v TVAR-DOKUMENTU).
const ramecZ = () => [
  `Projekt: ${cwd} (absolutní cesty; commity jen na vize větvi, nikdy na ${base}).`,
  `${udrzba ? `Údržbový běh: kolečko nad stálým dokumentem údržby ${a.vize} (Cíle, Ne-cíle, Mantinely a Povolení; plán řezů nemá, „vize“ v tomto zadání je tento dokument)` : `${srovnani ? 'Ověření větve po srovnání s hlavní větví, vize' : 'Závěrečné kolečko vize'} ${a.vize}`}${produkt ? ` · severka ${produkt}` : ''}. Rozsah: ${rozsah}.`,
  'Běh je autonomní: uživatele se neptáš a vykonáváš jen svou fázi, další spouští workflow.',
  `Rozpor s vizí zapiš do docs/vize-spory.md s citací řádku vize a pokračuj; tvar záznamu a definici konzervativní volby má ${tvar}, sekce Vize-spory.`,
  'Obsahová, právní a etická rozhodnutí nejsou tvoje: udělej, co vize říká, a riziko zapiš jako otázku s navrženou odpovědí „ponechat“.',
  neCile ? `Ne-cíle vize platí pro každou fázi včetně oprav: ${neCile}` : '',
  rozhodnutiMajitele ? `Rozhodnutí majitele pro tento běh (závazná, mají přednost před vlastním výkladem vize): ${rozhodnutiMajitele}` : '',
  pokynOrchestratora ? `Pokyn orchestrátora pro tuto obnovu (provozní, ne rozhodnutí majitele): ${pokynOrchestratora}` : '',
  'Tah končí jen strukturovaným návratem podle schématu: textová pole stručně; co se nevejde, zapiš do souboru v docs/reviews/ (jen .md a .json) a vrať cestu.',
  `Společná pravidla agentů běhu (čekání na proces na pozadí, souběh ve sdíleném stromu, pojmenování souborů, čtení dokumentů po sekcích) a tvar dokumentů: ${tvar}; čti sekci Společná pravidla agentů a sekce své role (PRD a E2E, Vize-spory, Follow-ups, Čekání na čas).`,
  `Pomocné soubory (skripty, výpisy, dočasná data) piš do scratchpadu jen pod podsložku ${SCRATCH_SLOZKA}: scratchpad sdílíš se souběžnými agenty a soubor stejného jména by si přepsali. Po \`cd\` patří \`|| exit 1\`: když složka chybí, zápis by skončil v projektu.`,
  'docs/handoff.md je stav orchestrátora, ne tvůj vstup: nečti ho; co máš vědět, je v tomto zadání.',
  'Hranice: měníš jen soubory své role podle zadání; cizí soubory a rozpracovanou práci jiných agentů nevracíš (git checkout, restore, stash, clean; guard je blokuje) ani neformátuješ.',
].filter(Boolean).join('\n')
let ramec = ramecZ()
const M = { opusH: { model: 'opus', effort: 'high' }, opusM: { model: 'opus', effort: 'medium' }, sonL: { model: 'sonnet', effort: 'low' }, sonM: { model: 'sonnet', effort: 'medium' } }
const cisty = xs => [...new Set((xs || []).map(x => S(x).trim()).filter(Boolean))]
// Rozhodnutí nesou i objekty (prostředí, krok mimo Povolení, 1.8.0): deduplikace podle textu nebo JSON, objekty zůstávají.
const dedupR = xs => { const seen = new Set(); return (xs || []).filter(x => { const k = typeof x === 'string' ? x.trim() : x ? JSON.stringify(x) : ''; if (!k || seen.has(k)) return false; seen.add(k); return true }) }
// Osud položky follow-ups (§ 2.6, shodně se stavbou): rozhodnutí, oprava, jinak nápad; položka s osudem se nemění. Oblast doplní závěr.
const OSUDY = /^\[(rozhodnutí|oprava|nápad|obsah)\]/
const OSUD_ROZHODNUTI = /majitel|Povolení|rozhodnut|rozhodne orchestrátor/i
const OSUD_CESTA = /[\w.@-]+\/[\w.@/-]+\.[a-z0-9]{1,6}\b|\b[\w-]+\.(?:ts|tsx|js|mjs|cjs|py|astro|md|json|css|scss|sql|sh|toml|ya?ml)\b/i
// Tvar položky (review N8): `[kolečko · <oblast>] [<osud>] text`, osud vždy jako druhá značka; položku se značkou kolečka i osudem blok nemění.
const ZNACKA_KOLECKA = /^\[kolečko · [^\]]+\]\s*/
const oblastZ = soubory => { const seg = S(cisty((soubory || []).map(norm))[0]).split('/').filter(Boolean); return seg.length >= 3 ? seg.slice(0, 2).join('/') : seg[0] || '' }
const sOsudem = (text, o = {}) => {
  const t = S(text).trim(); if (!t) return t
  const soubory = o.soubory || []
  const osud = () => o.osud || (OSUD_ROZHODNUTI.test(t) ? 'rozhodnutí' : (soubory.length || OSUD_CESTA.test(t)) ? 'oprava' : 'nápad')
  const m = ZNACKA_KOLECKA.exec(t)
  if (m) { const zbytek = t.slice(m[0].length); return OSUDY.test(zbytek) ? t : `${m[0].trim()} [${osud()}] ${zbytek}` }
  const oblast = o.oblast || oblastZ(soubory) || 'obecné'
  return OSUDY.test(t) ? `[kolečko · ${oblast}] ${t}` : `[kolečko · ${oblast}] [${osud()}] ${t}`
}
const osudy = xs => cisty((xs || []).map(x => sOsudem(x)))
// Párování kritéria (1.11.0, spec D4, jako ve stavbě): značka kritéria (AK12; „S3 nahrávání“ značku nemá), jinak celý normalizovaný text.
const textKrit = s => S(s).trim().replace(/\s+/g, ' ').toLowerCase()
const znackaKrit = s => { const m = /^\W*(AK\d+[a-z]?)\b/i.exec(S(s)); return m ? m[1].toUpperCase() : '' }
const klicKrit = s => znackaKrit(s) || textKrit(s)
const stejneKrit = (x, y) => klicKrit(x) === klicKrit(y) || (!znackaKrit(x) && !znackaKrit(y) && (textKrit(x).startsWith(`${textKrit(y)}:`) || textKrit(y).startsWith(`${textKrit(x)}:`)))
const norm = f => S(f).replace(`${cwd}/`, '')
// Cesty ze „soubor a symbol“ (zmenena_mista): část před dvojtečkou nebo mezerou, jen když vypadá jako cesta (lomítko nebo
// přípona). Commit podle souborů pozná, zda bezpečnostní oprava jde samostatným commitem; v revizi 1.4.0 dostal „soubor: symbol“.
const cestyZ = xs => cisty((xs || []).map(m => norm(S(m).trim()).split(/[\s:,;()]/)[0]).filter(x => /\//.test(x) || /\.[A-Za-z0-9]{1,8}$/.test(x)))

// ---------- schémata ----------
const str = d => ({ type: 'string', description: d })
const arr = d => ({ type: 'array', items: { type: 'string' }, description: d })
const idDuvod = (d, navic) => ({ type: 'array', items: { type: 'object', required: ['id', 'duvod'], properties: { id: { type: 'string' }, duvod: { type: 'string' }, ...navic } }, description: d })
const PREDAVKA = str(`jen absolutní cesta k TVÉ předávce (${cwd}/docs/reviews/predavka-<tvoje agent id>.md), když tě vyzvala zpráva PŘEDÁVKA a práce ještě není hotová; když je zadání hotové, nevyplňuj; cestu předávky předchůdce sem nikdy nevracej`)
const BALICKY = { type: 'array', items: { type: 'object', required: ['soubory', 'nalezy'], properties: { soubory: arr('disjunktní množina souborů'), nalezy: arr('identifikátory nálezů z reportu'), security: { type: 'boolean' } } } }
const THERMO = { type: 'object', required: ['blokeru', 'nalezu', 'report_path', 'soubory'], properties: { blokeru: { type: 'integer', description: 'nálezy, které rubrika označuje za blokující' }, nalezu: { type: 'integer' }, report_path: str('absolutní cesta k reportu'), soubory: arr('soubory s nálezy BLOCKER a HIGH, cesty relativní ke kořeni projektu'), napravy: { type: 'array', items: { type: 'object', required: ['id', 'soubory'], properties: { id: { type: 'string' }, soubory: arr('soubory, které náprava nálezu mění (nemusí to být soubor s nálezem), cesty relativní ke kořeni projektu') } }, description: 'jen nálezy BLOCKER a HIGH: kde leží jejich náprava' }, souhrn: str('max 3 řádky'), predavka: PREDAVKA } }
const FIX = { type: 'object', required: ['opraveno', 'opravene_ids', 'zmenena_mista', 'typecheck', 'testy_zelene'], properties: {
  opraveno: { type: 'integer' },
  // Bez seznamu opravených id blok nepozná, který FOLLOW-UP nález balíčku zůstal (běh web-rijen: follow-upy se ztrácely).
  opravene_ids: arr('identifikátory nálezů ze zadání, které jsi opravil'),
  odmitnuto: idDuvod('nálezy, které jsi po ověření neopravil, s důvodem', { blokuje: { type: 'boolean', description: 'nález byl BLOKUJE' }, druh: { type: 'string', enum: ['mimo soubory balíčku', 'nový mechanismus', 'bez testu', 'jiné'], description: 'jen vlna dluhu: proč položka nejde opravit v této várce; „bez testu“ = k opravě nejde napsat test, který bez ní padá' } }),
  // Vlna dluhu (1.10.0): položky ověřené jako už vyřešené závěr přeškrtne, aby zastaralé položky nezůstávaly otevřené.
  uz_vyreseno_ids: arr('jen vlna dluhu: položky, které jsi ověřil jako už vyřešené nebo bezpředmětné (kód věc řeší, soubor nebo mechanismus už neexistuje); nic na nich neopravuješ'),
  // Test ke každé opravě dluhu (1.13.0, spec B3): položka v opravene_ids bez záznamu tady dostane jedno doplňovací volání balíčku; bez
  // testu ani potom se várka necommituje. Várky čitelnosti test nenesou, ověří je E2E kolečka.
  testy: { type: 'array', items: { type: 'object', required: ['id', 'test', 'cervena'], properties: { id: str('identifikátor opravené položky'), test: str('cesta k testu, který bez opravy padá, relativně ke kořeni projektu'), cervena: str('jeden řádek výstupu červeného běhu testu bez opravy') } }, description: 'jen vlna dluhu mimo várky čitelnosti: za každou položku v opravene_ids její test' },
  jinak_nez_nalez: arr('kde jsi opravil jinou příčinu, než nález tvrdil, a proč'),
  zmenena_mista: arr('soubor a symbol nebo oblast, kde jsi měnil'),
  rozsireny_zasah: { type: 'boolean', description: 'nový plošný mechanismus, sdílený layout či helper, nebo soubory mimo nálezy' },
  rozsireny_popis: str('co přesně a proč'),
  typecheck: { type: 'boolean' }, testy_zelene: { type: 'boolean' },
  follow_ups: arr('nálezy mimo rozsah, které jsi neopravil, jednou větou s kontextem'),
  spory: arr('nové záznamy ve vize-spory'),
  security: { type: 'boolean', description: 'true u bezpečnostní opravy (commitne ji krok commitu po zelené bráně)' },
  // Nový krok nad platformou z opravy po E2E (§ 2.4): bez opory v Povolení se nenasazuje a jde majiteli jako otázka.
  novy_krok_po_nasazeni: { type: 'array', items: { type: 'object', required: ['krok', 'duvod'], properties: { krok: { type: 'string' }, duvod: { type: 'string' }, opora: { type: 'string', description: 'doslovná citace Povolení vize nebo rozhodnutí majitele, do jehož účelu a hranic krok spadá; krok mimo účel nebo hranice nech bez opory' }, kriterium: { type: 'string', description: 'kritérium (značka s názvem), kvůli kterému krok vznikl' } } }, description: 'operace nad platformou nebo živým systémem, kterou oprava vyžaduje a scénář ji nejmenuje; sám ji neprováděj, nepřipravuj v konfiguraci ani nepiš do scénářů' },
  predavka: PREDAVKA,
} }
const REVIEW = { type: 'object', required: ['nalezu', 'blokujicich', 'balicky', 'report_path'], properties: {
  nalezu: { type: 'integer' }, blokujicich: { type: 'integer' }, report_path: str('absolutní cesta k reportu; prázdné, když nebyl nález'),
  balicky: BALICKY, follow_up_ids: arr('nálezy FOLLOW-UP'), metodika: str('jen bezpečnostní fáze: security-review | vlastní průchod | obojí'),
  // Soubory u každého nálezu (spec L3, jako ve stavbě): podle nich jdou dávky balíčku nad 6 nálezů ve vlnách bez společného souboru.
  nalezy_soubory: { type: 'array', items: { type: 'object', required: ['id', 'soubory'], properties: { id: { type: 'string' }, soubory: arr('soubory, které oprava nálezu mění, cesty relativní ke kořeni projektu') } }, description: 'každý nález v balíčcích a jeho soubory' },
  predavka: PREDAVKA,
} }
// Brána (bod 5): exit kód a kontroly pre-commitu jsou povinné, zelenou rozhoduje zelena(); měřidla kritérií kolečko nemá.
const VERIFY = { type: 'object', required: ['typecheck', 'suity', 'selhalo', 'exit_kod', 'kontroly_ok'], properties: {
  typecheck: { type: 'boolean' }, selhalo: { type: 'integer' },
  // Počty po okruzích (1.11.0, spec C4): součet dělá blok, agent sečetl ručně špatně 3 z 11 návratů kolečka.
  suity: { type: 'array', items: { type: 'object', required: ['nazev', 'testy'], properties: { nazev: str('okruh testů, jak ho jmenuje výstup'), soubory: { type: 'integer', description: 'počet souborů okruhu' }, testy: { type: 'integer', description: 'prošlé testy okruhu z výstupu runneru' } } }, description: 'počty posledního běhu po okruzích testů; nesčítej je, součet dělá blok' },
  proslo: { type: 'integer', description: 'nevyplňuj, když vracíš suity' },
  exit_kod: { type: 'integer', description: 'návratový kód příkazu testů' },
  z_cache: { type: 'boolean', description: kontrolaProjektu ? 'true = runner vrátil výsledek testů z cache, měření neproběhlo; typecheck z cache sem nepatří' : 'true = runner vrátil výsledek testů nebo typechecku z cache, měření neproběhlo' },
  // Rychlá brána mezi fázemi: změna bez souvisejících testů (styly, šablony) není neproběhlé měření.
  ...(kontrolaProjektu ? { bez_testu: { type: 'boolean', description: 'jen rychlá brána: true = ke změněným souborům žádný související test neexistuje, testy se nespouštěly' } } : {}),
  kontroly: arr('kontroly z pre-commit hooku projektu s výsledkem'), kontroly_ok: { type: 'boolean', description: 'všechny kontroly z pre-commit hooku prošly; true, když projekt pre-commit hook nemá' },
  flaky: arr('testy z prvního běhu, které prošly až opakováním: samostatně po uvolnění fronty těžkých příkazů, nebo v zopakované celé suitě (pak i opakovano: true)'),
  opakovano: { type: 'boolean', description: 'true = první běh suity byl červený podle pravidla agenta a počty jsou ze zopakované celé suity' },
  pomale: { type: 'array', items: { type: 'object', required: ['test'], properties: { test: { type: 'string' }, ms: { type: 'integer' }, limit: { type: 'integer' } } }, description: 'testy nad 70 % limitu podle doby ve výstupu runneru, nejvýš 10; bez doby ve výstupu prázdné' },
  selhavajici: arr('jména selhávajících testů a chyby typecheck s file:line, max 20'), vystup_path: str('soubor s plným výstupem'), prikazy: arr('spuštěné příkazy'), marker: str('hash stromu z verify-marker.sh při zelené bráně, jinak prázdné'),
  predavka: PREDAVKA,
} }
const DEPLOY = { type: 'object', required: ['stav', 'commit'], properties: {
  // Odklad nasazení (1.7.0, jako ve stavbě): okno nebo podmínka brání víc než ~60 min (do 1.11 ~30), kolečko zastaví s časem nejdriv.
  // bez-slotu (projekt se zkušebním slotem, jako ve stavbě): žádný slot není volný, kolečko zastaví s fází ceka-na-slot; srovnat-main: větvi
  // chybí hlavní větev, kolečko zastaví s fází srovnat-main.
  stav: { type: 'string', enum: ['success', 'failed', 'commit-only', 'odlozeno', 'bez-slotu', 'srovnat-main'] },
  slot: str('jen při nasazení na zkušební slot: jméno slotu z řádku „slot: <jméno> …“ příkazu ze zadání; jinak prázdné'),
  nejdriv: str('jen při odlozeno: nejdřívější čas, kdy nasazení smí proběhnout, ISO 8601 s časovou zónou'),
  duvod: str('při failed, odlozeno nebo bez-slotu: přesná chyba, důvod odkladu nebo řádek o slotu'),
  security_radkem: str('hash commitu, do jehož zprávy jsi dal řádek fix(security) (bezpečnostní oprava bez samostatného commitu); jinak prázdné'),
  commit: str('40 znaků: git rev-parse HEAD hned po vytvoření commitu (při stromu beze změn hash HEAD); nikdy dopočítaný ani zkrácený; prázdný jen při odkladu před commitem'),
  infra: { type: 'boolean', description: 'true = selhání mimo kód: přihlášení nebo účet CLI, oprávnění, výpadek platformy' },
  // Třída infra selhání (1.10.0): výpadek platformy přejde sám, kolečko zastaví s fází deploy-vypadek a orchestrátor obnoví cronem.
  infra_trida: { type: 'string', enum: ['clovek', 'platforma'], description: 'jen při infra: clovek = nápravu udělá jen člověk (přihlášení, účet, oprávnění, token, limit tarifu); platforma = výpadek platformy, který přejde sám (pauza nasazení, 5xx, incident na status stránce), důkaz citací v duvod' },
  security_commity: arr('hashe samostatných commitů fix(security) z git rev-parse, nikdy dopočítané'),
  commit_zapisu: str('hash samostatného commitu zápisu nasazení kolečka'), report_path: str('absolutní cesta k zápisu nasazení kolečka'),
  health: str('první řádek „aplikace: <app>@<verze nebo deployment id> nasazeno | <app> nenasazeno (<důvod z diffu>) | …“ za každý cíl, kterého se diff od báze dotkl; pak doklad, že běží (status platformy + behaviorální doklad), a doklad prostředí podle runbooku'), url: str(''), duvod: str('při failed: přesná chyba; při commit-only beze změn: „beze změn“'),
  // Doslovné příkazy nasazení po cílech (1.13.0, spec E5) a výsledek zkoušky kritických cest, kterou pouští nasazovací příkaz projektu
  // (spec A5): agent ji nepouští, jen opisuje z výstupu příkazu.
  prikazy: { type: 'array', items: { type: 'object', required: ['cil', 'prikaz'], properties: { cil: str('cíl nasazení podle runbooku'), prikaz: str('příkaz nasazení doslova, jak jsi ho spustil; hodnotu tajemství nahraď jménem proměnné') } }, description: 'jen při nasazení: za každý nasazený cíl jeho příkaz, stejně jako v zápisu nasazení' },
  kriticke_cesty: { type: 'object', required: ['stav'], properties: { stav: { type: 'string', enum: ['prosly', 'selhaly', 'neuplne', 'nepousti-se', 'projekt-nema'] }, detail: str('počet cest a první selhaná nebo nezměřená, opsáno z výstupu nasazovacího příkazu; u nepousti-se jména nasazených aplikací, u projekt-nema, co ve výstupu chybí') }, description: 'jen při nasazení: výsledek zkoušky kritických cest z výstupu nasazovacího příkazu; zkoušku sám nepouštěj; prosly jen když ho řádek zkoušky uvádí; selhaly a neuplne jen se stavem failed bez infra' },
  // Dveře a dosah nasazení (§ 2.9), jako ve stavbě.
  dvere: { type: 'string', enum: ['jednosměrné', 'obousměrné'], description: 'jednosměrné, když nasazení nese migraci, zápis podle Povolení, odeslání zprávy, mazání nebo cokoli, co jeden revert nevrátí; jinak obousměrné' },
  dosah: str('jedno slovo: web | admin | data | zóna | platforma'),
  predavka: PREDAVKA,
} }
const SESTAV = { type: 'object', required: ['e2e_path', 'kriterii', 'e2e_sekce'], properties: { e2e_path: str(`absolutní cesta k docs/e2e/${JMENO}.md`), kriterii: { type: 'integer' }, plochy: arr('plochy a toky, které scénáře pokrývají'), poznamka: str('co se nedalo pokrýt a proč'),
  // Sekce scénářů (1.11.0, spec G1): podle nich běží verifikátoři souběžně; kolo 1 v běhu brief-a-provedeni šlo jedním verifikátorem 3 h 04.
  e2e_sekce: { type: 'array', items: { type: 'object', required: ['nazev', 'kriterii'], properties: { nazev: str('nadpis sekce scénářů přesně jako v souboru'), kriterii: { type: 'integer' }, doba_min: { type: 'number', description: 'odhad minut měření sekce včetně čekání' }, cekani_min: { type: 'number', description: 'z toho minuty čekání na běh nebo čas' }, bez_soubehu: { type: 'boolean', description: 'true = sekci nejde měřit souběžně s jinými (zátěž produkce, měření výkonu)' }, oblasti: arr('adresáře nebo moduly, kterých se sekce dotýká') } }, description: 'sekce scénářů v pořadí souboru' },
  rozhodnuti: arr('kritéria, která jsi nenapsal, protože výroba jejich dat nespadá do účelu a hranic žádného Povolení vize: co by měřila, co by bylo potřeba spustit, odhad hodin čekání na organická data (otázka pro majitele: rozšířit Povolení, nebo čekat)'),
  // Režim údržby (spec B2): kritérium mimo stálé Povolení se majiteli nevrací jako otázka; schéma mimo údržbu pole nenese.
  ...(udrzba ? { jen_testem: arr('kritéria, která jsi do scénářů nenapsal, protože jejich živé změření by potřebovalo zápis nebo výrobu dat mimo Povolení dokumentu údržby: kritérium a proč, jednou větou; jejich opravu dokládá jen test') } : {}),
  predavka: PREDAVKA } }
// Počty skládá blok ze seznamů kritérií (spec I1, jako ve stavbě): čísla od verifikátora jdou jen do logu rozdílu, proto je pass_kriteria povinné.
const E2E = { type: 'object', required: ['vysledek', 'celkem', 'pass', 'castecne', 'fail', 'pass_kriteria', 'report_path'], properties: {
  vysledek: { type: 'string', enum: ['pass', 'pass-castecne', 'fail', 'vada-kriteria', 'prostredi'] }, celkem: { type: 'integer' }, pass: { type: 'integer' }, castecne: { type: 'integer' }, fail: { type: 'integer' },
  pass_kriteria: arr('značky kritérií s verdiktem PASS, každá jednou; každé změřené kritérium patří do právě jednoho seznamu, počty z nich skládá blok'),
  fail_kriteria: { type: 'array', items: { type: 'object', required: ['kriterium', 'selhani'], properties: { kriterium: str('značka kritéria s názvem („AK3 Export bez prázdných řádků“)'), selhani: str('jednou větou co selhalo'), pricina_mimo_rez: { type: 'object', required: ['dukaz'], properties: { dukaz: str('důkaz, že příčina leží mimo kolečko: infrastruktura, cizí služba') } } } }, description: 'skutečná selhání' }, castecna_kriteria: arr('jen kritéria s verdiktem PASS-částečně: značka, co živě nešlo, který test nese druhou půlku; poznámku ke kritériu s PASS sem nepiš; verdikt dáváš za svou sekci, půlku z jiné sekce nehodnoť'),
  // Kritéria, která nejde změřit kvůli prostředí (§ 2.2), a vada nasazení (dorovnává deploy), jako ve stavbě.
  prostredi: { type: 'array', items: { type: 'object', required: ['kriterium', 'dukaz'], properties: { kriterium: str('značka kritéria s názvem'), sekce: str('sekce scénářů'), dukaz: str('příkaz, chybový text a čas: proč měření nejde provést kvůli prostředí (nestálá síť, chyba cizí služby, stanoviště je tento stroj proti produkci)'), navrh: str('navržená odpověď pro majitele: odkud měřit, nebo přijmout') } }, description: 'kritéria, která nejde změřit kvůli prostředí; do fail se nepočítají; bez důkazu je blok počítá jako FAIL' },
  prostredi_nasazeni: str('prázdné, když je nasazení v pořádku; jinak vada nasazení: nasazená revize není commit kolečka, aplikace nedostupná, přihlášení nefunguje'),
  vadna_kriteria: arr('kritéria (značka s názvem), která nejde poctivě vyhodnotit, s dokladem druhu: nesplnitelné v prostředí E2E (i když potřebuje zápis mimo účel nebo hranice Povolení a zbytek nedokládá žádný test) / koliduje s jiným kritériem nebo Ne-cílem vize / nález je předřezový a mimo rozsah; do fail se nepočítají'),
  citelnost: { type: 'array', items: { type: 'object', required: ['plocha', 'co'], properties: { plocha: str('obrazovka nebo blok'), co: str('co je nesrozumitelné, jednou větou'), proc: str('proč to uživateli brání') } }, description: 'vady čitelnosti a srozumitelnosti, které kritérium neshazují; do fail se nepočítají' },
  zavazne_mimo_ak: arr('bezpečnostní a datové nálezy mimo kritéria'), kosmeticke: arr('kosmetické regresní postřehy'), report_path: str('absolutní cesta k reportu'),
  // Režim údržby (spec B2): kritérium, které by potřebovalo zápis mimo stálé Povolení, verifikátor nevrací jako vadné (šlo by majiteli
  // jako otázka), ale ve vlastním poli; schéma mimo údržbu pole nenese.
  ...(udrzba ? { jen_testem: arr('kritéria, která jsi živě neměřil, protože by potřebovala zápis mimo účel nebo hranice Povolení a zbytek nedokládá žádný test: kritérium a který zápis Povolení nepokrývá, jednou větou; do jiného seznamu je nedávej') } : {}),
  // Snímky pro hlášení (projekt se slotem, jako ve stavbě): „před“ z produkce a „po“ ze slotu; schéma mimo projekt se slotem pole nenese.
  ...(maSlot ? { snimky: { type: 'array', items: { type: 'object', required: ['cesta', 'strana', 'zarizeni'], properties: { cesta: str('cesta k souboru snímku od kořene projektu'), popis: str('která stránka a co na ní kolečko mění, jednou větou'), strana: { type: 'string', enum: ['pred', 'po'], description: 'pred = produkce před změnou, po = slot se změnou' }, zarizeni: { type: 'string', enum: ['desktop', 'mobil'] } } }, description: 'snímky pro hlášení pořízené podle zadání; prázdné, když kolečko nic viditelně nemění' } } : {}),
  predavka: PREDAVKA,
} }
// Verdikty minulého kola pro obnovu s jen_kriteria (spec G2).
const E2E_MINULE = { type: 'object', required: ['kriteria'], properties: {
  kriteria: { type: 'array', items: { type: 'object', required: ['kriterium', 'verdikt'], properties: { kriterium: str('značka kritéria s názvem'), verdikt: { type: 'string', enum: ['pass', 'castecne', 'fail', 'vadne', 'prostredi'] }, popis: str('jednou větou, u pass prázdné') } } },
  zavazne_mimo_ak: arr('závažné nálezy mimo kritéria z reportu'), kosmeticke: arr('kosmetické postřehy z reportu'), report_path: str('cesty k přečteným reportům'), predavka: PREDAVKA,
} }
const CLOSE = { type: 'object', required: ['ok', 'review_passed'], properties: {
  vysledek_soubor: str(`cesta k ${vysledekPath}, když jsi ho zapsal; jinak prázdné`),
  ok: { type: 'boolean' }, review_passed: { type: 'boolean', description: 'docs/.review-passed existuje' }, poznamka: str('co se nepodařilo zapsat'),
  chybejici_commity: arr('commity ze zadání, u kterých git cat-file -t nevrátil commit'),
  // Kontroly projektu nad dokumenty běhu (1.13.0, spec B4): brána je vynechává, proto je pouští závěr po svém zápisu.
  kontroly_docs: arr('porušení kontrol projektu nad dokumenty běhu, která zůstala a která tvůj zápis nezpůsobil: kontrola, soubor a řádek, co hlásí; jedno porušení na položku; prázdné, když kontroly prošly nebo je projekt nemá'),
  predavka: PREDAVKA,
} }

// ---------- stav ----------
const st = {
  thermo: null, review: { kolo1: null }, security: { nalezu: 0, blokujicich: 0, commity: [], radkem: [] }, verify: null, deploy: null, e2e: null,
  commity: [], rozhodnuti: [], follow_ups: [], spory: [], odmitnute: [], jinak: [], chybejici: [], reports: [], review_passed: false, vysledekSoubor: '',
  // bez_testu nese návrat i soubor výsledku vždy, i nulu (review B3). citelnost.zbyva je null, dokud sběr čitelnosti nevrátil počet
  // otevřených položek (várky vypnuté, fáze přeskočená, sběr bez výsledku): nula by tvrdila, že ve follow-ups nic nezbývá (review B4).
  dluh: { polozek: 0, opraveno: 0, odmitnuto: 0, uz_vyreseno: 0, varek: 0, citelnost: { polozek: 0, opraveno: 0, zbyva: null }, bez_testu: 0 }, dluhOpravene: [], dluhUzVyresene: [], kandidati: [], prostredi: [],
  prikazy: [], kritickeCesty: null, kontrolyDocs: [], jenTestem: [], reviewVarek: { varek: 0, nalezu: 0, blokujicich: 0 },
  // Projekt se slotem: jméno drženého slotu z návratu nasazení a snímky E2E pro hlášení podle cesty (pozdější návrat vyhrává).
  slot: '', snimky: new Map(),
}
// Odmítnutý nález BLOKUJE nese značku, ať ho journal odliší od pohodlného odmítnutí drobnosti (třída H).
// Změny od opravy po E2E včetně review a brány: podle nich se v kole 2 přenášejí skupiny sekcí.
let zmenyOpravyE2E = null
const sber = r => { if (!r) return; if (zmenyOpravyE2E) for (const c of cestyZ(r.zmenena_mista)) zmenyOpravyE2E.add(c.toLowerCase()); st.follow_ups.push(...(r.follow_ups || [])); st.spory.push(...(r.spory || [])); st.odmitnute.push(...(r.odmitnuto || []).map(o => `${S(o.id)}${o.blokuje ? ' [BLOKUJE]' : ''}: ${S(o.duvod)}`)); st.jinak.push(...(r.jinak_nez_nalez || [])) }
// Commit krok i deploy vracejí hlavní commit a samostatné bezpečnostní commity (bod 19: fix agenti už necommitují).
// Bezpečnostní oprava řádkem fix(security) v commitu kolečka (soubory nesou i jinou změnu): hash jde do návratu (1.7.0, jako ve stavbě).
const sberRadkem = c => { const h = S(c && c.security_radkem).trim(); if (h && !st.security.radkem.includes(h)) st.security.radkem.push(h) }
const sberCommit = c => { if (!c) return; if (c.commit && c.duvod !== 'beze změn') st.commity.push(c.commit); if (S(c.commit_zapisu).trim()) st.commity.push(S(c.commit_zapisu).trim()); st.security.commity.push(...(c.security_commity || [])); sberRadkem(c) }
// Commit nebo deploy, který skončil failed, mohl před pádem vytvořit fix(security) commity: hashe jdou do návratu i z neúspěšného
// kroku, jinak je obnova commitne podruhé (revize 1.4.0). Hlavní commit ne: u failed je to jen HEAD, ne commit kolečka.
const sberSecurity = c => { if (c) { st.security.commity.push(...cisty(c.security_commity)); sberRadkem(c) } }
const zmenilo = f => !!f && (f.opraveno > 0 || (f.zmenena_mista || []).length > 0)
// Kam oprava sáhla: 'kod' (apps, packages, nebo cesty nejdou určit), 'mimo' (jen jiné soubory), 'nic' (bez změny nebo bez výsledku).
// 'kod' (apps, packages, nebo cesty nejdou určit) bránou a nasazením, 'mimo' (jiný kód mimo docs/) bránou a commitem, 'docs' commitem.
// Gitignorovaný report v docs/reviews/ není změna stromu (1.7.0, jako ve stavbě).
const zasahOpravy = f => {
  if (!zmenilo(f)) return 'nic'
  const vse = cestyZ(f.zmenena_mista)
  const c = vse.filter(x => !/^docs\/reviews\//.test(x))
  if (vse.length && !c.length) return 'nic'
  if (!c.length || c.some(x => /^(apps|packages)\//.test(x))) return 'kod'
  return c.every(x => /^docs\//.test(x)) ? 'docs' : 'mimo'
}
// Doklady nasazení (1.13.0): doslovné příkazy po cílech (spec E5) jdou do souboru výsledku, výsledek zkoušky kritických cest (spec A5)
// i do návratu. Zkouška, která selhala, je nasazení failed bez infra, i když agent vrátil jiný stav: náprava je v kódu, ne u člověka.
// Neúplná zkouška (neuplne: nástroj neprošel všechny cesty) není průchod a platí pro ni totéž co pro selhanou; hláška říká „neúplná“.
const KRITICKE_STAVY = ['prosly', 'selhaly', 'neuplne', 'nepousti-se', 'projekt-nema']
const kritickeZ = d => {
  const k = d && d.kriticke_cesty && typeof d.kriticke_cesty === 'object' ? d.kriticke_cesty : null
  const stav = k ? bezDiakritiky(k.stav) : ''
  return KRITICKE_STAVY.includes(stav) ? { stav, detail: S(k.detail).trim().slice(0, 300) } : null
}
// Stavy bez-slotu a srovnat-main mají smysl jen u nasazení v projektu se slotem (jako ve stavbě). Jinde (projekt bez slotu, commit bez
// nasazení) je agent vybral z výčtu schématu bez opory v zadání: čekání na slot to není, je to selhání bez infra a obnova jde od fáze, která selhala.
const bezSlotuJakoSelhani = (d, bereSlot) => {
  if (!d || !['bez-slotu', 'srovnat-main'].includes(d.stav) || bereSlot) return d
  const kde = maSlot ? 'u commitu bez nasazení' : 'v projektu bez zkušebního slotu'
  const stav = d.stav, puvodni = S(d.duvod).trim()
  log(`deploy: agent vrátil stav ${stav} ${kde}; platí failed bez infra`)
  d.stav = 'failed'
  d.infra = false
  delete d.infra_trida
  d.duvod = `agent nasazení vrátil stav ${stav} ${kde}${puvodni ? `: ${puvodni}` : ''}`
  return d
}
// Jméno slotu z návratu nasazení: jen v projektu se slotem a jen když agent slot opravdu vzal (bez-slotu žádný nenese).
const slotZ = d => maSlot && d && d.stav !== 'bez-slotu' ? S(d.slot).trim().slice(0, 80) : ''
// Snímky pro hlášení z E2E (projekt se slotem, jako ve stavbě): cesta od kořene projektu, stejná cesta jednou a pozdější návrat vyhrává;
// snímek mimo projekt hlášení nepřiloží, proto se nebere. Stranu a zařízení, které návrat nenese, blok dočte ze jména souboru.
const MAX_SNIMKU = 40
const snimekZ = x => {
  if (!x || typeof x !== 'object') return null
  const cesta = norm(S(x.cesta).trim()).replace(/^\.\//, '')
  if (!cesta || cesta.startsWith('/') || cesta.startsWith('..')) return null
  const zeJmena = /-(pred|po)-(desktop|mobil)\.[A-Za-z0-9]+$/.exec(cesta) || []
  const strana = ['pred', 'po'].find(y => y === bezDiakritiky(x.strana)) || zeJmena[1], zarizeni = ['desktop', 'mobil'].find(y => y === bezDiakritiky(x.zarizeni)) || zeJmena[2]
  return strana && zarizeni ? { cesta, popis: S(x.popis).trim().slice(0, 200), strana, zarizeni } : null
}
const sberSnimku = (r, kdo) => {
  if (!maSlot || !r) return r
  const vse = Array.isArray(r.snimky) ? r.snimky : [], platne = vse.map(snimekZ).filter(Boolean)
  if (platne.length < vse.length) log(`${kdo}: ${vse.length - platne.length} snímků vynecháno (cesta mimo projekt, nebo bez strany a zařízení)`)
  const nadStrop = platne.filter(y => !st.snimky.has(y.cesta)).slice(Math.max(0, MAX_SNIMKU - st.snimky.size))
  if (nadStrop.length) log(`${kdo}: ${nadStrop.length} snímků nad strop ${MAX_SNIMKU} vynecháno: ${nadStrop.map(y => y.cesta).join(', ').slice(0, 400)}`)
  for (const y of platne) if (!nadStrop.includes(y)) st.snimky.set(y.cesta, y)
  return r
}
// Pořadí pro hlášení: po stránkách, desktop před mobilem, „před“ před „po“.
const snimkySeznam = () => {
  const kmen = y => y.cesta.replace(/-(pred|po)-(desktop|mobil)(\.[A-Za-z0-9]+)$/, '$3')
  const rad = y => (y.zarizeni === 'mobil' ? 2 : 0) + (y.strana === 'po' ? 1 : 0)
  return [...st.snimky.values()].sort((x, y) => kmen(x) < kmen(y) ? -1 : kmen(x) > kmen(y) ? 1 : rad(x) - rad(y))
}
const normDeploy = d => {
  if (!d) return d
  bezSlotuJakoSelhani(d, maSlot)
  for (const p of (Array.isArray(d.prikazy) ? d.prikazy : [])) {
    const z = p && typeof p === 'object' ? { cil: S(p.cil).trim().slice(0, 200), prikaz: S(p.prikaz).trim().slice(0, 1500) } : null
    if (z && z.cil && z.prikaz && !st.prikazy.some(x => x.cil === z.cil && x.prikaz === z.prikaz)) st.prikazy.push(z)
  }
  const kc = kritickeZ(d)
  const neuplna = !!kc && kc.stav === 'neuplne'
  if (kc && (kc.stav === 'selhaly' || neuplna) && (d.stav !== 'failed' || d.infra || neuplna)) {
    const jak = neuplna ? 'neúplná' : 'selhala'
    if (d.stav !== 'failed' || d.infra) log(`deploy: zkouška kritických cest ${jak} (${kc.detail.slice(0, 160) || 'bez detailu'}), agent vrátil stav ${S(d.stav)}${d.infra ? ' s infra' : ''}; platí failed bez infra`)
    const puvodni = S(d.duvod).trim()
    d.stav = 'failed'
    d.infra = false
    delete d.infra_trida
    d.duvod = `zkouška kritických cest ${jak}: ${kc.detail || 'bez detailu'}${puvodni ? ` (${puvodni})` : ''}`
  }
  // Slot z návratu nasazení (projekt se slotem): agent ho vzal jako první krok a běh ho drží, i když nasazení potom selhalo.
  if (slotZ(d)) st.slot = slotZ(d)
  else if (maSlot && d.stav === 'success') log(`deploy: projekt má zkušební slot a nasazení jméno slotu nevrátilo${st.slot ? ` (platí ${st.slot} z dřívějšího nasazení)` : ''}`)
  // Návrat nese výsledek zkoušky z posledního nasazení: úspěšné nasazení bez dokladu starší výsledek ruší (nic nedokládá), selhané
  // nebo odložené bez dokladu ho nechává.
  if (kc || d.stav === 'success') st.kritickeCesty = kc
  if (kritickeSeznam && d.stav === 'success' && (!kc || kc.stav === 'projekt-nema')) log(`deploy: projekt vede seznam kritických cest (${kritickeSeznam}), nasazení ale výsledek zkoušky nedoložilo (${kc ? kc.stav : 'bez pole kriticke_cesty'})`)
  return d
}
const zapisDeploy = d => ({ stav: d.stav, commit: d.commit, ...(S(d.commit_zapisu).trim() ? { commit_zapisu: S(d.commit_zapisu).trim() } : {}), ...(S(d.dvere).trim() ? { dvere: S(d.dvere).trim(), dosah: S(d.dosah).trim().slice(0, 40) } : {}) })
// FOLLOW-UP nálezy review (1.6.0, jako ve stavbě): mimo balíčky jdou rovnou do follow-upů; v balíčcích se opravují a do follow-upů jde
// ten, který fix neopravil ani neodmítl (opravene_ids je povinné, chybějící id = neopraveno), a odmítnutý s důvodem.
const fuMapa = rs => new Map(rs.filter(Boolean).map(r => [S(r.report_path), new Set(cisty(r.follow_up_ids))]))
const followMimoBalicky = rs => {
  for (const r of rs.filter(Boolean)) {
    const vBalicku = new Set((r.balicky || []).flatMap(b => cisty(b.nalezy)))
    for (const id of cisty(r.follow_up_ids)) if (!vBalicku.has(id)) st.follow_ups.push(sOsudem(`${id} (FOLLOW-UP z ${S(r.report_path)})`, { oblast: 'review', osud: 'oprava' }))
  }
}
const followZOprav = (dvojice, fu) => {
  for (const { f, b } of dvojice) for (const z of b.zdroje) {
    const mnozina = fu.get(z.report) || new Set()
    for (const id of z.ids.filter(x => mnozina.has(x))) {
      const odm = f && (f.odmitnuto || []).find(o => o && S(o.id).trim() === id)
      const fu = t => st.follow_ups.push(sOsudem(t, { soubory: b.soubory, oblast: oblastZ(b.soubory) || 'review', osud: 'oprava' }))
      if (!f) fu(`${id} (FOLLOW-UP z ${z.report}; fix balíčku nevrátil výsledek)`)
      else if (odm) fu(`${id} (FOLLOW-UP z ${z.report}; fix odmítl: ${S(odm.duvod).slice(0, 300)})`)
      else if (!cisty(f.opravene_ids || []).includes(id)) fu(`${id} (FOLLOW-UP z ${z.report}; fix ho neopravil)`)
    }
  }
}
// Výsledek pod 6 000 znaků (1.7.0): v běhu sonnet-5-5 měl výsledek kolečka 8,3 k, runtime ho usekl a orchestrátor dočítal .output.
// Po závěru jdou seznamy jen počtem a cestou (plné znění zapsal závěr do docs/.vysledek-kolecko.json); před závěrem celé, a když se
// nevejdou, zkrátí je doLimitu s logem.
const LIMIT_NAVRATU = 5800
// Zkracují se i texty kritérií E2E (vadná a částečná, revize 1.7.0 code-review N5): dlouhé doklady vadných kritérií by jinak nechaly
// návrat nad limitem bez logu. Vadná kritéria E2E se ubírají dřív než rozhodnutí, která nesou totéž s návrhem odpovědi.
// Celé rozhodnuti a spory nese od 1.12.0 (spec K1) i soubor výsledku, který zapisuje závěr.
const doLimitu = r => {
  const delka = () => JSON.stringify(r).length
  if (delka() <= LIMIT_NAVRATU) return r
  const e2eSez = k => ({ get: () => r.e2e && Array.isArray(r.e2e[k]) ? r.e2e[k] : null, set: v => { r.e2e = { ...r.e2e, [k]: v } } })
  const SEZ = [
    ...['snimky', 'reports', 'odmitnute', 'spory'].map(k => [k, { get: () => Array.isArray(r[k]) ? r[k] : null, set: v => { r[k] = v } }]),
    ['e2e.castecna_kriteria', e2eSez('castecna_kriteria')], ['e2e.citelnost', e2eSez('citelnost')], ['e2e.prenesene_sekce', e2eSez('prenesene_sekce')], ['e2e.vadna_kriteria', e2eSez('vadna_kriteria')],
    ...['kandidati_minirezu', 'follow_ups', 'jen_testem', 'kontroly_docs', 'rozhodnuti'].map(k => [k, { get: () => Array.isArray(r[k]) ? r[k] : null, set: v => { r[k] = v } }]),
  ]
  // Log nese ubrané položky v původním znění, ne zkrácené na 240 znaků (1.12.0, spec K1), po řádcích do ~5 500 znaků.
  const cele = new Map(SEZ.map(([k, x]) => [k, [...(x.get() || [])]]))
  const text = y => typeof y === 'string' ? y : JSON.stringify(y)
  const zaloguj = (hlavicka, xs) => {
    const radky = [[]]
    for (const y of xs.map(text)) { const posl = radky[radky.length - 1]; if (posl.length && posl.join(' | ').length + y.length > 5500) radky.push([y]); else posl.push(y) }
    radky.forEach((ys, i) => log(`${hlavicka}${radky.length > 1 ? ` (${i + 1}/${radky.length})` : ''}: ${ys.join(' | ')}`))
  }
  // Rozhodnutí nese návrat celá, dokud to jde (spec K1, jako ve stavbě): krátí se až po ostatních seznamech a ubírají poslední; do zkraceno
  // jde u nich počet položek, které návrat nenese celé (zkrácené i ubrané), u ostatních seznamů počet ubraných. Vadná kritéria E2E,
  // která rozhodnutí opakují s návrhem odpovědi, se zkrátí na 160 znaků dřív, než se cokoli ubere.
  const kratce = y => typeof y === 'string' && y.length > 240 ? `${y.slice(0, 239)}…` : y
  for (const [k, x] of SEZ) { const xs = x.get(); if (xs && k !== 'rozhodnuti') x.set(xs.map(kratce)) }
  const vadna = cele.get('e2e.vadna_kriteria').filter(y => S(y).length > 160)
  if (delka() > LIMIT_NAVRATU && vadna.length) {
    zaloguj('návrat nad limitem: e2e.vadna_kriteria zkrácena na 160 znaků, celé znění', vadna)
    r.e2e = { ...r.e2e, vadna_kriteria: r.e2e.vadna_kriteria.map(y => S(y).length > 160 ? `${S(y).slice(0, 159)}…` : y) }
  }
  const dlouhe = delka() > LIMIT_NAVRATU && Array.isArray(r.rozhodnuti) ? cele.get('rozhodnuti').filter(y => typeof y === 'string' && y.length > 240) : []
  if (dlouhe.length) { r.rozhodnuti = r.rozhodnuti.map(kratce); zaloguj('návrat nad limitem: rozhodnuti zkrácené na 240 znaků, celé znění', dlouhe) }
  const ubrano = {}
  for (const [k, x] of SEZ) {
    const xs = x.get()
    if (!xs) continue
    const zbyva = [...xs]
    let pryc = 0
    if (delka() > LIMIT_NAVRATU) { while (zbyva.length && (x.set(zbyva), delka() > LIMIT_NAVRATU - 80)) { zbyva.pop(); pryc++ } x.set(zbyva) }
    if (pryc) zaloguj(`návrat nad limitem: ${k} bez ${pryc} položek`, cele.get(k).slice(cele.get(k).length - pryc))
    const necele = pryc + (k === 'rozhodnuti' ? cele.get(k).slice(0, cele.get(k).length - pryc).filter(y => dlouhe.includes(y)).length : 0)
    if (necele) ubrano[k] = necele
  }
  if (delka() > LIMIT_NAVRATU && S(r.detail).length > 600) { log(`návrat nad limitem: detail zkrácen na 600 znaků: ${S(r.detail).slice(0, 1500)}`); r.detail = `${S(r.detail).slice(0, 599)}…`; ubrano.detail = 1 }
  if (Object.keys(ubrano).length) r.zkraceno = ubrano
  if (delka() > LIMIT_NAVRATU) log(`návrat kolečka zůstal nad limitem (${delka()} znaků > ${LIMIT_NAVRATU}): runtime ho může useknout, plné seznamy jsou v docs/.vysledek-kolecko.json, když závěr proběhl`)
  return r
}
// Agenti neodpovídají ani na sondu (1.12.0, spec F2): každý návrat kolečka je pak zastavení s fází agenti, ať blok došel kamkoli (i „hotovo“
// s nedoběhlým závěrem). Obnova jde přes resumeFromRunId se stejnými args včetně obnova přerušeného běhu (návrat ji nese, review N2 stavby:
// bez ní by obnova minula cache od hranice obnovy a přehrála deploy živě), proto návrat nenese obnova_od. Seznamy se při obnově vrátí
// z cache a po výpadku by nesly i falešné položky („fix nevrátil výsledek“, neopravený bezpečnostní nález jako otázka majiteli), proto jdou
// prázdné všechny, i rozhodnuti, spory, prostredi a kandidáti mini-řezu (review N3). Čas resetu čte orchestrátor z notifikace.
const navrat = (vysledek, faze, detail, x = {}) => agentiDole && faze !== 'agenti' ? zastaveniAgenti() : doLimitu({
  ok: true, vysledek, faze: faze || '', detail: S(detail).slice(0, 1500),
  ...(vysledek !== 'hotovo' && faze !== 'agenti' ? { obnova_od: OBNOVA_OD[faze] || 'thermo' } : {}),
  ...(faze === 'deploy-infra' ? { infra: true } : {}),
  ...x,
  thermo: st.thermo, review: st.review,
  security: { nalezu: st.security.nalezu, blokujicich: st.security.blokujicich, commity: cisty(st.security.commity).filter(h => !st.chybejici.includes(h)) },
  ...(st.security.radkem.length ? { security_radkem: cisty(st.security.radkem) } : {}),
  verify: st.verify, deploy: st.deploy, e2e: st.e2e,
  ...(st.kritickeCesty ? { kriticke_cesty: st.kritickeCesty } : {}),
  // Projekt se slotem: držený slot a počet snímků pro hlášení. Hotové kolečko je nese vždy, jiný návrat jen když jsou; celý seznam
  // snímků nese soubor výsledku a návrat jen tehdy, když ho závěr nezapsal.
  ...(maSlot && (vysledek === 'hotovo' || st.slot) ? { slot: st.slot } : {}),
  ...(maSlot && faze !== 'agenti' && (vysledek === 'hotovo' || st.snimky.size) ? { snimky_pocet: st.snimky.size, ...(st.vysledekSoubor || !st.snimky.size ? {} : { snimky: snimkySeznam() }) } : {}),
  // Porušení kontrol projektu nad docs, která závěr nezpůsobil (spec B4): jen když nějaká zůstala.
  ...(st.kontrolyDocs.length && faze !== 'agenti' ? { kontroly_docs: st.kontrolyDocs } : {}),
  // Kritéria E2E, která údržbový běh neměřil živě, protože by potřebovala zápis mimo stálé Povolení (spec B2): jen když nějaká jsou.
  ...(st.jenTestem.length && faze !== 'agenti' ? { jen_testem: cisty(st.jenTestem) } : {}),
  commity: cisty([...st.commity, ...st.security.commity]).filter(h => !st.chybejici.includes(h)), chybejici_commity: cisty(st.chybejici),
  rozhodnuti: faze === 'agenti' ? [] : dedupR(st.rozhodnuti), spory: faze === 'agenti' ? [] : cisty(st.spory), review_passed: st.review_passed, predavky: predavekCelkem, dluh: st.dluh,
  prostredi: faze === 'agenti' ? [] : dedupR(st.prostredi),
  // Kandidáti mini-řezu z vlny dluhu (1.10.0): položky odmítnuté jako „mimo soubory balíčku“ nebo „nový mechanismus“; vezme je FINALE.
  ...(st.kandidati.length && faze !== 'agenti' ? { kandidati_minirezu: st.kandidati.map(k => ({ polozka: S(k.polozka).slice(0, 400), duvod: k.duvod })) } : {}),
  ...(faze === 'agenti' ? { follow_ups: [], odmitnute: [], reports: [], ...(obnovaIn ? { obnova: obnovaIn } : {}) }
    : st.vysledekSoubor
      ? { follow_ups_pocet: osudy(st.follow_ups).length, odmitnute_pocet: cisty(st.odmitnute).length, reports_pocet: cisty(st.reports).length, vysledek_soubor: st.vysledekSoubor }
      : { follow_ups: osudy(st.follow_ups), odmitnute: cisty(st.odmitnute), reports: cisty(st.reports) }),
})
const zastaveniAgenti = () => {
  log(`kolečko zastaveno: agenti neběží (${agentiDole.slice(0, 200)}); závěr neběží, kolečko čeká na obnovu přes resumeFromRunId se stejnými args${obnovaIn ? ' včetně obnova' : ''}`)
  return navrat('zastaveno', 'agenti', `agenti neběží: ${agentiDole}`.slice(0, 600), { infra: true, infra_trida: 'ucet' })
}
const selhani = (faze, detail, x = {}) => { if (agentiDole) return zastaveniAgenti(); log(`kolečko selhalo ve fázi ${faze}: ${S(detail).slice(0, 200)}`); return navrat('selhalo', faze, detail, x) }
// Selhání deploye mimo kód (přihlášení CLI, oprávnění, výpadek platformy) zastaví běh jako deploy-infra: oprava kódu nepomůže, čeká se na člověka.
// Odklad nasazení (1.7.0) není selhání: kolečko zastaví s časem nejdriv a orchestrátor ho na nejdriv obnoví od fáze deploy.
const nenasazeno = d => !!d && ['failed', 'odlozeno', 'bez-slotu', 'srovnat-main'].includes(d.stav)
const selhaniDeploye = (d, k, pred = '') => {
  sberSecurity(d)
  // Žádný volný slot (projekt se slotem, jako ve stavbě): kolečko zastaví s fází ceka-na-slot, bez infra a bez nejdriv. Kdy se slot
  // uvolní, blok neví; čekání a obnovu od fáze deploy řeší orchestrátor nebo člověk. Mimo projekt se slotem sem stav bez-slotu nedojde
  // (normDeploy ho vede jako failed).
  if (d && d.stav === 'bez-slotu') {
    const duvod = S(d.duvod).trim() || 'žádný volný slot'
    log(`kolečko zastaveno: čeká na slot (${duvod.slice(0, 160)}); čeká na obnovu od fáze deploy`)
    return navrat('zastaveno', 'ceka-na-slot', `${pred}${duvod}`)
  }
  // Větvi chybí hlavní větev (1.16.0, spec C, jako ve stavbě): agent zbylé změny commitnul a nenasadil; srovnání vede orchestrátor.
  if (d && d.stav === 'srovnat-main') {
    sberCommit(d)
    const duvod = S(d.duvod).trim() || 'větvi chybí hlavní větev'
    log(`kolečko zastaveno: ${duvod.slice(0, 160)}; po srovnání čeká na obnovu od fáze deploy`)
    return navrat('zastaveno', 'srovnat-main', `${pred}${duvod}`)
  }
  // Odklad bez platného času nejdriv (revize 1.7.0, jako ve stavbě) nemá na kdy naplánovat obnovu: zastaví jako infra selhání.
  if (d && d.stav === 'odlozeno' && !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(S(d.nejdriv).trim())) {
    log(`deploy kolečka vrátil odklad bez platného nejdriv („${S(d.nejdriv).trim()}“): zastaví jako infra selhání, obnovu nemá na kdy naplánovat`)
    return selhani('deploy-infra', `${pred}odklad bez platného nejdriv (${S(d.nejdriv).trim() || 'prázdné'}): ${S(d.duvod) || 'bez důvodu'}`)
  }
  if (d && d.stav === 'odlozeno') {
    const nejdriv = S(d.nejdriv).trim()
    log(`kolečko zastaveno: nasazení odloženo${nejdriv ? ` do ${nejdriv}` : ''} (${S(d.duvod).slice(0, 160)}); čeká na obnovu od fáze deploy`)
    return navrat('zastaveno', 'deploy-odklad', `${pred}${S(d.duvod) || 'odklad nasazení'}`, { nejdriv })
  }
  // Výpadek platformy (1.10.0, běh zaklad-dat: Railway pozastavil nasazení a orchestrátor pět hodin čekal na člověka): kolečko
  // zastaví s fází deploy-vypadek, orchestrátor naplánuje obnovu cronem a člověka volá až po ~6 h.
  if (d && d.infra && d.infra_trida === 'platforma') {
    log(`kolečko zastaveno: výpadek platformy (${S(d.duvod).slice(0, 160)}); čeká na obnovu od fáze deploy`)
    return navrat('zastaveno', 'deploy-vypadek', `${pred}${S(d.duvod) || 'výpadek platformy'}`, { infra: true, infra_trida: 'platforma' })
  }
  return selhani(d && d.infra ? 'deploy-infra' : 'deploy', `${pred}${d ? S(d.duvod) : nic(`deploy:kolečko:${k}`, 'deploy agent')}`)
}

// ---------- kroky ----------
const thermo = () => runSePredavkou(`${ramec}

Úkol: thermo-nuclear review celé větve vize (rozsah větev, base ${base}; diff si posbírej sám). Report do ${rep('thermo')}. Vrať počty, cestu, soubory s nálezy BLOCKER a HIGH a u každého takového nálezu soubory jeho nápravy v napravy (relativně ke kořeni projektu). Žádné plošné přestavby na konci vize: co je velké jako řez, označ NOTE jako kandidáta na příští vizi.${standardy}`,
  { label: 'thermo:kolečko', phase: 'Thermo', agentType: 'dev-pipeline:thermo-nuclear-review', schema: THERMO, ...M.opusM })

// Soubory s nálezy BLOCKER/HIGH a soubory jejich náprav: náprava strukturálního nálezu často leží jinde než nález (běh web-podzim).
const thermoSoubory = th => cisty([...(th.soubory || []), ...(th.napravy || []).flatMap(x => (x && x.soubory) || [])].map(norm))
const fixThermo = th => runSePredavkou(`${ramec}

Úkol: oprav strukturální nálezy thermo review kolečka: ${th.report_path}. Meze: jen nálezy BLOCKER a HIGH, jen soubory ${thermoSoubory(th).join(', ') || 'z reportu'} (soubory s nálezy a soubory jejich náprav); NOTE a plošné přestavby nech jako follow-up. Nezaváděj nové plošné mechanismy. Spouštěj jen dotčené testy a typecheck${rychleText}; plnou suitu nespouštěj, patří bráně. Každý nález je hypotéza: ověř proti kódu. Necommituj.${standardy}`,
  { label: 'fix-thermo:kolečko', phase: 'Thermo', agentType: 'dev-pipeline:fix', schema: FIX, ...M.opusM })

// Code-review kolečka po oblastech (1.10.0): jeden reviewer nad celou větví (81 commitů, desítky tisíc řádků) za deset minut nevrátil
// žádný nález a cílené review souboru, který prý prošel, v něm pak našlo blokující vadu. Agent rozdělí změny větve do oblastí, každou
// prověří vlastní reviewer souběžně; jedna oblast (nebo rozdělení bez výsledku) jde jedním reviewerem jako dřív.
const MAX_OBLASTI = 8
const OBLAST_RADKU = 8000
const OBLASTI = { type: 'object', required: ['oblasti', 'vsechny_adresare'], properties: {
  oblasti: { type: 'array', items: { type: 'object', required: ['nazev', 'cesty'], properties: { nazev: str('modul nebo plocha ze slovníku projektu'), cesty: arr('předpony cest (adresáře nebo soubory) relativní ke kořeni projektu; každá cesta kódu patří do jedné oblasti'), radku: { type: 'integer', description: 'změněné řádky kódu a testů v oblasti' } } } },
  vsechny_adresare: arr('všechny adresáře, ve kterých větev mění kód nebo testy (bez docs/ a bez vynechaných dat), relativně ke kořeni projektu; blok podle nich ověří, že oblasti pokrývají celou větev'),
  vynechano: str('co jsi vynechal (data fixtur, snímky, generované soubory) a kolik řádků'), predavka: PREDAVKA,
} }
const oblastiReview = () => runSePredavkou(`${ramec}

Úkol: rozděl změny větve vize do oblastí pro code-review kolečka; nic nečti kromě gitu a nic neměň. Spusť \`git diff --numstat ${base}...HEAD\` a sečti změněné řádky (přidané a smazané) po adresářích. Vynech docs/, lockfily, snímky, generované soubory a data fixtur (JSON a podobné soubory nad ~1 000 řádků); co jsi vynechal, uveď ve vynechano. Slož nejvýš ${MAX_OBLASTI} oblastí po souvislých adresářích (aplikace, balíček, modul), každou do ~${OBLAST_RADKU} změněných řádků kódu a testů: větší modul rozděl po podadresářích, malé sousední slouč; když se celek do ${MAX_OBLASTI} oblastí nevejde, zvětši je rovnoměrně. Každou cestu kódu zařaď právě do jedné oblasti. Vrať oblasti s názvem, předponami cest a počtem řádků a ve vsechny_adresare všechny adresáře, ve kterých větev mění kód nebo testy (adresář souboru z numstat, bez docs/ a vynechaných dat).`,
  { label: 'oblasti:kolečko', phase: 'Code-review 1', agentType: 'general-purpose', schema: OBLASTI, ...M.sonL })
const ZADANI_REVIEW = 'Vrať počty, disjunktní balíčky po souborech s identifikátory nálezů a cestu; nálezy samotné nevracej. Každý nález v reportu nese BLOKUJE NASAZENÍ nebo FOLLOW-UP a CONFIRMED nebo PLAUSIBLE.'
// Cesty oblasti do zadání nejvýš po 40; zbytek jde počtem s pokynem dohledat ho z gitu (celý seznam je v logu rozdělení).
const MAX_CEST = 40
const cestyText = o => o.cesty.length > MAX_CEST ? `${o.cesty.slice(0, MAX_CEST).join(', ')} a dalších ${o.cesty.length - MAX_CEST} cest této oblasti (dohledej je z \`git diff --name-only ${base}...HEAD\` pod stejnými adresáři; oblast „${o.nazev}“)` : o.cesty.join(', ')
const review1 = (o, i, n) => runSePredavkou(`${ramec}

Úkol: code-review kolečka, kolo 1, ${o ? `oblast ${i + 1} z ${n} „${o.nazev}“: jen změny větve v cestách ${cestyText(o)} (\`git diff ${base}...HEAD -- <cesty>\`); ostatní oblasti souběžně prověřují jiní revieweři. Volající, existující moduly a helpery mimo oblast čti, když to nález potřebuje (duplicita, rozbitý kontrakt), ale nálezy hlas jen v oblasti.` : `rozsah větev (base ${base}).`} Všechny osy. Report do ${rep('code-review', 'kolo-1', o && n > 1 ? String(i + 1) : '')}. ${ZADANI_REVIEW}${hypotezaText(o && n > 1 ? 'co se týká tvé oblasti, ověř v kódu jako první:' : 'ověř je v kódu jako první:')}${standardy}`,
  { label: o && n > 1 ? `review:kolečko:1:${i + 1}` : 'review:kolečko:1', phase: 'Code-review 1', agentType: 'dev-pipeline:code-review', schema: REVIEW, ...M.opusH })
const souborySrovnani = cesty => cesty.slice(0, MAX_CEST).join(', ') + (cesty.length > MAX_CEST ? ` a dalších ${cesty.length - MAX_CEST} (pole srovnani v ${cwd}/docs/.kolecko.json)` : '')
const spolecneText = !srovnani ? '' : souborySrovnani(srovnani.soubory)
const reviewSrovnani = (o, i, n) => runSePredavkou(`${ramec}

Úkol: code-review sloučení ${srovnani.commit}${o ? `, skupina ${i + 1} z ${n} „${o.nazev}“ (ostatní souběžně prověřují jiní revieweři)` : ''}. Rozsah: VÝHRADNĚ soubory, které byly v konfliktu nebo je změnily obě strany či samo sloučení: ${o ? souborySrovnani(o.cesty) : spolecneText}. U každého porovnej změny obou stran od společného předka (\`git merge-base ${srovnani.commit}^1 ${srovnani.commit}^2\`) s výsledkem ve stromu a hledej: ztracenou nebo zdvojenou změnu jedné strany; kontrakt (typ, trasa, schéma, helper), který jedna strana změnila a druhá používá postaru, volající dohledej i mimo soubory; test jedné strany, který po sloučení už nic neměří. Záměr větve nesou docs/prd/, záměr hlavní větve docs/archive/ jejího posledního běhu.${srovnani.rozbor ? ` Záměry a zamýšlený výsledek po skupinách nese rozbor ${srovnani.rozbor}: jsou to tvrzení k ověření, ne zadání.` : ''} Vada, kterou měla jedna strana už před sloučením, nálezem není. Report do ${rep('code-review', o ? `skupina-${i + 1}` : '')}. ${ZADANI_REVIEW}${hypotezaText('ověř je v kódu jako první:')}${standardy}`,
  { label: o ? `review:kolečko:1:${i + 1}` : 'review:kolečko:1', phase: 'Code-review 1', agentType: 'dev-pipeline:code-review', schema: REVIEW, ...M.opusH })
// Commity bez review ze staveb (1.10.0, args bez_review z výsledků bloků stavby): oprava po E2E nebo brány, kterou žádné review neprošlo.
// Běh zaklad-dat: oprava po E2E dopsala dvě celé části řezu 11 a do produkce šly bez review; vadu našlo až ruční review ve finále.
// Seznam jde celý, po nejvýš 10 commitech na reviewera (review 1.10.0 N12: useknutí na 4 000 znaků tiše ztratilo commity nad ~12).
const BEZ_REVIEW_NA_AGENTA = 10
const bezReview = (Array.isArray(a.bez_review) ? a.bez_review : []).filter(x => x && S(x.commit).trim()).map(x => ({ commit: S(x.commit).trim().slice(0, 40), popis: S(x.popis).trim().slice(0, 300) }))
const davkyBezReview = []
for (let i = 0; i < bezReview.length; i += BEZ_REVIEW_NA_AGENTA) davkyBezReview.push(bezReview.slice(i, i + BEZ_REVIEW_NA_AGENTA))
const labelBezReview = j => davkyBezReview.length > 1 ? `review:kolečko:1:bez-review:${j + 1}` : 'review:kolečko:1:bez-review'
const reviewBezReview = j => runSePredavkou(`${ramec}

Úkol: code-review kolečka nad commity, které ve stavbách review nedostaly${davkyBezReview.length > 1 ? ` (dávka ${j + 1} z ${davkyBezReview.length}, ostatní souběžně prověřují jiní revieweři)` : ''}: ${davkyBezReview[j].map(x => `${x.commit}${x.popis ? ` (${x.popis})` : ''}`).join(' | ')}. Každý commit projdi celý (\`git show <hash>\`), včetně souborů, které přidal, a jejich volajících, a porovnej ho s PRD jeho řezu; všechny osy. Report do ${rep('code-review', 'bez-review', davkyBezReview.length > 1 ? String(j + 1) : '')}. ${ZADANI_REVIEW}${standardy}`,
  { label: labelBezReview(j), phase: 'Code-review 1', agentType: 'dev-pipeline:code-review', schema: REVIEW, ...M.opusH })

const secCocka = () => runSePredavkou(`${ramec}

Úkol: bezpečnostní review kolečka nad celou větví (base ${base}) plus pracovní strom, čočka „bezpecnost“ do hloubky, ostatní osy přeskoč. Checklist navíc: (1) u multi-tenant projektu projdi VŠECHNY dotčené routy, joby a nástroje, ne jen nové: autorizace, izolace organizace i přes join na rodiče, soft-delete; (2) jednořádkový sweep \`rg\` na známé rizikové vzory projektu z CLAUDE.md (přímé dotazy mimo kanonický helper, tokeny v logu nebo URL, secrets v kódu, vstupní hranice bez validace) nad celým repem; (3) pre-existing nález mimo diff platí a označ ho. Report do ${rep('security', 'cocka')}. Vrať počty, disjunktní balíčky po souborech (security: true), cestu; metodika: „vlastní průchod“.${standardy}`,
  { label: 'security:kolečko:čočka', phase: 'Bezpečnost', agentType: 'dev-pipeline:code-review', schema: REVIEW, ...M.opusH })

const secSkill = () => runSePredavkou(`${ramec}

Úkol: druhá bezpečnostní metodika kolečka nad \`git diff ${base}...HEAD\` plus pracovní strom. Nejdřív zkus invokovat skill \`security-review\` nástrojem Skill; když není k dispozici nebo je odmítnut (disable-model-invocation), udělej ekvivalentní průchod sám: injekce (SQL, příkazy, šablony), autentizace a autorizace, únik dat a PII, nebezpečná deserializace, SSRF, secrets, závislosti. Každý nález ověř proti kódu a napiš scénář selhání; nejistý nález se scénářem nezahazuj, hlas ho jako PLAUSIBLE. Report do ${rep('security', 'review')} ve tvaru „N1 cesta:řádek — [CONFIRMED|PLAUSIBLE] [BLOKUJE|FOLLOW-UP] [security] popis / Selhání: …“; když nic nenajdeš, report nepiš a vrať nula nálezů. Vrať počty, disjunktní balíčky po souborech (security: true), cestu a metodika: „security-review“ nebo „vlastní průchod“. Kód needituješ, podagenty nespouštíš.${standardy}`,
  { label: 'security:kolečko:security-review', phase: 'Bezpečnost', agentType: 'general-purpose', schema: REVIEW, ...M.opusH })

// Každá opravná vlna kolečka je poslední, po ní už review není (třída B): v neověřené poslední várce deník naměřil nejvyšší chybovost oprav.
// Režim údržby (spec B2): várku dluhu prověří jedno kolo review, její opravy tedy nejsou poslední; poslední jsou až opravy z review
// várky. Ty nesou test tam, kde mění chování (pravidlo spec B3); kde ho napsat nejde, nález se odmítá „bez testu“.
const VARKA_S_REVIEW = 'Po várce jde jedno kolo review jejích oprav. Oprav zúžením. Nový mechanismus ani změnu rozhodovací logiky nedělej, nahlas je jako follow-up nebo rozhodnutí. Odložení je plnohodnotný výsledek.'
const TEST_REVIEW_VARKY = ' Oprava nálezu, která mění chování, jde ven s testem: nejdřív test, který bez opravy padá (červený běh), pak oprava (zelený běh); v testy vrať id nálezu, cestu k testu a řádek červeného běhu. Nález, jehož opravu chování testem doložit nejde, neopravuj a odmítni ho s druhem „bez testu“. Oprava, která chování nemění (text, popisek, rozložení, úklid), test nepotřebuje.'
const jeReviewVarky = faze => /^dluh.* review$/.test(faze)
const POSLEDNI_VARKA = 'Poslední várka, po ní už review není. Oprav zúžením. Nový mechanismus ani změnu rozhodovací logiky nedělej, nahlas je jako follow-up nebo rozhodnutí. Odložení je plnohodnotný výsledek.'
// Zdroje dávky nesou každý nález zvlášť: v zadání se skládají po reportech; zdroj bez identifikátorů zůstává vlastní položkou.
const zdrojePoReportech = zdroje => { const m = new Map(); for (const z of zdroje.filter(x => x.ids.length)) m.set(z.report, cisty([...(m.get(z.report) || []), ...z.ids])); return [...[...m].map(([report, ids]) => ({ report, ids })), ...zdroje.filter(z => !z.ids.length)] }
const fixBalicek = (faze, zdroje, b, i, dv = null) => runSePredavkou(`${ramec}

Úkol: oprav nálezy kolečka (${faze}${dv ? `, dávka ${dv.davka} z ${dv.davek} ${dv.soubeh ? 'nad svou částí balíčku souborů' : 'nad týmž balíčkem souborů'}${dv.navazuje ? ': předchozí dávky už své nálezy v těchto souborech opravily a pracovní strom to nese' : ''}; tvoje jsou jen nálezy níže` : ''}). ${(dv ? zdrojePoReportech(zdroje) : zdroje).map(z => `Report ${z.report}: nálezy ${z.ids.join(', ') || 'všechny ve tvých souborech'}`).join(' · ')}. Sahej jen do souborů: ${b.soubory.join(', ')}; jiné soubory mohou souběžně opravovat jiní agenti.${dv && dv.soubeh ? ' Když oprava potřebuje soubor mimo tento seznam, nesahej na něj: nález odmítni s důvodem a přesah nahlas v rozsireny_zasah.' : ''} Root brána může být červená na cizích souborech, ověř svůj balíček. Spouštěj jen dotčené testy a typecheck${rychleText}; plnou suitu nespouštěj, patří bráně a souběžné agenty by vyhladověla. ${b.security ? 'Jde o bezpečnostní balíček: oprav celý hned, i pre-existing. Necommituj; bezpečnostní opravu commitne krok commitu po zelené bráně samostatně.' : 'Necommituj.'} Každý nález je hypotéza: ověř proti kódu; co míří vedle, oprav skutečnou příčinu a rozdíl uveď v jinak_nez_nalez; co neplatí, odmítni s důvodem. Identifikátory nálezů, které jsi opravil, vrať v opravene_ids. Žádné plošné přestavby na konci vize. Nahlas rozšířený zásah, když překročí nálezy.${jeReviewVarky(faze) ? TEST_REVIEW_VARKY : ''} ${POSLEDNI_VARKA}${standardy}`,
  { label: `fix:kolečko:${faze}:${i + 1}${dv ? `:dávka ${dv.davka}` : ''}`, phase: fazeTitul(faze), agentType: 'dev-pipeline:fix', schema: FIX, ...M.opusM })
// Dávky a vlny jako ve stavbě (1.12.0, spec L3): balíček review nad DAVKA_NALEZU nálezů jde dávkami po nejvýš DAVKA_NALEZU nálezech, dávky
// se skládají podle příbuznosti souborů a do vlny jdou jen dávky bez společného souboru (nejvýš VLNA_DAVEK). Dosud šel každý balíček
// kolečka jedním agentem bez ohledu na počet nálezů. Vlna dluhu dávky nemá: položky follow-ups nenesou vlastní soubory.
const DAVKA_NALEZU = 6
const VLNA_DAVEK = 4
const pocetNalezu = b => b.zdroje.reduce((s, z) => s + z.ids.length, 0)
const vlnyDavek = polozky => {
  const pocet = d => d.polozky.reduce((s, p) => s + p.n, 0)
  const prekryv = (p, d) => p.soubory.filter(f => d.soubory.includes(f)).length
  const pridej = (d, p) => { d.polozky.push(p); d.soubory = cisty([...d.soubory, ...p.soubory]) }
  // 1. Dávky podle příbuznosti: začíná nález nad souborem, který sdílí nejvíc zbylých nálezů, a přibírá nálezy s největším překryvem souborů.
  const zbyva = polozky.filter(p => p.n), davky = []
  while (zbyva.length) {
    const sdili = new Map()
    for (const p of zbyva) for (const f of p.soubory) sdili.set(f, (sdili.get(f) || 0) + 1)
    const vaha = p => Math.max(...p.soubory.map(f => sdili.get(f)))
    const d = { polozky: [], soubory: [] }
    pridej(d, zbyva.splice(zbyva.indexOf(zbyva.reduce((m, p) => vaha(p) > vaha(m) ? p : m)), 1)[0])
    while (pocet(d) < DAVKA_NALEZU) {
      const dalsi = zbyva.reduce((m, p) => prekryv(p, d) > (m ? prekryv(m, d) : 0) ? p : m, null)
      if (!dalsi) break
      pridej(d, zbyva.splice(zbyva.indexOf(dalsi), 1)[0])
    }
    davky.push(d)
  }
  // 2. Vlna = dávky bez společného souboru, hladově od největší dávky.
  const doVln = (ds, strop) => {
    const vlny = []
    for (const d of [...ds].sort((x, y) => pocet(y) - pocet(x))) {
      const v = vlny.find(w => w.length < strop && !w.some(o => o.soubory.some(f => d.soubory.includes(f))))
      if (v) v.push(d); else vlny.push([d])
    }
    return vlny
  }
  // 3. Malé dávky téže vlny se sbalí do jedné do stropu nálezů; až sbalené dávky se rozdělí do vln se stropem šířky.
  const sbalene = []
  for (const v of doVln(davky, Infinity)) {
    const od = sbalene.length
    for (const d of v) {
      const g = sbalene.slice(od).find(s => pocet(s) + pocet(d) <= DAVKA_NALEZU)
      if (g) { g.polozky.push(...d.polozky); g.soubory = cisty([...g.soubory, ...d.soubory]) } else sbalene.push({ polozky: [...d.polozky], soubory: [...d.soubory] })
    }
  }
  return doVln(sbalene, VLNA_DAVEK)
}
// Nález bez souborů, nebo se souborem mimo balíček (ten smí opravovat jiný balíček), vrací sériové dávky nad celým balíčkem.
const vlnyBalicku = b => {
  if (pocetNalezu(b) <= DAVKA_NALEZU) return { vlny: [[b]], soubeh: false, sdileny: null }
  const polozky = b.zdroje.flatMap(z => z.ids.map(id => ({ z: { ...z, ids: [id] }, n: 1, soubory: cisty((z.nalezy_soubory || {})[id]) })))
  // Zdroj bez identifikátorů (reviewer nálezy balíčku nejmenoval) nejde přidělit podle souborů: jde do první sériové dávky.
  const bezId = b.zdroje.filter(z => !z.ids.length)
  const seriove = duvod => {
    log(`balíček nad ${DAVKA_NALEZU} nálezů běží sériově: ${duvod}`)
    const vlny = []
    for (let j = 0; j < polozky.length; j += DAVKA_NALEZU) vlny.push([{ ...b, zdroje: [...(j ? [] : bezId), ...polozky.slice(j, j + DAVKA_NALEZU).map(p => p.z)] }])
    return { vlny, soubeh: false, sdileny: null }
  }
  if (bezId.length) return seriove('zdroj bez identifikátorů nálezů')
  if (polozky.some(p => !p.soubory.length)) return seriove('nález bez souborů')
  if (polozky.some(p => p.soubory.some(f => !b.soubory.includes(f)))) return seriove('nález se souborem mimo balíček')
  const sdili = new Map()
  for (const p of polozky) for (const f of p.soubory) sdili.set(f, (sdili.get(f) || 0) + 1)
  const [soubor, nalezu] = [...sdili].reduce((m, x) => x[1] > m[1] ? x : m)
  return { vlny: vlnyDavek(polozky).map(v => v.map(d => ({ ...b, soubory: d.soubory, zdroje: d.polozky.map(p => p.z) }))), soubeh: true, sdileny: nalezu > 1 ? { soubor, nalezu } : null }
}
// Návraty dávek se sčítají jako jeden balíček; davek = počet fix agentů balíčku.
const slozOpravy = xs => !xs.length ? null : {
  opraveno: xs.reduce((s, x) => s + (Number(x.opraveno) || 0), 0), opravene_ids: cisty(xs.flatMap(x => x.opravene_ids || [])),
  odmitnuto: xs.flatMap(x => x.odmitnuto || []), jinak_nez_nalez: cisty(xs.flatMap(x => x.jinak_nez_nalez || [])),
  zmenena_mista: cisty(xs.flatMap(x => x.zmenena_mista || [])), rozsireny_zasah: xs.some(x => x.rozsireny_zasah === true),
  rozsireny_popis: cisty(xs.map(x => x.rozsireny_popis)).join(' | '), typecheck: xs.every(x => x.typecheck === true), testy_zelene: xs.every(x => x.testy_zelene === true),
  follow_ups: cisty(xs.flatMap(x => x.follow_ups || [])), spory: cisty(xs.flatMap(x => x.spory || [])), security: xs.some(x => x.security === true),
  novy_krok_po_nasazeni: xs.flatMap(x => x.novy_krok_po_nasazeni || []),
}
const fixBalicekDavkami = async (faze, b, i) => {
  const { vlny, soubeh, sdileny } = vlnyBalicku(b)
  const davek = vlny.flat().length
  if (davek === 1) return fixBalicek(faze, b.zdroje, b, i)
  log(`balíček ${i + 1} (${faze}): ${pocetNalezu(b)} nálezů, ${davek} dávek ${vlny.length === 1 ? 'v 1 vlně' : `ve ${vlny.length} vlnách`}, nejvíc ${Math.max(...vlny.map(v => v.length))} souběžně${sdileny ? `; soubor ${sdileny.soubor} sdílí ${sdileny.nalezu} nálezů` : ''}`)
  // Vlny za sebou, dávky jedné vlny souběžně; dávka pozdější vlny navazuje na strom po předchozích vlnách.
  let cislo = 0
  const vys = []
  for (const [j, v] of vlny.entries()) {
    const zadani = v.map(d => ({ d, dv: { davka: ++cislo, davek, navazuje: j > 0, soubeh } }))
    vys.push(...await parallel(zadani.map(x => () => fixBalicek(faze, x.d.zdroje, x.d, i, x.dv))))
  }
  if (vys.some(x => !x)) log(`balíček ${i + 1} (${faze}): ${vys.filter(x => !x).length} z ${davek} dávek bez výsledku`)
  const r = slozOpravy(vys.filter(Boolean))
  if (r) r.davek = davek
  return r
}
const fazeTitul = faze => faze === 'thermo' ? 'Thermo' : faze === 'kolo 1' ? 'Code-review 1' : /^dluh/.test(faze) ? 'Dluh' : /po E2E/.test(faze) ? 'Deploy a E2E' : 'Bezpečnost'

// Zelená jen nad doloženým měřením: exit kód testů 0, aspoň jeden prošlý test, nic z cache a kontroly pre-commitu (v běhu bez-dluhu
// pustila brána zelenou nad neproběhlou suitou a commit pak padl na kontrolu pre-commitu, kterou brána nespustila). Měřidla kolečko nemá.
// Testy, které prošly až samostatně po timeoutu pod zátěží (flaky): nejvýš 3, zelená platí a každý jde do follow-ups k zlevnění měření.
const MAX_FLAKY = 3
const flakyZ = v => cisty(v && v.flaky)
// Strop flaky platí pro samostatné běhy; celá zelená suita po opakování je zelená i nad ním (1.11.0, spec C2, jako ve stavbě).
const flakyVPoradku = v => flakyZ(v).length <= MAX_FLAKY || v.opakovano === true
const maTesty = v => v.proslo > 0 || (v.rychla === true && v.bez_testu === true)
const zelena = v => !!v && v.typecheck === true && v.selhalo === 0 && v.exit_kod === 0 && maTesty(v) && v.z_cache !== true && v.kontroly_ok !== false && v.meridla_ok !== false && flakyVPoradku(v)
// Počty po okruzích sečte blok (spec C4); bez suity platí proslo agenta.
const normBrana = v => {
  if (!v) return v
  const su = (Array.isArray(v.suity) ? v.suity : []).filter(x => x && typeof x === 'object')
  if (!su.length) return v
  const soucet = su.reduce((n, x) => n + (Number(x.testy) || 0), 0)
  if (Number.isFinite(Number(v.proslo)) && v.proslo != null && Number(v.proslo) !== soucet) log(`brána: agent hlásil ${v.proslo} prošlých testů, součet okruhů je ${soucet}; platí součet`)
  v.proslo = soucet
  v.souboru = su.reduce((n, x) => n + (Number(x.soubory) || 0), 0)
  return v
}
// Proč je brána červená, stejným výčtem jako zelena(): jde do logu, do opravy brány i do detailu selhání.
const proc = v => [
  v.typecheck !== true && 'typecheck s chybami',
  v.selhalo !== 0 && `selhalo ${S(v.selhalo) || '?'} testů`,
  v.exit_kod !== 0 && `exit kód testů ${S(v.exit_kod) || '?'}`,
  !maTesty(v) && 'žádný prošlý test',
  v.z_cache === true && 'výsledek z cache (spusť s --force)',
  v.kontroly_ok === false && 'kontroly pre-commitu neprošly',
  !flakyVPoradku(v) && `${flakyZ(v).length} testů prošlo až samostatně po timeoutu (strop ${MAX_FLAKY}): ${flakyZ(v).join(' | ')}`,
].filter(Boolean).join(', ')
// Fáze, po kterých stačí rychlá brána (jen s polem kontrola): po nich vždy přijde plná před nasazením. Oprava po E2E už před nasazením stojí.
const RYCHLE_FAZE = /^(thermo|kolo 1|dluh|bezpečnost$)/
const jeRychla = faze => !!kontrolaProjektu && runtimeDopad && RYCHLE_FAZE.test(faze)
const KONTROLA_CELA = vystup => `spusť celou kontrolu projektu jediným příkazem \`${kontrolaProjektu}\` (postup v sekci Celá kontrola projektu tvých pokynů) a plný výstup ulož do ${vystup}. Typecheck, testy ani kontroly pre-commitu zvlášť nepouštěj, příkaz je nese.`
const KONTROLA_RYCHLA = vystup => `rychlá brána mezi fázemi, celou kontrolu projektu pustí brána před nasazením. Spusť typecheck projektu a cílené testy: testové soubory, které leží vedle změněných souborů nebo je přímo importují (změněné soubory dá \`git status --porcelain\`, importy \`rg -l\`), nejvýš 60 souborů jedním příkazem; plnou suitu nepouštěj. Výstup do ${vystup}, návratový kód čti zvlášť (\`cmd > log 2>&1; echo EXIT=$?\`), nikdy přes rouru. exit_kod je kód testů. Když žádný takový testový soubor neexistuje, vrať bez_testu: true, suity prázdné, selhalo 0 a exit_kod 0. ${rychleKontroly ? `Spusť i rychlé kontroly nad celým stromem: ${rychleKontroly}; výsledek vrať v kontroly a kontroly_ok` : 'kontroly_ok je true, kontroly pre-commitu pustí commit'}.`
const verify = (faze, k, ph) => { const vystup = rep('verify', faze.replace(/\s+/g, '-'), k); return runSePredavkou(`${ramec}

Úkol: brána kolečka po fázi „${faze}“, běh ${k}: ${jeRychla(faze) ? KONTROLA_RYCHLA(vystup) : kontrolaProjektu ? KONTROLA_CELA(vystup) : `spusť typecheck a testy projektu podle CLAUDE.md${runbook ? ` (nebo runbooku ${runbook})` : ''}, každý příkaz s výstupem přesměrovaným do souboru a návratovým kódem čteným zvlášť (\`cmd > log 2>&1; echo EXIT=$?\`), nikdy přes rouru; plný výstup ulož do ${vystup}. Spusť i kontroly, které spouští pre-commit hook projektu (.husky/pre-commit, .git/hooks/pre-commit nebo lefthook; seznam si přečti z hooku), kromě plné suity, kterou už spouštíš, a vrať je v kontroly.`} Vrať skutečné výsledky (exit kód, počty, jména selhávajících testů, chyby s file:line). Nic neopravuj a neinterpretuj.${jeRychla(faze) ? ' Marker brány nezapisuj, pole marker nech prázdné: patří jen celé kontrole.' : a.plugin_root ? ` Když je brána zelená (typecheck bez chyb, exit kód testů 0, aspoň jeden prošlý a žádný selhaný test, kontroly pre-commitu prošly), spusť \`bash ${a.plugin_root}/scripts/verify-marker.sh ${cwd} ${vystup}\` a jeho výstup (hash stromu) vrať v poli marker; při červené bráně marker nezapisuj.` : ''}${obnovaVeta(ph)}`,
  { label: `verify:kolečko:${faze}:${k}`, phase: ph, agentType: 'dev-pipeline:verify', schema: VERIFY, ...M.sonL }).then(normBrana).then(v => v && jeRychla(faze) ? { ...v, rychla: true, proslo: v.proslo || 0 } : v) }

// Oprava brány patří k bráně: při obnově nese značku i ona, jinak by se nad stejným selháním vrátila z cache bez opravy.
// Hranice opravy (1.6.0): v běhu web-rijen fix brány mini-řezu 12 „opravil“ selhání eslintu na gitignorovaném pomocném skriptu výjimkou
// ve sdíleném eslint.config.js. Kolečko smí jen soubory, které změnila vize nebo kolečko.
const fixBrana = (faze, v, ph) => runSePredavkou(`${ramec}

Úkol: brána kolečka po fázi „${faze}“ je červená (${proc(v)}). Selhává: ${(v.selhavajici || []).slice(0, 20).join(' | ') || 'viz výstup'}${v.kontroly_ok === false ? ` · kontroly pre-commitu: ${(v.kontroly || []).slice(0, 10).join(' | ') || 'viz výstup'}` : ''}${v.vystup_path ? ` · plný výstup: ${v.vystup_path}` : ''}. Hranice opravy: soubory, které změnila vize nebo kolečko (git diff --name-only ${base}...HEAD a pracovní strom), a jejich testy; změnu mimo ni udělej jen tehdy, když bez ní brána nejde opravit, a nahlas ji jako rozšířený zásah. Selhání na gitignorovaném souboru mimo diff vize není vada kolečka: soubor odstav (přejmenuj mimo dosah kontroly nebo smaž, když je to tvůj pomocný soubor), sdílenou konfiguraci (eslint, tsconfig, prettier, CI) neměň. Oprav příčinu (ne test, pokud test není špatně); když suita neproběhla (žádný prošlý test nebo nenulový exit kód bez selhaného testu), hledej příčinu v jejím spuštění, ne v testech. Po opravě spusť dotčené testy a typecheck${rychleText}, plnou suitu pustí znovu brána. Necommituj.${standardy}${obnovaVeta(ph)}`,
  { label: `fix-brana:kolečko:${faze}`, phase: ph, agentType: 'dev-pipeline:fix', schema: FIX, ...M.opusM })

// Bod 19 (třída D1): bezpečnostní opravy commitne až krok commitu po zelené bráně, samostatně a před ostatními změnami.
// Fix agent, který commitoval uprostřed souběžné vlny, narazil v bez-dluhu dvakrát na pre-commit nad rozdělanou prací ostatních.
const bezpecnostniOpravy = xs => (xs || []).length ? ` Bezpečnostní opravy: ${spojCele(xs.map(o => `${o.popis}${o.soubory.length ? ` (${o.soubory.join(', ')})` : ''}`), 20000, ' · ')}. Před commitem ostatních změn je commitni samostatně zprávou fix(security): …, když jejich soubory nenesou jinou změnu (git diff souboru ukáže jen opravu); jinak přidej do zprávy commitu kolečka řádek fix(security): … a hash toho commitu vrať v security_radkem. Hashe samostatných bezpečnostních commitů vrať v security_commity.` : ''
const commit = (faze, zprava, ph, secOpravy) => runSePredavkou(`${ramec}

Úkol: commit změn kolečka po fázi „${faze}“, režim commit-only.${bezpecnostniOpravy(secOpravy)} Jeden commit na vize větvi se zprávou „${zprava}“ se zbylými změnami kolečka (kód, testy, docs/e2e/${JMENO}.md, docs/journal.md, docs/follow-ups.md, docs/vize-spory.md). docs/reviews/ a markery jsou gitignorované. Když pracovní strom nemá co commitnout, necommituj a vrať stav commit-only, hash HEAD a duvod „beze změn“. Nenasazuj. Po commitu zkontroluj git status a netrackované soubory kolečka jmenuj v návratu.${obnovaVeta(ph, true)}`,
  { label: `commit:kolečko:${faze}`, phase: ph, agentType: 'dev-pipeline:deploy', schema: DEPLOY, ...M.sonM }).then(d => bezSlotuJakoSelhani(d, false))

// Kolečko zapisuje nasazení jako stavba (1.6.0): bez zápisu bral další deploy bázi diffu z posledního zápisu řezu a řez 11 v běhu
// web-rijen nasadil API a admin znovu.
const zapisNasazeni = `${cwd}/docs/e2e/${JMENO}-nasazeni.md`
// Odklad nasazení (1.7.0, shodně s blokem stavby a deploy.md): stav odlozeno s časem nejdriv místo čekání přes noc nebo infra selhání.
// Práh odkladu ~60 minut (1.12.0, spec Q1, jako ve stavbě): kratší okno nebo podmínku přečká agent deploye smyčkou.
const ODKLAD = 'Nese-li runbook, pokyn majitele nebo zadání zakázané okno nebo podmínku nasazení, ověř je jako první, před commitem; když nic takového nenesou, nic o tom nevracej ani nezapisuj. Když podle nich nasazení nesmí proběhnout dřív než za ~60 minut (včetně rezervy okna), nic necommituj ani nenasazuj a vrať stav odlozeno s nejdriv (ISO 8601 s časovou zónou) a duvod; commit vrať, jen když už existuje. Odklad není infra selhání; okno nebo podmínku, které i s rezervou skončí do ~60 minut, přečkej čekací smyčkou.'
// Jediná cesta k build verzi po bráně (1.11.0, spec A2, jako ve stavbě): sed měnil strom a marker přestal sedět, git commit pak pustil plnou suitu znovu.
const ZVEDNI = `Build verzi zvedni jen příkazem \`bash ${a.plugin_root ? `${a.plugin_root}/scripts/verify-marker.sh` : 'scripts/verify-marker.sh pluginu dev-pipeline'} --zvedni ${cwd} <soubor> <stará> <nová>\`, nikdy sedem: přenese marker zelené brány.`
// Nasazení na zkušební slot (projekt se slotem, jen když kolečko opravdu nasazuje): slot si agent bere jako první krok skriptem
// dalkove.py, jediným místem volby slotu; po nasazeních staveb hlásí nástroj projektu slot jako obsazený tímto během a skript ho pozná
// jako náš. Brána nasazení projektu chce čistý strom a počítá i nesledované soubory, proto commit kolečka bere celé docs/.
const SLOT_VEZMI = ` V projektu se zkušebním slotem jde nasazení kolečka na slot: produkce se nedotýkej, větev do ${base} neslučuj a příkaz nasazení z runbooku spouštěj výhradně s prostředím slotu. Dřív než cokoli jiného (před oknem i commitem) pusť mimo sandbox \`${dalkove} slot vezmi ${cwd} --nasazeni\`. Při kódu 0 vypíše řádek „slot: <jméno> …“ a adresy slotu: slot patří tomuto běhu, i když ho nástroj projektu vede jako obsazený (obsadily ho stavby téhož běhu), a jeho jméno vrať v poli slot. Při kódu 4 běh slot nemá (žádný volný, nebo držený slot nese cizí commit): necommituj, nenasazuj a vrať stav bez-slotu s posledním řádkem výstupu v duvod. Při kódu 5 s posledním řádkem „srovnat-main: …“ slot běh drží, ale větvi chybí hlavní větev, do které se mezitím povýšil jiný běh, a brána projektu by nasazení odmítla: zbylé změny commitni podle zadání, nic nenasazuj, zápis nasazení nepiš a vrať stav srovnat-main s hashem v commit a tím řádkem v duvod; stejně skonči, když větev bez hlavní větve odmítne až příkaz nasazení. Při kódu 2 (stav slotu nejde přečíst), při jakémkoli jiném kódu, pádu skriptu nebo výstupu bez řádku „slot:“ necommituj, nenasazuj a vrať failed s infra: true, infra_trida: clovek a výstupem příkazu v duvod.`
const SLOT_STROM = ' Brána nasazení na slot počítá i nesledované soubory a strom musí zůstat čistý po celé nasazení: do commitu kolečka vezmi celé docs/ včetně rozpracovaných dokumentů řezů a před příkazem nasazení ověř prázdný `git status --porcelain`. Dokud nasazení běží, do stromu nepiš a zápis nasazení napiš až po posledním příkazu nasazení. Když příkaz nasazení skončí na změně stromu, která je jen v docs/, commitni ji zprávou „docs: dokumenty běhu“ a nasazení pusť znovu, nejvýš dvakrát. Poslední řádek příkazu nasazení a řádek zkoušky kritických cest opiš do zápisu nasazení doslova.'
const KONTROLA_MA_DOKLAD = ` Celou kontrolu projektu (\`${kontrolaProjektu}\`) pustila brána nad týmž stromem a doklad zapsala: znovu ji nepouštěj. Jen když nasazovací příkaz doklad pro commit odmítne, pusť ji jednou nad commitem a do health napiš řádek „kontrola znovu: <proč doklad neseděl>“.`
const deploy = (k, pozn, secOpravy, noveKroky = []) => runSePredavkou(`${ramec}

Úkol: nasazení kolečka (běh ${k}).${maSlot ? SLOT_VEZMI : ''}${bezpecnostniOpravy(secOpravy)} Po kontrole okna (níž) commit zbylých změn na vize větvi, když nějaké jsou: „kolecko: ${pozn}“. ${ZVEDNI} ${!runtimeDopad ? 'Projekt nasazuje uživatel: skonči commitem (nebo hashem HEAD při stromu beze změn), stav commit-only.' : `Deploy podle deploy konfigurace projektu${runbook ? ` (runbook: ${runbook})` : ' (sekce Deploy v CLAUDE.md projektu nebo docs/deploy.md)'}: marker docs/.deploy-unlocked vytvoř samostatným příkazem před deployem, počkej na terminální stav platformy (SUCCESS/FAILED/CRASHED) a vrať dva nezávislé doklady, že běží.${maSlot ? SLOT_STROM : ''}${kontrolaProjektu ? KONTROLA_MA_DOKLAD : ''} Cíle nasazení urči podle mapy cesta → cíl z runbooku nad změnami od báze (git diff --name-only <báze>..HEAD), nikdy podle diffu jednoho commitu: báze je poslední commit se zprávou „zápis nasazení“ (git log --first-parent --grep 'zápis nasazení' -1 --format=%H, bez nálezu totéž bez --first-parent), když žádný není, git merge-base HEAD ${base}. Pravidlo git diff --stat <báze>..HEAD -- apps packages s importy změněných balíčků je jen záloha pro runbook bez mapy. Do cílů zahrň i ty, které nasadily stavby tohoto běhu (zápisy nasazení řezů ${cwd}/docs/e2e/rez-*-nasazeni*.md, řádky „příkaz:“): cíl ze zápisu, jehož cest se diff od báze dotkl, nasaď taky. Nasaď každý cíl, kterého se diff dotkl (i ten, který řez nenasadil), příkazem z runbooku i s prostředím a přepínači, které předepisuje, a pole health začni řádkem „aplikace: <app>@<verze nebo deployment id> nasazeno | <app> nenasazeno (<důvod z diffu>) | …“. Po nasazení pořiď u každého cíle doklad prostředí, který předepisuje runbook (cíl běží v prostředí, které runbook jmenuje), a uveď ho v health; doklad, který nesedí, je failed s důvodem. Zkoušku kritických cest pouští nasazovací příkaz projektu sám před přepnutím provozu: sám ji nepouštěj, její výsledek opiš z výstupu příkazu podle runbooku do kriticke_cesty (stav prosly, selhaly nebo neuplne, v detail počet cest a první selhaná nebo nezměřená) a do zápisu nasazení řádkem „Kritické cesty: prošly | selhaly | neúplné | nepouští se (<aplikace>) | projekt nemá“ s detailem. Stav prosly vrať jen tehdy, když ho řádek zkoušky ve výstupu příkazu uvádí; neuplne znamená, že zkouška neprošla všechny cesty. Nasazuješ-li jen aplikace, u kterých ji nasazovací příkaz podle runbooku nepouští, vrať stav nepousti-se a v detail jejich jména. Když projekt zkoušku nemá nebo ji nasazovací příkaz nepustil, vrať stav projekt-nema a v detail napiš, co ve výstupu chybí. Zkouška, která selhala nebo je neúplná, je failed bez infra.${kritickeSeznam ? ` Seznam kritických cest projektu: ${kritickeSeznam}.` : ''} Zápis nasazení kolečka (čas, commit, co se nasadilo, u každého cíle řádek „příkaz: <příkaz doslova, jak jsi ho spustil>“ s hodnotou tajemství nahrazenou jménem proměnné, řádek kritických cest, doklady; další nasazení kolečka připiš pod předchozí) zapiš do ${zapisNasazeni} a commitni ho samostatně zprávou „kolecko: zápis nasazení“ až po commitu kolečka; vrať report_path, commit_zapisu a příkazy po cílech v prikazy. Do zápisu přidej řádek „Dveře: jednosměrné | obousměrné · Dosah: <web | admin | data | zóna | platforma>“ (jednosměrné, když nasazení nese migraci, zápis podle Povolení, odeslání zprávy, mazání nebo cokoli, co jeden revert nevrátí) a totéž vrať v dvere a dosah.${noveKroky.length ? ` Oprava po E2E vyžaduje nový krok po nasazení s oporou v Povolení: ${spojCele(noveKroky.map(kr => `${kr.krok} (důvod: ${kr.duvod}; opora: ${kr.opora})`))}; proveď ho po nasazení v účelu a hranicích citované opory a uveď ho v zápisu nasazení.` : ''} ${CERSTVA_ROZHODNUTI} Pole commit je commit kolečka, ne commit zápisu. Selhání mimo kód kolečka vrať jako failed s infra: true a infra_trida: clovek (přihlášení nebo účet CLI, oprávnění, token, limit tarifu) nebo platforma (pauza nasazení, 5xx, incident na status stránce platformy; důkaz citací v duvod). ${deployOkno ? `Zakázané okno nasazení: ${deployOkno}; když do něj spadáš, počkej do jeho konce a ještě 10 minut rezervy, jen když to celé trvá nejvýš ~60 minut; jinak odklad (níže). ` : ''}${ODKLAD}${appPristup ? ` Pokyny majitele k prostředí a nasazení jsou závazné a mají přednost před skripty repa (skript, který nasazuje jinam nebo jinak, než pokyny říkají, nepoužij nebo doplň o správné parametry): ${appPristup}.` : ''}${hypNasazeni ? ` Pokyny orchestrátora k tomuto nasazení, doslova: „${hypNasazeni}“. Proveď je spolu s runbookem; když odporují runbooku nebo pokynům majitele, mezi nimi nevybírej: nic nenasazuj a vrať failed s infra: true, infra_trida: clovek a důvodem, který jmenuje pokyn i místo, se kterým se rozchází.` : ''}`} Formátovací kontrolu pouštěj jen nad soubory, které commituješ. Nikdy si nedomýšlej postup, který projekt nedokumentuje.${obnovaVeta('Deploy a E2E', true)}`,
  { label: `deploy:kolečko:${k}`, phase: 'Deploy a E2E', agentType: 'dev-pipeline:deploy', schema: DEPLOY, ...M.sonM }).then(normDeploy)

// Živý systém (1.12.0, spec A6, jako ve stavbě): Povolení se dává na účel a hranice, ne na počet zápisů; zápis mimo ně verifikátor neprovede
// a kritérium vrátí jako PASS-částečně, když zbytek dokládá jmenovaný test, jinak jako vadné (otázka pro majitele). Čerstvá rozhodnutí (spec K2): rámec nese rozhodnutí majitele ze startu bloku, agent,
// který smí zapsat do živého systému, je čte ze souboru. Stránka pastí projektu (spec K4): zadání ji jmenuje, jinak ji verifikátor nečte.
const ZIVY_UDRZBA = ' V údržbovém běhu se Povolení nerozšiřuje a otázka pro majitele tu neplatí: takové kritérium nevracej ve vadna_kriteria, vrať ho v jen_testem (kritérium a který zápis Povolení nepokrývá, jednou větou) a do žádného jiného seznamu ho nedávej.'
const sberJenTestem = r => { if (udrzba && r) st.jenTestem.push(...cisty(r.jen_testem).map(x => x.slice(0, 400))); return r }
const CERSTVA_ROZHODNUTI = 'Před prvním zápisem do živého systému přečti pole rozhodnuti_majitele v docs/.run-args.json; novější položka platí a má přednost před zadáním i scénářem.'
const ZIVY_E2E = 'V živém systému zapisuj jen v účelu a hranicích Povolení vize a počet zápisů nehlídej; maž jen to, co běh sám založil, nebo co Povolení jmenuje. Zápis mimo účel nebo hranice neprováděj: kritérium, které ho potřebuje, vrať jako PASS-částečně v castecna_kriteria, když jeho zbytek dokládá jmenovaný test (test jmenuj); jen bez takového testu ho vrať ve vadna_kriteria jako nesplnitelné v prostředí E2E a napiš, který zápis Povolení nepokrývá (otázka pro majitele).'
const ZIVY_SCENARE = 'Zápis do živého systému piš do scénářů jen v účelu a hranicích Povolení citovaného doslova (systém, účet, účel, hranice); strop počtu zápisů do scénářů nepiš.'
const PASTI_CTI = `Stránku pastí ověřování ${cwd}/docs/e2e/pasti.md, když existuje, přečti dřív, než začneš.`
// Sdílené pravidlo čekání na čas (spec 1.7.0 § 1.1, doslova): v běhu sonnet-5-5 napsal autor scénářů kolečka K16 a K17 vědomě jako
// neměřitelná („spustit běh zakazuje Ne-cíl“), ačkoli majitel povolil ruční běhy, aby se nečekalo.
const CEKANI_NA_CAS = '**Čekání na čas.** Kritérium, krok nebo scénář, který potřebuje data vznikající časem (provoz, plánované úlohy, činnost uživatelů, den, noc), změří běh nad daty, která sám vyrobí podle Povolení vize (ruční spuštění, testovací data, kratší okno), hned po nasazení. Na organický čas běh čeká jen tam, kde to vize výslovně vede jako rozhodnutí majitele s odhadem, o kolik hodin se běh prodlouží. Když Povolení výrobu dat nepokrývá, kritérium není „nesplnitelné v prostředí E2E“: je to otázka pro majitele (rozšířit Povolení, nebo čekat).'
// Scénáře srovnání (1.16.0, spec C): chování dotčených řezů už má kritéria, přebírají se z jejich scénářů, nové se nevymýšlejí.
const ZDROJE_SROVNANI = srovnani ? `sloučení ${srovnani.commit}, soubory změněné oběma stranami (${spolecneText || 'žádné'}) a scénáře dotčených řezů ${srovnani.rezy.map(r => `docs/e2e/${r === 'kolecko' ? r : `rez-${r}`}.md`).join(', ') || '(žádné, piš smoke průchod do 5 kritérií nad plochami těch souborů)'}` : ''
const POKRYJ_SROVNANI = 'Měří se, že sloučení nerozbilo chování téhle vize: ze scénářů dotčených řezů převezmi kritéria, jejichž plocha nebo data stojí na změněných souborech (po přečíslování migrací hlavní průchod každého řezu), text i postup měření nech a na konec kritéria připiš původ („z rez-05 AK3“); zdroj, který dřívější měření spotřebovalo, nahraď novým podle Povolení. Nejvýš 20 kritérií.'
const sestavE2E = () => runSePredavkou(`${ramec}

Úkol: ${jenKriteria.length ? `obnova přeměřuje jen vybraná kritéria podle značek, scénáře z minulého kola platí: soubor ${e2ePath} nepřepisuj ani nepřečíslovávej, jen z něj vrať kriterii a e2e_sekce. Když soubor chybí, ` : ''}sestav E2E scénáře kolečka do ${e2ePath}. Zdroje: ${srovnani ? ZDROJE_SROVNANI : `commity kolečka (\`git log ${base}..HEAD --oneline\`, commity se zprávou „kolecko:“ a „fix(security):“ od začátku kolečka) s jejich \`--stat\`, reporty ${cisty(st.reports).slice(-8).join(', ') || 'kolečka'} (jen sekce opravených nálezů) a tail docs/journal.md`}. Pravidla kritérií podle ${a.plugin_root ? `${a.plugin_root}/agents/prd.md` : 'agenta prd pluginu dev-pipeline'} (v sekci Co PRD obsahuje odrážka Akceptační kritéria, a sekce E2E scénáře): každé kritérium na viditelném chování, záporné kritérium jmenuje šev, u čísel dotaz k přepočtu místo holé hodnoty, žádné výčty jmen souborů ani opsaná čísla, žádné kritérium závislé na commitu. ${srovnani ? POKRYJ_SROVNANI : `Pokryj: každou opravu kolečka s dopadem na uživatele nebo data (regrese) a smoke průchod ploch, ${udrzba ? 'kterých se dotkly opravy tohoto běhu (commity kolečka)' : 'kterých se vize dotkla (z journalu)'}, nejvýš 20 kritérií. Když kolečko nezměnilo kód, napiš jen smoke průchod do 5 kritérií.`} Kritéria čísluj AK1, AK2 … (nikdy K: K jsou části řezu) a každé začni názvem do 6 slov: „**AKn Název.** …“. Rozděl je do sekcí nadpisem ## po plochách a sekce vrať v e2e_sekce s počtem kritérií a odhadem doba_min, u sekce s čekáním i cekani_min, u sekce, kterou nejde měřit souběžně, bez_soubehu, a oblasti. ${CEKANI_NA_CAS} Povolení si přečti ze sekce „Mantinely a Povolení“ vize ${a.vize}. ${ZIVY_SCENARE} Kritérium nad populací, která vzniká časem (běhy plánovaných úloh, provoz, činnost uživatelů), buď vyrobí ve scénáři přípravný krok po nasazení kolečka ručním během podle Povolení (citace Povolení, počet běhů, odhad doby), nebo ho nenapiš a vrať ${udrzba ? 'v jen_testem' : 'v rozhodnuti s důvodem'}; za neměřitelné ho nikdy nepiš.${maSlot ? ' Nasazeno je na zkušebním slotu, ne na produkci: scénáře piš proti slotu a jeho adresu do nich nepiš napevno (verifikátor si ji zjistí); krok, který smí proběhnout až na produkci, do scénářů nepatří.' : ''}${udrzba ? ' Údržbový běh Povolení nerozšiřuje a majitele se na ně neptá, proto tu otázka pro majitele neplatí: kritérium, jehož živé změření by potřebovalo zápis nebo výrobu dat mimo Povolení dokumentu údržby, do scénářů nepiš, nevracej ho v rozhodnuti a vrať ho v jen_testem (kritérium a proč, jednou větou); jeho opravu dokládá jen test.' : ''} Nic jiného needituj.`,
  { label: 'e2e-scénáře:kolečko', phase: 'Deploy a E2E', agentType: 'general-purpose', schema: SESTAV, ...M.opusM })

// Skupiny sekcí (1.11.0, spec G1, jako ve stavbě): sekce s odhadem doby od nejdelší do skupin s cílem ~20 min a nejvýš 12 kritérii; sekce bez
// souběhu jdou jednou skupinou sama až po ostatních; bez odhadů hladově podle počtu. Kolik skupin, tolik souběžných verifikátorů.
const PISMENA = 'abcdefghijklmnopqrstuvwxyz'
const CIL_SKUPINY_MIN = 20
let e2eSekce = [], e2eSkupiny = [], e2eBezSoubehu = -1
const e2eZelene = new Map()
const nastavSkupiny = (xs, kriteria) => {
  const cislo = v => v != null && v !== '' && Number.isFinite(Number(v)) ? Math.max(0, Number(v)) : null
  e2eSekce = (Array.isArray(xs) ? xs : []).map(x => {
    if (!x || typeof x !== 'object') return { nazev: S(x).trim(), kriterii: null, doba: null, bezSoubehu: false, oblasti: [] }
    const k = cislo(x.kriterii)
    return { nazev: S(x.nazev).trim(), kriterii: k == null ? null : Math.floor(k), doba: cislo(x.doba_min), cekani: cislo(x.cekani_min), bezSoubehu: x.bez_soubehu === true, oblasti: cisty(x.oblasti).map(o => o.toLowerCase()) }
  }).filter(s => s.nazev).slice(0, 26)
  e2eBezSoubehu = -1
  // Sekce nepokrývají všechna kritéria: skupiny by měřily jen vyjmenované sekce, zbytek by nikdo nezměřil. Měří jeden verifikátor celý soubor.
  const soucetKriterii = e2eSekce.reduce((n, s) => n + (s.kriterii || 0), 0)
  const neuplne = e2eSekce.every(s => s.kriterii != null) && Number(kriteria) > soucetKriterii
  if (neuplne) log(`E2E sekce pokrývají ${soucetKriterii} z ${Number(kriteria)} kritérií: měří jeden verifikátor celý soubor`)
  e2eSkupiny = (() => {
    if (e2eSekce.length < 2 || neuplne) return []
    if (e2eSekce.every(s => s.kriterii != null) && e2eSekce.some(s => s.doba != null || s.bezSoubehu)) {
      const out = []
      const doba = s => s.doba || 0
      const bez = e2eSekce.filter(s => s.bezSoubehu)
      if (bez.length) out.push({ sekce: bez.map(s => s.nazev), doba: bez.reduce((n, s) => n + doba(s), 0), kriterii: bez.reduce((n, s) => n + s.kriterii, 0), pevna: true })
      for (const s of e2eSekce.filter(x => !x.bezSoubehu).sort((x, y) => doba(y) - doba(x))) {
        const g = out.filter(x => !x.pevna && x.doba + doba(s) <= CIL_SKUPINY_MIN && x.kriterii + s.kriterii <= 12).sort((x, y) => x.doba - y.doba)[0]
        if (g) { g.sekce.push(s.nazev); g.doba += doba(s); g.kriterii += s.kriterii }
        else out.push({ sekce: [s.nazev], doba: doba(s), kriterii: s.kriterii })
      }
      if (out.length < 2) return []
      const serazene = out.sort((x, y) => y.doba - x.doba)
      e2eBezSoubehu = serazene.findIndex(g => g.pevna)
      return serazene.map(g => g.sekce)
    }
    if (e2eSekce.some(s => s.kriterii == null)) {
      if ((Number(kriteria) || 0) <= 12) return []
      const pul = Math.ceil(e2eSekce.length / 2)
      return [e2eSekce.slice(0, pul), e2eSekce.slice(pul)].map(g => g.map(s => s.nazev))
    }
    const out = []
    let cur = null
    for (const s of e2eSekce) {
      if (s.kriterii > 12) { out.push({ sekce: [s.nazev], soucet: s.kriterii }); cur = null }
      else if (cur && cur.soucet + s.kriterii <= 12) { cur.sekce.push(s.nazev); cur.soucet += s.kriterii }
      else { cur = { sekce: [s.nazev], soucet: s.kriterii }; out.push(cur) }
    }
    return out.length >= 2 ? [...out].sort((x, y) => y.soucet - x.soucet).map(g => g.sekce) : []
  })()
}
// Přenos sekcí (spec G2): v kole, které přeměřuje všechna kritéria, se skupina mimo opravu se zeleným kolem 1 nepouští.
const protina = (oblastiSekce, oprava) => oblastiSekce.some(o => [...oprava].some(t => t === o || t.startsWith(o) || o.startsWith(t)))
// Oblast musí být cesta: modul („web“) proti cestě opravy nic neprotne a skupina by se přenesla bez přeměření. Po kolečku žádná kontrola není.
const oblastJeCesta = o => o.includes('/') || /\.\w+$/.test(o)
const skupinyKPrenosu = oprava => {
  const out = new Set()
  if (!oprava.size || e2eSkupiny.length < 2) return out
  e2eSkupiny.forEach((sekce, i) => {
    const s = sekce.map(n => e2eSekce.find(x => x.nazev === n)).filter(Boolean)
    if (s.length === sekce.length && s.every(x => x.oblasti.length && x.oblasti.every(oblastJeCesta)) && !s.some(x => protina(x.oblasti, oprava)) && e2eZelene.has(i)) out.add(i)
  })
  return out
}
// Počty E2E ze seznamů (spec I2, I3, jako ve stavbě): každé kritérium (klicKrit) má jeden verdikt, mezi seznamy vyhrává horší a čísla
// verifikátora jdou jen do logu rozdílu. bez_verdiktu = kritéria, jejichž FAIL kolečko vyjmulo (krok mimo Povolení): čekají na majitele,
// do celkem patří, do pass ne.
const failText = x => typeof x === 'string' ? x : x && typeof x === 'object' && S(x.kriterium).trim() ? `${S(x.kriterium).trim()}${S(x.selhani).trim() ? `: ${S(x.selhani).trim()}` : ''}` : ''
// Seznamy se zapisují od nejslabšího verdiktu k nejsilnějšímu a pozdější zápis přepisuje: kritérium ve dvou seznamech má horší verdikt
// (fail > vadné > prostředí > částečně > pass > bez verdiktu).
const mapaE2E = e => {
  const m = new Map()
  const pridej = (xs, verdikt, text = x => x) => { for (const x of (Array.isArray(xs) ? xs : [])) { const k = klicKrit(text(x)); if (k) m.set(k, verdikt) } }
  pridej(e.bez_verdiktu, 'otazka'); pridej(e.pass_kriteria, 'pass'); pridej(e.castecna_kriteria, 'castecne')
  pridej(e.prostredi, 'prostredi', x => x && x.kriterium); pridej(e.vadna_kriteria, 'vadne'); pridej(e.fail_kriteria, 'fail', failText)
  return m
}
const pocetVerdiktu = (m, v) => [...m.values()].filter(x => x === v).length
// Dvě čísla seznamy nenesou a berou se z návratu verifikátora, jednou a dřív, než blok seznamy upraví: FAIL bez jmen (fail nad počet
// jmenovaných; kolo 2 pak měří všechna) a PASS bez jmen (návrat bez pass_kriteria, nebo prázdný seznam při hlášeném pass: celkem je
// od verifikátora a pass je zbytek po ostatních seznamech).
// FAIL bez jmen se odečítá od počtu jmenovaných položek, ne různých značek: dvě selhání téhož kritéria (dvě sekce) nejsou FAIL bez jména
// a kolo 2 se kvůli nim nemá rozšířit na všechna kritéria (review N4).
const bezJmenE2E = e => {
  if (e.fail_bez_jmen != null && e.pass_bez_jmen != null) return e
  const m = mapaE2E(e)
  const failBez = Math.max(0, (Number(e.fail) || 0) - (Array.isArray(e.fail_kriteria) ? e.fail_kriteria : []).filter(x => klicKrit(failText(x))).length)
  const bezSeznamu = !Array.isArray(e.pass_kriteria) || (!e.pass_kriteria.length && Number(e.pass) > 0)
  return Object.assign(e, { fail_bez_jmen: failBez, pass_bez_jmen: bezSeznamu ? Math.max(0, (Number(e.celkem) || 0) - m.size - failBez) : 0 })
}
const bezDuplicitKrit = xs => { const v = new Map(); for (const x of cisty(xs)) v.set(klicKrit(x), x); return [...v.values()] }
// Přepočítá celkem, pass, castecne a fail ze seznamů; castecna_kriteria a pass_kriteria nechá bez duplicit a jen s kritérii, kterým verdikt
// zůstal. S kdo zaloguje rozdíl proti číslům verifikátora (jen u návratu, který blok ještě nepočítal).
const spoctiE2E = (e, kdo = '') => {
  const hlaseno = kdo && !e.spocteno ? ['celkem', 'pass', 'castecne', 'fail'].map(f => [f, Number(e[f]) || 0]) : []
  bezJmenE2E(e)
  const m = mapaE2E(e)
  const pocty = { celkem: m.size + e.fail_bez_jmen + e.pass_bez_jmen, pass: pocetVerdiktu(m, 'pass') + e.pass_bez_jmen, castecne: pocetVerdiktu(m, 'castecne'), fail: pocetVerdiktu(m, 'fail') + e.fail_bez_jmen }
  const rozdil = hlaseno.filter(([f, n]) => n !== pocty[f]).map(([f, n]) => `${f} ${n}, seznamy ${pocty[f]}`)
  if (rozdil.length) log(`${kdo}: čísla verifikátora nesedí se seznamy kritérií (${rozdil.join('; ')}); platí seznamy`)
  if (hlaseno.length && e.pass_bez_jmen) log(`${kdo}: návrat bez pass_kriteria, ${e.pass_bez_jmen} PASS bez jmen podle čísla celkem`)
  const jen = (xs, verdikt) => bezDuplicitKrit(xs).filter(x => m.get(klicKrit(x)) === verdikt)
  return Object.assign(e, pocty, { castecna_kriteria: jen(e.castecna_kriteria, 'castecne'), ...(Array.isArray(e.pass_kriteria) ? { pass_kriteria: jen(e.pass_kriteria, 'pass') } : {}), spocteno: true })
}
// Každý návrat se spočítá zvlášť (log rozdílu, FAIL a PASS bez jmen); kritérium jmenované dvěma skupinami se počítá jednou, s horším verdiktem.
const mergeE2E = (parts, report, kdo = 'E2E') => {
  const ps = parts.filter(Boolean)
  if (!ps.length) return null
  const sp = parts.map((p, i) => p ? spoctiE2E({ ...p }, p.preneseno ? '' : `${kdo} verifikátor ${PISMENA[i]}`) : null).filter(Boolean)
  const sum = f => sp.reduce((n, p) => n + (Number(p[f]) || 0), 0)
  const cat = f => ps.flatMap(p => p[f] || [])
  return spoctiE2E({ vysledek: 'fail', fail_bez_jmen: sum('fail_bez_jmen'), pass_bez_jmen: sum('pass_bez_jmen'), spocteno: true,
    fail_kriteria: cat('fail_kriteria'), castecna_kriteria: cat('castecna_kriteria'), pass_kriteria: cat('pass_kriteria'), vadna_kriteria: cat('vadna_kriteria'), prostredi: cat('prostredi'), citelnost: cat('citelnost'),
    zavazne_mimo_ak: cat('zavazne_mimo_ak'), kosmeticke: cat('kosmeticke'), report_path: report, prostredi_nasazeni: ps.map(vadaNasazeni).filter(Boolean).join(' | ') })
}
const e2eZeleny = r => !!r && (Number(r.fail) || 0) === 0 && !(r.fail_kriteria || []).length && !vadaNasazeni(r)
const e2e = async (k, o = {}) => {
  if (!runtimeDopad) return e2eKriteriaKolecka(k)
  if (!o.fail && !o.jen && e2eSkupiny.length >= 2) {
    const pocet = e2eSkupiny.length
    const prenos = o.prenos || new Set()
    const skupina = (i, samostatne) => e2eProhlizec(k, { cast: PISMENA[i], sekce: e2eSkupiny[i], pocet, samostatne, report: rep('e2e', k, PISMENA[i]) })
    const vys = await parallel(e2eSkupiny.map((_, i) => i === e2eBezSoubehu || prenos.has(i) ? null : () => skupina(i, false)).filter(Boolean))
    for (let i = 0; i < pocet; i++) if (i === e2eBezSoubehu || prenos.has(i)) vys.splice(i, 0, null)
    if (e2eBezSoubehu >= 0 && !prenos.has(e2eBezSoubehu)) vys[e2eBezSoubehu] = await skupina(e2eBezSoubehu, true)
    for (const i of prenos) vys[i] = { ...e2eZelene.get(i), preneseno: true }
    for (let i = 0; i < pocet; i++) {
      if (vys[i]) continue
      log(`E2E ${k}: verifikátor ${PISMENA[i]} nevrátil výsledek, pouštím ho ještě jednou samostatně`)
      vys[i] = await skupina(i, true)
    }
    const chybi = e2eSkupiny.map((_, i) => i).filter(i => !vys[i])
    if (chybi.length) return { chybi: chybi.map(i => nic(`e2e:kolečko:${k}:${PISMENA[i]}`, `verifikátor ${PISMENA[i]}`)).join('; ') }
    vys.forEach((r, i) => { if (!r.preneseno && e2eZeleny(r)) e2eZelene.set(i, r) })
    return { ...mergeE2E(vys, vys.map(x => x.report_path).filter(Boolean).join(' + '), `E2E ${k}`), prenesene_sekce: [...prenos].flatMap(i => e2eSkupiny[i]) }
  }
  return e2eProhlizec(k, { ...o, report: o.report || rep('e2e', k) })
}
const e2eNic = (x, k) => x && !x.chybi ? '' : x ? x.chybi : nic(`${runtimeDopad ? 'e2e' : 'kriteria'}:kolečko:${k}`, 'verifikátor')
// E2E v projektu se slotem (jako ve stavbě): měří se proti adresám slotu, které vypíše skript dalkove.py, a verifikátor pořizuje snímky
// „před“ (produkce) a „po“ (slot) do gitignorované složky projektu; hlášení přikládá jen soubory uvnitř projektu.
const slotE2E = o => !maSlot ? '' : ` Nasazeno je na zkušebním slotu, ne na produkci: scénáře měř proti adresám slotu. Který slot běh drží a jeho adresy řekne \`${dalkove} slot stav ${cwd}\`; přístupovou bránou slotu projdeš podle CLAUDE.md projektu a pokynů k přístupu v tomto zadání. Pro hlášení pořiď snímky: u každé stránky${o.sekce ? ' svých sekcí' : ''}, kterou opravy kolečka viditelně mění, snímek „před“ z produkce (jen čtení, nic tam neměň) a „po“ ze slotu; desktop vždy, mobil jen kde se vzhled mění. Soubory PNG ulož do ${cwd}/docs/.dalkove/snimky/${JMENO}/ se jménem <stránka>-<pred|po>-<desktop|mobil>.png (sem, ne do scratchpadu) a vrať je v snimky (cesta od kořene projektu, popis, strana, zarizeni). Bez viditelné změny snímky nepořizuj.${o.fail ? ' V kole 2 foť znovu jen „po“ u stránek, které přeměřuješ; ostatní snímky kola 1 platí.' : ''}`
// Session agent-browser jsou společné celému počítači: dva běhy v různých pracovních složkách si s vlastním jménem okna neberou.
const SLUG_VIZE = S(a.vize).trim().replace(/^.*\//, '').replace(/\.md$/, '').slice(0, 40)
const prohlizecVeta = o => ` Prohlížeč: každé volání \`agent-browser --session ${SLUG_VIZE}-kol${o.sekce ? `-${o.cast}` : ''}\`.`
const e2eProhlizec = (k, o) => runSePredavkou(`${ramec}

Úkol: E2E verifikace kolečka, kolo ${k}${o.sekce ? ` (verifikátor ${o.cast} z ${o.pocet}${o.samostatne ? '' : ' souběžných'})` : ''}: projdi scénáře z ${e2ePath} proti běžící aplikaci${appPristup ? ` (přístup: ${appPristup})` : ' (přístup podle CLAUDE.md projektu)'}${o.sekce ? `, ale VÝHRADNĚ sekce: ${o.sekce.join(' | ')}; ${o.samostatne ? 'ostatní sekce už ověřili ostatní verifikátoři a nad aplikací teď běžíš sám' : 'ostatní verifikátoři souběžně ověřují ostatní sekce nad touž aplikací'}, do jejich dat nesahej` : ''}${o.jen ? `. Obnova: přeměř VÝHRADNĚ tato kritéria: ${o.jen.join(' | ')}; ostatní verdikty se přebírají z minulého kola, jejich plochy neměř a do seznamů kritérií dej jen přeměřená` : ''}${o.fail ? `. Kolo 2 po opravě: přeměř VÝHRADNĚ kritéria, která v kole 1 selhala: ${o.fail.join(' | ')}; u ostatních jen ověř, že se jejich plocha načte bez chyby (smoke), verdikty z kola 1 nepřeměřuj a do seznamů kritérií dej jen přeměřená; smoke selhání vrať ve fail_kriteria s předponou „smoke:“` : ''}, verdikt per kritérium PASS / PASS-částečně / FAIL s důkazy do reportu ${o.report}. ${PASTI_CTI}${prohlizecVeta(o)}${slotE2E(o)} Neověřuješ kód: nezakládej worktree, nic neinstaluj, nespouštěj testy ani typecheck. Prohlížeč bez okna (bez --headed), na konci agent-browser close. Nasazení není tvoje fáze: nic nenasazuješ a handoff nečteš; když nasazená revize není commit kolečka (shodu uznej i u pozdějšího commitu, který od něj mění jen docs/${maSlot ? ', nebo ho sloučil s hlavní větví' : ''}) nebo přihlášení nefunguje, vrať to v prostredi_nasazeni a kritéria neměř. Čísla přepočítej sám dotazem ze scénáře, nikdy je nepřebírej z journalu ani z reportů. Kritérium, které nejde poctivě vyhodnotit (nesplnitelné v prostředí E2E, koliduje s jiným kritériem nebo Ne-cílem vize, nález je předřezový a mimo rozsah), dej do vadna_kriteria s dokladem druhu; do fail ho nepočítej. Kritérium, jehož měření nejde provést kvůli prostředí (nestálá síť, chyba cizí služby, měřicí stanoviště je tento stroj proti produkci), vrať hned v tomto kole v prostredi s důkazem a návrhem (odkud měřit, nebo přijmout), ne jako FAIL. Vadu čitelnosti, která kritérium neshazuje, vrať v citelnost, ne jako FAIL. Každé změřené kritérium vrať v právě jednom seznamu (pass_kriteria jen značky, částečná, FAIL, vadná, prostředí), počty z nich skládá blok; závažné nálezy mimo kritéria (bezpečnost, data) vrať zvlášť od kosmetických. ${ZIVY_E2E}${udrzba ? ZIVY_UDRZBA : ''} ${CERSTVA_ROZHODNUTI} Testovací data s prefixem ${o.sekce ? `[E2E-${o.cast}]` : '[E2E]'}, po sobě ukliď.${hypotezaText(o.sekce ? 'co se týká tvých sekcí, změř jako první a výsledek dej do reportu:' : 'změř je jako první a výsledek dej do reportu:')}${obnovaVeta('Deploy a E2E')}`,
  { label: `e2e:kolečko:${k}${o.sekce ? `:${o.cast}` : ''}`, phase: 'Deploy a E2E', agentType: 'dev-pipeline:e2e-verifier', schema: E2E, ...M.opusM }).then(sberJenTestem).then(r => sberSnimku(r, `E2E ${k}${o.sekce ? ` verifikátor ${o.cast}` : ''}`))
const e2eKriteriaKolecka = k => runSePredavkou(`${ramec}

Úkol: kolečko nemá runtime dopad (projekt nasazuje uživatel). Projdi kritéria z ${e2ePath} bod po bodu a každé dolož konkrétním důkazem (výstup příkazu, existence a obsah souboru, spuštěný test), verdikt per kritérium do ${rep('e2e', k)}. Kritérium, které nejde poctivě vyhodnotit, dej do vadna_kriteria s dokladem druhu, do fail ho nepočítej. Dočasné artefakty po sobě ukliď, pracovní strom nech čistý. Každé kritérium vrať v právě jednom seznamu (pass_kriteria jen značky, částečná, FAIL, vadná), počty z nich skládá blok.${hypotezaText('dolož je jako první a výsledek dej do reportu:')}${obnovaVeta('Deploy a E2E')}`,
  { label: `kriteria:kolečko:${k}`, phase: 'Deploy a E2E', agentType: 'general-purpose', schema: E2E, ...M.opusM })
const e2eMinule = () => runSePredavkou(`${ramec}

Úkol: stav minulého kola E2E kolečka (nic neměníš a nic nepřeměřuješ): přečti všechny reporty v ${cwd}/docs/reviews/${JMENO}-e2e-*.md (všechna kola a skupiny; kolo 2 a obnova přeměřují jen část kritérií) a vrať u každého kritéria jeho poslední verdikt napříč koly, u jiného než pass i popis jednou větou, a závažné a kosmetické nálezy mimo kritéria. Bez reportu vrať prázdné kriteria.${obnovaVeta('Deploy a E2E')}`,
  { label: 'e2e-stav:kolečko', phase: 'Deploy a E2E', agentType: 'general-purpose', schema: E2E_MINULE, ...M.sonL })

const fixE2E = (e, k) => runSePredavkou(`${ramec}

Úkol: E2E kolečka selhalo (kolo ${k}): report ${e.report_path}, FAIL kritéria: ${(e.fail_kriteria || []).join(' | ') || `${e.fail} bez jmen, viz report`}. Každý nález je hypotéza: reprodukuj, oprav příčinu, testy a typecheck zelené. Operaci nad platformou nebo živým systémem, kterou oprava vyžaduje a scénář ji nejmenuje, sám neprováděj ani nepřipravuj v konfiguraci: vrať ji v novy_krok_po_nasazeni s důvodem, kritériem a oporou (doslovná citace Povolení vize nebo rozhodnutí majitele, do jehož účelu a hranic krok spadá; počet zápisů oporu neruší, krok mimo účel nebo hranice nech bez opory a rozhodne o něm majitel). ${CERSTVA_ROZHODNUTI} Necommituj, commit a deploy dělá další krok.${standardy}`,
  { label: `fix-e2e:kolečko:${k}`, phase: 'Deploy a E2E', agentType: 'dev-pipeline:fix', schema: FIX, ...M.opusM })

// Jedno kolo review nad diffem opravy po E2E (1.11.0, spec F1, jako ve stavbě): mez řádků není. Blokující opraví jedna vlna oprav, ostatní jdou
// do follow-ups; bez výsledku jde oprava dál a follow-up to řekne.
const secPoE2E = []
const reviewPoE2E = (f, co, stitek) => runSePredavkou(`${ramec}

Úkol: code-review ${co} kolečka. Rozsah: VÝHRADNĚ změny opravy: ${cisty(f.zmenena_mista).join(' | ') || 'viz pracovní strom (git diff proti poslednímu commitu)'}; nový soubor posuď celý, co prošlo review kolečka, znovu nekontroluj. Report do ${rep('code-review', stitek)}. ${ZADANI_REVIEW}${standardy}`,
  { label: `review:kolečko:${stitek}`, phase: 'Deploy a E2E', agentType: 'dev-pipeline:code-review', schema: REVIEW, ...M.opusH })
const revizeOpravy = async (f, co, stitek) => {
  const re = await reviewPoE2E(f, co, stitek)
  if (!re) {
    log(`review ${co} nevrátilo výsledek; oprava jde dál bez review a follow-ups to nesou`)
    st.follow_ups.push(`[kolečko · review] [oprava] ${co}: review nevrátilo výsledek, oprava šla bez review (${cisty(f.zmenena_mista).slice(0, 4).join('; ')})`)
    return false
  }
  if (re.report_path) st.reports.push(re.report_path)
  log(`review ${co}: ${re.nalezu} nálezů, ${re.blokujicich} blokujících`)
  const bal = re.blokujicich > 0 ? balickyZ(re) : []
  // Blokující nález, který oprava nevyřešila (fix bez výsledku, neopravený, blokující bez balíčku), nesmí zůstat jen v gitignorovaném reportu.
  const neopraveno = ktere => {
    log(`review ${co}: blokující nález zůstal neopravený (${ktere}); jde do follow-ups`)
    st.follow_ups.push(sOsudem(`blokující nález review ${co} zůstal neopravený: ${ktere} (${S(re.report_path)})`, { oblast: 'review', osud: 'oprava' }))
  }
  if (!bal.length) {
    for (const id of cisty(re.follow_up_ids)) st.follow_ups.push(sOsudem(`${id} (FOLLOW-UP z ${S(re.report_path)})`, { oblast: 'review', osud: 'oprava' }))
    if (re.blokujicich > 0) neopraveno(`${re.blokujicich} blokujících bez balíčku`)
    return true
  }
  followMimoBalicky([re])
  const vys = await parallel(bal.map((b, i) => () => fixBalicekDavkami(co, b, i)))
  followZOprav(bal.map((b, i) => ({ f: vys[i], b })), fuMapa([re]))
  vys.filter(Boolean).forEach(sber)
  const followIds = new Set(cisty(re.follow_up_ids))
  const zbyla = bal.flatMap((b, i) => {
    const resene = new Set([...cisty(vys[i] && vys[i].opravene_ids), ...((vys[i] && vys[i].odmitnuto) || []).map(o => S(o && o.id).trim())])
    return cisty(b.zdroje.flatMap(z => z.ids)).filter(id => !followIds.has(id) && !resene.has(id))
  })
  if (zbyla.length) neopraveno(zbyla.join(', '))
  // Balíček označený security jde následujícímu commitu nebo nasazení jako fix(security), stejně jako v ostatních vlnách.
  bal.forEach((b, i) => { if ((b.security || (vys[i] && vys[i].security)) && zmenilo(vys[i])) secPoE2E.push({ soubory: b.soubory, popis: `${cisty(b.zdroje.flatMap(z => z.ids)).join(', ') || 'bezpečnostní nálezy'}: ${cisty(vys[i].zmenena_mista).slice(0, 6).join('; ')}` }) })
  return true
}

const fixSecurityE2E = e => runSePredavkou(`${ramec}

Úkol: E2E kolečka našlo závažné nálezy mimo kritéria (bezpečnost/data): ${(e.zavazne_mimo_ak || []).join(' | ')} · report ${e.report_path}. Oprav okamžitě, i když jsou mimo rozsah. Necommituj; po zelené bráně bezpečnostní opravu commitne deploy samostatně. Bez jasného fixu nález nech jako follow-up s důvodem.${standardy}`,
  { label: 'fix-security:kolečko:e2e', phase: 'Deploy a E2E', agentType: 'dev-pipeline:fix', schema: FIX, ...M.opusM })

// Seznam do zadání závěru jde celý: položky jednotlivě oříznuté na 600 znaků, nikdy celek uprostřed položky (běh web-rijen: ořez na
// 2 500 znaků ztratil 3 ze 14 follow-upů, mezi nimi HTTP 500 u odmítnutého dotazu segmentu přímo k bezpečnostní opravě).
const celySeznam = xs => JSON.stringify((xs || []).map(x => { const t = typeof x === 'string' ? x : JSON.stringify(x); return t.length > 600 ? `${t.slice(0, 599)}…` : t }))
// Závěr ověří hashe všech commitů kolečka: v bez-dluhu fix agent hlásil commit, který nevznikl (řez 23), v mobilni-poptavka vrátil agent
// nasazení hash se správnými prvními osmi znaky a vymyšleným zbytkem a journal ho převzal (1.15.0, spec E1).
const close = souhrn => runSePredavkou(`${ramec}

Úkol: závěr kolečka.${souhrn.commity.length ? ` (0) Ověř každý z commitů kolečka ${souhrn.commity.join(', ')} celým hashem: git cat-file -t <hash> musí vrátit commit. Který ho nevrátí, vrať v chybejici_commity a do journalu ho nepiš; když podle začátku hashe (git rev-parse --short) nebo zprávy commitu poznáš skutečný, uveď v journalu jen ten. Hash nikdy nedopočítávej${souhrn.security.length ? `. Bezpečnostní z nich: ${souhrn.security.join(', ')}; chybějící bezpečnostní commit v journalu jmenuj jako chybějící` : ''}.` : ''} (1) Připoj do docs/journal.md heredocem záznam „${srovnani ? 'Srovnání s hlavní větví' : 'Review kolečko'}“: datum, nálezy per kolo (${souhrn.kola}), co zásadního se změnilo (commity ${souhrn.commity.join(', ') || 'žádné'}), kolik přinesla která bezpečnostní metodika (${souhrn.metodiky}), odmítnuté nálezy s důvodem: ${celySeznam(souhrn.odmitnute)}${souhrn.jinak.length ? `, opravy jinak, než nález tvrdil: ${celySeznam(souhrn.jinak)}` : ''}, sporné položky a vadná kritéria k rozhodnutí uživatele: ${celySeznam(souhrn.rozhodnuti)}, E2E ${souhrn.e2e}. (2) Připoj do docs/follow-ups.md pod nadpis „## Kolečko“ tyto položky (jedna odrážka = jedna, s kontextem, bez duplicit proti existujícím; každá začíná značkami „[kolečko · <oblast>] [<osud>]“, které položky už nesou: oblast „obecné“ nebo „review“ nahraď modulem nebo plochou ze slovníku projektu, osud (rozhodnutí | oprava | nápad | obsah) nech, chybí-li, doplň, a text položky s osudem rozhodnutí začni „rozhodne majitel:“ (Cíl, Ne-cíl, Rozhodnutí, Povolení, právní nebo obsahová věc) nebo „rozhodne orchestrátor:“ (ostatní), když ho nenese, obojí podle ${tvar}, sekce Follow-ups): ${celySeznam(souhrn.follow_ups)}. Položku „zlevnit stráž: <test>“ vynech, když ji follow-ups pro tentýž test už otevřenou nesou.${souhrn.dluh.length ? ` (2b) Položky dluhu opravené vlnou kolečka přeškrtni ve follow-ups tvarem ~~…~~ VYŘEŠENO <dnešní datum>: kolečko (hledej je podle textu): ${celySeznam(souhrn.dluh)}.` : ''}${souhrn.dluhUz.length ? ` (2c) Položky dluhu, které vlna ověřila jako už vyřešené nebo bezpředmětné, přeškrtni tvarem ~~…~~ VYŘEŠENO <dnešní datum>: už vyřešeno (ověřilo kolečko) (hledej je podle textu): ${celySeznam(souhrn.dluhUz)}.` : ''} (3) Pusť formátovač projektu na dotčené docs/*.md, když ho projekt má. (3b) Pusť kontroly projektu, které míří na dokumenty běhu v docs/ (follow-ups, journal, stráže nad textem; brána je vynechává): které to jsou a jak se pouštějí, přečti z pre-commit hooku projektu a z CLAUDE.md nebo runbooku. Porušení, které způsobil tvůj zápis z kroků (1) až (2c), oprav a formátovač i kontrolu pusť znovu; ostatní porušení neopravuj a vrať je v kontroly_docs, jedno na položku (kontrola, soubor a řádek, co hlásí). Když projekt takové kontroly nemá, vrať kontroly_docs prázdné. (4) Vytvoř marker \`touch ${cwd}/docs/.review-passed\` a ověř, že existuje. (5) Smaž docs/.deploy-unlocked, když existuje. (6) Zapiš do ${cwd}/${vysledekPath} (soubor celý přepiš) přesně tento JSON, beze změny a bez zkracování: ${JSON.stringify({ ...(srovnani ? { overeno: srovnani.commit } : {}), follow_ups: souhrn.follow_ups, odmitnute: souhrn.odmitnute, reports: souhrn.reports, dluh_opraveno: souhrn.dluh, dluh_uz_vyreseno: souhrn.dluhUz, kandidati_minirezu: st.kandidati, prostredi: dedupR(st.prostredi), rozhodnuti: souhrn.rozhodnuti, spory: cisty(st.spory), prikazy: st.prikazy, kriticke_cesty: st.kritickeCesty, dluh: st.dluh, jen_testem: cisty(st.jenTestem), ...(maSlot ? { slot: st.slot, snimky: snimkySeznam() } : {}) })}; cestu vrať ve vysledek_soubor (když zápis selže, nech pole prázdné). Necommituj (commituje další krok), do kódu nesahej.`,
  { label: 'závěr:kolečko', phase: 'Závěr', agentType: 'general-purpose', schema: CLOSE, ...M.sonM })

// ---------- opravná vlna: opravy → brána → commit ----------
const mapaNalezu = r => Object.fromEntries((r && Array.isArray(r.nalezy_soubory) ? r.nalezy_soubory : []).filter(x => x && S(x.id).trim() && Array.isArray(x.soubory)).map(x => [S(x.id).trim(), cisty(x.soubory.map(norm))]).filter(x => x[1].length))
const balickyZ = (r, prefix) => { const nalezy_soubory = mapaNalezu(r); return (r && r.balicky || []).map(b => ({ soubory: cisty((b.soubory || []).map(norm)), nalezy: cisty(b.nalezy), security: !!b.security, zdroje: [{ report: S(r.report_path), ids: cisty(b.nalezy), nalezy_soubory }] })).filter(b => b.soubory.length) }
// sloučí balíčky z více zdrojů do disjunktních množin souborů
function sluc(balicky) {
  const out = []
  for (const b of balicky) {
    const hity = out.filter(o => o.soubory.some(f => b.soubory.includes(f)))
    if (!hity.length) { out.push({ ...b, soubory: [...b.soubory], zdroje: [...b.zdroje] }); continue }
    // Balíček, který spojí dva dosavadní, je sloučí oba: výsledek zůstane disjunktní (dřív se přidal jen k prvnímu a balíčky se překryly).
    const [cil, ...dalsi] = hity
    for (const o of [b, ...dalsi]) { cil.soubory = cisty([...cil.soubory, ...o.soubory]); cil.security = cil.security || o.security; cil.zdroje.push(...o.zdroje); if (o.polozky) cil.polozky = [...(cil.polozky || []), ...o.polozky] }
    for (const o of dalsi) out.splice(out.indexOf(o), 1)
  }
  return out
}
// poOpravach (1.13.0, spec B3 a B2): kontrola návratů oprav před bránou; smí návrat balíčku přepsat a vrací detail selhání, nebo null.
// Do navic přidá bezpečnostní opravy z vlastních oprav (jdou kroku commitu) a počet svých fix agentů.
async function vlna(faze, ph, zprava, balicky, fu = new Map(), fixer = fixBalicek, poOpravach = null) {
  if (!balicky.length) { log(`${faze}: žádný balíček k opravě, brána a commit se vynechávají`); return { ok: true, fixAgentu: 0, vysledky: [] } }
  // Nejdelší balíček první: při stropu souběhu Workflow se dlouhý fix agent nesmí řadit na konec dávky (běh web-podzim).
  balicky = [...balicky].sort((x, y) => y.soubory.length - x.soubory.length)
  zelenaBrana = null
  // Balíček review nad 6 nálezů jde dávkami ve vlnách (fixBalicekDavkami); vlna dluhu má vlastní zadání a jde po balíčcích jako dřív.
  const vysledky = await parallel(balicky.map((b, i) => () => fixer === fixBalicek ? fixBalicekDavkami(faze, b, i) : fixer(faze, b.zdroje, b, i)))
  const navic = { sec: [], fixAgentu: 0 }
  const vadaOprav = poOpravach ? await poOpravach(balicky, vysledky, navic) : null
  followZOprav(balicky.map((b, i) => ({ f: vysledky[i], b })), fu)
  const opravy = vysledky.filter(Boolean)
  const fixAgentu = opravy.reduce((s, f) => s + (Number(f.davek) || 1), 0) + navic.fixAgentu
  opravy.forEach(sber)
  if (vadaOprav) return { ok: false, fixAgentu, detail: vadaOprav, neprovereno: true }
  const zmenil = opravy.some(zmenilo)
  if (opravy.some(f => f.rozsireny_zasah)) log(`${faze}: rozšířený zásah nahlášen (${opravy.filter(f => f.rozsireny_zasah).map(f => S(f.rozsireny_popis).slice(0, 80)).join(' | ')}); zkontroluje ho další kolo`)
  if (!zmenil) { log(`${faze}: opravy nic nezměnily, brána a commit se vynechávají`); return { ok: true, fixAgentu,vysledky } }
  stromZmenen = true
  // Bezpečnostní balíčky, které něco změnily: jejich soubory a popis dostane krok commitu až po zelené bráně (bod 19).
  const secOpravy = [...navic.sec, ...balicky.map((b, i) => (b.security || (vysledky[i] && vysledky[i].security)) && zmenilo(vysledky[i]) ? { soubory: b.soubory, popis: `${cisty(b.zdroje.flatMap(z => z.ids)).join(', ') || 'bezpečnostní nálezy'}: ${cisty(vysledky[i].zmenena_mista).slice(0, 6).join('; ')}` } : null).filter(Boolean)]
  const b = await brana(faze, ph)
  if (!b.ok) return { ok: false, fixAgentu,detail: b.detail }
  const c = await commit(faze, zprava, ph, secOpravy)
  if (!c) return { ok: false, fixAgentu,detail: nic(`commit:kolečko:${faze}`, 'deploy agent (commit)') }
  if (c.stav === 'failed') { sberSecurity(c); return { ok: false, fixAgentu,detail: `commit selhal: ${S(c.duvod)}${cisty(c.security_commity).length ? ` (fix(security) už commitnuté: ${cisty(c.security_commity).join(', ')})` : ''}` } }
  sberCommit(c)
  if (secOpravy.length && !(c.security_commity || []).length) log(`${faze}: bezpečnostní opravy bez samostatného commitu (soubory nesou i jinou změnu), jdou řádkem fix(security) v commitu ${c.commit}`)
  log(`${faze}: ${fixAgentu} fix agentů, commit ${c.commit}${(c.security_commity || []).length ? `, fix(security) ${c.security_commity.join(', ')}` : ''}`)
  return { ok: true, fixAgentu,vysledky }
}
const zapisVerify = v => ({ typecheck: v.typecheck, proslo: v.proslo, selhalo: v.selhalo, exit_kod: v.exit_kod, kontroly_ok: v.kontroly_ok, ...(v.opakovano === true ? { opakovano: true } : {}) })
const pomaleVidene = new Set()
// Fáze poslední zelené brány, po které žádný fix agent nesahal do stromu (brána před nasazením se pak nepouští).
let zelenaBrana = null
// Některá oprava kolečka změnila strom (1.13.0, spec A4): kolečko s args.faze bez takové opravy nenasazuje a neměří E2E.
let stromZmenen = false
async function brana(faze, ph) {
  zelenaBrana = null
  let v = await verify(faze, 1, ph)
  if (!v) return { ok: false, detail: nic(`verify:kolečko:${faze}:1`, 'verify agent') }
  if (!zelena(v)) {
    log(`brána po ${faze} červená: ${proc(v)}; jedna oprava`)
    const fb = await fixBrana(faze, v, ph); sber(fb)
    v = await verify(faze, 2, ph)
    if (!zelena(v)) { st.verify = v ? zapisVerify(v) : st.verify; return { ok: false, detail: v ? `brána červená po opravě: ${proc(v)}: ${(v.selhavajici || []).slice(0, 10).join(' | ')}` : nic(`verify:kolečko:${faze}:2`, 'verify agent') } }
  }
  st.verify = zapisVerify(v)
  // Rychlá brána celou kontrolu před nasazením nenahrazuje.
  zelenaBrana = jeRychla(faze) ? null : ph
  for (const t of flakyZ(v)) st.follow_ups.push(v.opakovano === true ? `[kolečko · testy] [oprava] test ${t} padl v prvním běhu suity a v zopakované prošel, prošetři nestabilitu` : `[kolečko · testy] [oprava] test ${t} přesáhl limit pod zátěží, zlevni měření (nezvedej limit)`)
  // Testy nad 70 % limitu (spec I6): za kolečko každý jednou, závěr nepřidá položku, kterou follow-ups už nesou.
  const pomale = (Array.isArray(v.pomale) ? v.pomale : []).filter(x => x && S(x.test).trim() && !pomaleVidene.has(S(x.test).trim())).slice(0, 10)
  for (const x of pomale) { pomaleVidene.add(S(x.test).trim()); st.follow_ups.push(`[kolečko · testy] [oprava] zlevnit stráž: ${S(x.test).trim()}${Number(x.ms) > 0 ? ` (${Number(x.ms)} ms${Number(x.limit) > 0 ? ` z limitu ${Number(x.limit)} ms` : ''})` : ''}`) }
  log(`${jeRychla(faze) ? 'rychlá brána' : 'brána'} po ${faze} zelená: ${v.bez_testu === true && jeRychla(faze) ? 'žádné související testy' : `${v.proslo} testů`}${v.souboru ? ` v ${v.souboru} souborech` : ''}${v.opakovano === true ? ', po zopakování celé suity' : ''}${flakyZ(v).length ? `, ${flakyZ(v).length} ${v.opakovano === true ? 'testů z prvního běhu' : 'testů až samostatně po timeoutu'} (follow-up)` : ''}${pomale.length ? `, ${pomale.length} testů nad 70 % limitu (follow-up)` : ''}`)
  return { ok: true }
}

// ---------- 1. thermo ----------
if (bezi('thermo')) vstup('Thermo')
log(`${udrzba ? 'údržbový běh, kolečko nad dokumentem' : 'kolečko vize'} ${S(a.vize)} nad ${base}...HEAD`)
if (udrzba) log(`režim údržby: po každé várce dluhu jedno kolo review, várek čitelnosti nejvýš ${varekCitelnosti}, obecného dluhu nejvýš ${varekDluhu}; kritérium E2E mimo stálé Povolení jde do jen_testem`)
else if (varekCitelnosti < MAX_VAREK_CITELNOSTI || varekDluhu < MAX_VAREK_DLUHU) log(`stropy várek snížené args: čitelnost nejvýš ${varekCitelnosti}, obecný dluh nejvýš ${varekDluhu}`)
if (srovnani) log(`srovnání s hlavní větví (${srovnani.commit.slice(0, 12)}): review ${srovnani.soubory.length} společných souborů, E2E řezů ${srovnani.rezy.join(', ') || 'žádné'}; brána a nasazení vždy`)
else if (fazeJen) log(`args.faze: běží ${fazeJen.join(', ')}, přeskočí se ${FAZE_VOLITELNE.filter(f => !fazeJen.includes(f)).join(', ') || 'nic'}; nasazení a E2E jen po opravě, která změnila strom`)
else if (Array.isArray(a.faze)) log('args.faze je prázdné pole: běží všechny fáze jako bez pole')
if (dluhBeh) log(`dluh: rozsah běhu, sběry berou jen položky follow-ups zapsané od commitu ${odCommitu}`)
if (a.obnova && typeof a.obnova === 'object' && !obnovaIn) log('obnova bez od_faze ignorována: kolečko běží jako nové, bez značky obnovy')
if (obnova) {
  if (odFazeIn === 'kolo 2') log('obnova: fáze kolo 2 už neexistuje (kolo pěti čoček zrušeno), obnova jde od bezpečnosti')
  if (odFazeIn === 'e2e') log('obnova: E2E patří do fáze nasazení, obnova jde od deploy')
  if (obnovaOd < 0) log(`obnova: neznámá fáze „${S(a.obnova.od_faze)}“ (platí ${FAZE.map(([, k]) => k).join(', ')}), přeměří se všechno od thermo`)
  if (obnova.znacka === 'bez značky') log('obnova: chybí značka; další obnova bez nové značky vrátí brány této obnovy z cache')
  log(`obnova od fáze ${FAZE[obnova.od][1]} (značka ${obnova.znacka}): brána, commit, deploy a E2E od ní se přeměří, review se vrátí z cache`)
  if (obnovaIn.bez_cache === true) log('obnova: bez_cache kolečko ignoruje (nemá pokusy ani obnova-stav; fáze od od_faze se přeměří jako při každé obnově)')
  if (obnovaAppPristup || obnovaRozhodnuti) log(`obnova: nové ${[obnovaAppPristup ? 'pokyny k prostředí' : '', obnovaRozhodnuti ? 'rozhodnutí majitele' : ''].filter(Boolean).join(' a ')} platí od fáze ${FAZE[obnova.od][1]}`)
}
if (!bezi('thermo')) log('thermo: fáze není v args.faze, přeskočena')
else {
  const th = await thermo()
  if (!th) return selhani('thermo', nic('thermo:kolečko', 'thermo agent'))
  st.reports.push(th.report_path)
  st.thermo = { nalezu: th.nalezu, blokeru: th.blokeru, opraveno: 0 }
  log(`thermo: ${th.nalezu} nálezů, ${th.blokeru} blokujících, soubory BLOCKER/HIGH a jejich náprav: ${thermoSoubory(th).length}`)
  if (thermoSoubory(th).length) {
    zelenaBrana = null
    const f = await fixThermo(th); sber(f)
    if (f) {
      st.thermo.opraveno = f.opraveno
      if (zmenilo(f)) {
        stromZmenen = true
        const b = await brana('thermo', 'Thermo'); if (!b.ok) return selhani('thermo', b.detail)
        const c = await commit('thermo', 'kolecko: thermo', 'Thermo')
        if (!c || c.stav === 'failed') { sberSecurity(c); return selhani('thermo', c ? `commit selhal: ${S(c.duvod)}` : nic('commit:kolečko:thermo', 'deploy agent (commit)')) }
        sberCommit(c)
      }
    } else log('thermo: fix agent nevrátil výsledek, nálezy zůstávají jako follow-up')
  }
}

// ---------- 2. code-review kolo 1 ----------
if (!bezi('kolo 1')) {
  log('code-review kolo 1: fáze není v args.faze, přeskočena')
  // Commity bez review ze staveb by bez kola 1 zůstaly bez review beze stopy: jdou do follow-ups.
  if (bezReview.length) {
    log(`code-review kolo 1 přeskočeno: ${bezReview.length} commitů bez review ze staveb zůstává bez review, jdou do follow-ups`)
    for (const x of bezReview) st.follow_ups.push(sOsudem(`commit ${x.commit}${x.popis ? ` (${x.popis})` : ''} šel ve stavbě bez review a kolo 1 kolečka neběželo`, { oblast: 'review', osud: 'oprava' }))
  }
} else {
  vstup('Code-review 1')
  const ob = srovnani ? null : await oblastiReview()
  const vracene = srovnani ? skupinySrovnani : (ob && Array.isArray(ob.oblasti) ? ob.oblasti : [])
    .map(o => ({ nazev: S(o && o.nazev).trim().slice(0, 80) || 'oblast', cesty: cisty((o && o.cesty || []).map(norm)) }))
    .filter(o => o.cesty.length)
  // Oblasti nad strop se slučují po sousedech do MAX_OBLASTI skupin, žádná se nezahodí (review 1.10.0 N16: kód mimo vrácené oblasti
  // by kolo 1 nikdo neprověřil a nikdo by to nevěděl).
  const oblasti = vracene.length > MAX_OBLASTI
    ? Array.from({ length: MAX_OBLASTI }, (_, g) => vracene.filter((_, i) => Math.floor(i * MAX_OBLASTI / vracene.length) === g))
      .map(sk => ({ nazev: sk.map(o => o.nazev).join(' + '), cesty: cisty(sk.flatMap(o => o.cesty)) }))
    : vracene
  // Pokrytí (ověření review 1.10.0, N16): adresář změn větve, který žádná oblast nepokrývá (cesta oblasti je tentýž adresář nebo jeho
  // předek), by kolo 1 nikdo neprověřil. Nepokryté jdou do nové oblasti, když je jich méně než MAX_OBLASTI, jinak do poslední.
  // Jedna oblast znamená review celé větve jedním reviewerem, tam se pokrytí neměří.
  const bezLomitka = x => S(x).trim().replace(/^\.\//, '').replace(/\/+$/, '')
  const adresare = ob ? cisty((ob.vsechny_adresare || []).map(x => bezLomitka(norm(x)))).filter(x => x && !/^docs(\/|$)/.test(x)) : []
  if (ob && oblasti.length > 1) {
    if (!adresare.length) log('review 1: rozdělení nevrátilo vsechny_adresare, pokrytí oblastí nejde ověřit')
    const kryje = d => oblasti.some(o => o.cesty.some(c => { const p = bezLomitka(c); return p === d || d.startsWith(`${p}/`) }))
    const nepokryte = adresare.filter(d => !kryje(d))
    if (nepokryte.length) {
      if (oblasti.length < MAX_OBLASTI) oblasti.push({ nazev: 'nezařazené', cesty: nepokryte })
      else { const o = oblasti[oblasti.length - 1]; o.cesty = cisty([...o.cesty, ...nepokryte]) }
      log(`review 1: ${nepokryte.length} adresářů změn větve mimo oblasti přidáno ${oblasti[oblasti.length - 1].nazev === 'nezařazené' ? 'do nové oblasti „nezařazené“' : `do poslední oblasti „${oblasti[oblasti.length - 1].nazev}“`}: ${nepokryte.join(', ').slice(0, 2000)}`)
    }
  }
  if (srovnani) log(`review 1: ${oblasti.length > 1 ? `${oblasti.length} skupin rozboru (${oblasti.map(o => o.nazev).join(', ')})` : 'jeden reviewer'} nad ${srovnani.soubory.length} soubory sloučení`)
  else if (!ob) log('review 1: rozdělení do oblastí nevrátilo výsledek, celá větev jde jednomu reviewerovi')
  else log(`review 1: ${oblasti.length > 1 ? `${oblasti.length} oblastí (${oblasti.map(o => o.nazev).join(', ')})` : 'jedna oblast, celá větev jednomu reviewerovi'}${S(ob.vynechano).trim() ? `; vynecháno: ${S(ob.vynechano).slice(0, 160)}` : ''}`)
  if (vracene.length > MAX_OBLASTI) log(`review 1: rozdělení vrátilo ${vracene.length} oblastí, sloučeno do ${MAX_OBLASTI} skupin: ${oblasti.map(o => o.nazev).join(' | ')}`)
  for (const o of oblasti.filter(o => o.cesty.length > MAX_CEST)) log(`review 1: oblast „${o.nazev}“ má ${o.cesty.length} cest, zadání nese ${MAX_CEST} a zbytek počtem; všechny: ${o.cesty.join(', ').slice(0, 3000)}`)
  if (bezReview.length) log(`review 1: ${bezReview.length} commitů bez review ze staveb jde ${davkyBezReview.length} ${davkyBezReview.length === 1 ? 'vlastnímu reviewerovi' : `reviewerům po nejvýš ${BEZ_REVIEW_NA_AGENTA}`}`)
  const labelyReview = [...(oblasti.length > 1 ? oblasti.map((o, i) => `review:kolečko:1:${i + 1}`) : ['review:kolečko:1']), ...davkyBezReview.map((d, j) => labelBezReview(j))]
  const ulohyReview = [...(oblasti.length > 1 ? oblasti.map((o, i) => () => (srovnani ? reviewSrovnani : review1)(o, i, oblasti.length)) : [() => (srovnani ? reviewSrovnani : review1)(null, 0, 1)]), ...davkyBezReview.map((d, j) => () => reviewBezReview(j))]
  const rs1 = await parallel(ulohyReview)
  const chybiReview = rs1.map((r, i) => r ? '' : labelyReview[i]).filter(Boolean)
  if (chybiReview.length) return selhani('code-review kolo 1', chybiReview.map(l => nic(l, 'code-review agent')).join('; '))
  for (const r of rs1) if (r.report_path) st.reports.push(r.report_path)
  const b1 = sluc(rs1.flatMap(r => balickyZ(r)))
  const nalezu1 = rs1.reduce((n, r) => n + (Number(r.nalezu) || 0), 0), blok1 = rs1.reduce((n, r) => n + (Number(r.blokujicich) || 0), 0)
  log(`review 1: ${nalezu1} nálezů, ${blok1} blokujících, ${b1.length} balíčků${rs1.length > 1 ? ` (${rs1.length} reviewerů)` : ''}`)
  followMimoBalicky(rs1)
  const v1 = await vlna('kolo 1', 'Code-review 1', 'kolecko: code-review kolo 1', b1, fuMapa(rs1))
  st.review.kolo1 = { nalezu: nalezu1, blokujicich: blok1, fix_agentu: v1.fixAgentu, ...(rs1.length > 1 ? { revieweru: rs1.length } : {}), ...(bezReview.length ? { bez_review: bezReview.length } : {}) }
  if (!v1.ok) return selhani('code-review kolo 1', v1.detail)
}

// ---------- 2b. dluh z follow-ups ----------
// Vlna dluhu (§ 2.6): agent sběru vybere skriptem follow-ups.py otevřené položky [oprava] napříč všemi řezy (bez položek s neexistující
// cestou, podle závažnosti před čerstvostí), nejvýš 40 na várku, a rozdělí je do disjunktních balíčků po souborech; fix agenti je opraví,
// brána, commit. Várky jdou až tři, dokud každá něco vyřídí (běh zaklad-dat: vlna vzala 40 z 593 položek jen ze tří posledních řezů
// a skončila za 24 minut). Závěr opravené přeškrtne, ověřené jako už vyřešené přeškrtne „VYŘEŠENO <datum>: už vyřešeno“ (1.13.0, spec B4:
// tvar bez data shazoval měřidlo projektu nad follow-ups); odmítnuté „mimo soubory
// balíčku“ a „nový mechanismus“ jdou orchestrátorovi jako kandidáti mini-řezu.
// Várky čitelnosti (1.12.0, spec N2): stavba vady čitelnosti z E2E neopravuje, zapisuje je do follow-ups s textem „čitelnost: <plocha>: <co>“.
// Projekt s tisíci otevřených [oprava] by je v obecných várkách (nejvýš 3 × 40 podle závažnosti) nikdy nedostal na řadu, proto fáze začíná
// várkami čitelnosti: až pět várek po 40, novější řez dřív. Položky nenesou cestu, místo v kódu dohledá sběrný agent podle plochy a textu;
// položku bez nalezeného místa vynechá (bez_mista) a další várka ji podle řádku přeskočí. Řádky vzaté várkami čitelnosti obecný sběr vynechá
// stejně jako řádky svých dřívějších várek (vynech, vzateTexty) a závěr je přeškrtne jako ostatní dluh. Počty čitelnosti nese návrat zvlášť
// (dluh.citelnost), počty obecného dluhu je nezahrnují.
// Stropy várek (DLUH_VARKA, varekCitelnosti, varekDluhu) jsou v sekci rozsah kolečka.
if (bezi('dluh')) vstup('Dluh')
const DLUH = { type: 'object', required: ['balicky'], properties: {
  chyba: str('jen když skript follow-ups.py chybí nebo selhal: důvod; jinak nevyplňuj'),
  celkem: { type: 'integer', description: 'otevřené položky [oprava] ve follow-ups celkem' },
  bez_cesty: { type: 'integer', description: 'vyřazené položky, jejichž cesta v repu neexistuje' },
  balicky: { type: 'array', items: { type: 'object', required: ['soubory', 'polozky'], properties: { soubory: arr('disjunktní množina souborů, kterých se položky dotýkají, cesty relativní ke kořeni projektu'), polozky: { type: 'array', items: { type: 'object', required: ['id', 'text', 'radek'], properties: { id: str('D1, D2, …'), text: str('text položky z follow-ups doslova, včetně značky řezu a oblasti'), radek: { type: 'integer', description: 'číslo řádku položky z výstupu skriptu (pole radek)' } } } } } } },
  predavka: PREDAVKA,
} }
const CITELNOST = { type: 'object', required: ['balicky'], properties: {
  chyba: str('jen když skript follow-ups.py chybí nebo selhal: důvod; jinak nevyplňuj'),
  celkem: { type: 'integer', description: 'všechny otevřené položky [oprava], jejichž text začíná „čitelnost:“, i ty vzaté dřívější várkou' },
  bez_mista: { type: 'integer', description: 'vynechané položky, jejichž místo v kódu jsi nenašel' },
  bez_mista_radky: { type: 'array', items: { type: 'integer' }, description: 'čísla řádků vynechaných položek bez místa (pole radek z výstupu skriptu)' },
  balicky: { type: 'array', items: { type: 'object', required: ['soubory', 'polozky'], properties: { soubory: arr('disjunktní množina souborů, ve kterých se vady opravují, cesty relativní ke kořeni projektu'), polozky: { type: 'array', items: { type: 'object', required: ['id', 'text', 'radek'], properties: { id: str('D1, D2, …'), text: str('text položky z follow-ups doslova, včetně značky řezu a oblasti'), radek: { type: 'integer', description: 'číslo řádku položky z výstupu skriptu (pole radek)' }, misto: str('soubor a místo v něm, kde se vada opravuje') } } } } } },
  predavka: PREDAVKA,
} }
const sberDluhu = (varka, vynech, od) => runSePredavkou(`${ramec}

Úkol: sběr dluhu z follow-ups${varka > 1 ? `, várka ${varka}` : ''} (nic neopravuješ, nic neškrtáš). Spusť \`python3 ${a.plugin_root}/scripts/follow-ups.py ${cwd} --osud oprava${odVolba} --json\` a vezmi otevřené položky [oprava] ${dluhBeh ? 'z jeho výstupu (volba --od-commitu vrací jen položky zapsané do follow-ups od začátku tohoto běhu; starší položky nesbírej ani jinou cestou)' : 'napříč všemi řezy a sekcemi'}${vynech.length ? ` kromě položek na řádcích ${vynech.join(', ')} (vzala je dřívější várka)` : ''}; položky, jejichž text (pole text výstupu) začíná „čitelnost:“, nevybírej, patří várkám čitelnosti. Vyřaď položky, jejichž cesta v repu neexistuje (\`test -e\`), a jejich počet vrať v bez_cesty. Zbylé seřaď podle závažnosti: nejdřív BLOKUJE, bezpečnost a data, pak „rozhodne orchestrátor“, pak ostatní; při stejné závažnosti novější řez dřív. Vyber prvních nejvýš ${DLUH_VARKA}, dej jim id D${od + 1}, D${od + 2}, … a rozděl je do nejvýš 8 balíčků po disjunktních množinách souborů (podle cesty v položce; položku bez cesty zařaď podle oblasti k balíčku, jehož souborů se týká, jinak ji vynech). Vrať balíčky s texty položek doslova a číslem řádku (radek z výstupu skriptu) a celkový počet otevřených položek [oprava]. Když skript chybí nebo selže, vrať prázdné balíčky a chyba s důvodem.`,
  { label: varka > 1 ? `dluh:kolečko:${varka}` : 'dluh:kolečko', phase: 'Dluh', agentType: 'general-purpose', schema: DLUH, ...M.sonM })
const sberCitelnosti = (varka, vynech, od, bezMista) => runSePredavkou(`${ramec}

Úkol: sběr čitelnosti z follow-ups${varka > 1 ? `, várka ${varka}` : ''} (nic neopravuješ, nic neškrtáš). Spusť \`python3 ${a.plugin_root}/scripts/follow-ups.py ${cwd} --osud oprava --text 'čitelnost:'${odVolba} --json\` a vezmi jen otevřené položky, jejichž text (pole text výstupu) začíná „čitelnost:“: vady čitelnosti z E2E ${dluhBeh ? 'řezů tohoto běhu i kolečka (volba --od-commitu vrací jen položky zapsané do follow-ups od začátku tohoto běhu; starší položky nesbírej ani jinou cestou)' : 'všech řezů i kolečka'}; položku, která to slovo nese až uvnitř textu, vynech${vynech.length ? `. Vynech i položky na řádcích ${vynech.join(', ')} (vzala je dřívější várka)` : ''}${bezMista.length ? `${vynech.length ? ' a' : '. Vynech i položky'} na řádcích ${bezMista.join(', ')} (dřívější várka u nich místo nenašla)` : ''}. Jdi od novějšího řezu ke staršímu. Položky nenesou cestu: u každé dohledej místo v kódu podle plochy a textu položky (rg viditelného textu, komponenta nebo stránka plochy). Položku, jejíž místo nenajdeš, vynech, spočítej v bez_mista a její řádek vrať v bez_mista_radky. Vezmi prvních nejvýš ${DLUH_VARKA} položek s nalezeným místem, dej jim id D${od + 1}, D${od + 2}, … a rozděl je do nejvýš 8 balíčků po disjunktních množinách souborů, ve kterých se vady opravují, i s testy, které opravovaný text drží (rg textu v testech). Vrať balíčky s texty položek doslova i se značkami („[řez NN · <oblast>] [oprava] čitelnost: …“), číslem řádku (radek z výstupu skriptu) a nalezeným místem (misto), a v celkem počet všech otevřených položek, jejichž text začíná „čitelnost:“. Když skript chybí nebo selže, vrať prázdné balíčky a chyba s důvodem.`,
  { label: varka > 1 ? `dluh:kolečko:čitelnost:${varka}` : 'dluh:kolečko:čitelnost', phase: 'Dluh', agentType: 'general-purpose', schema: CITELNOST, ...M.sonM })
// Zastavená várka (1.13.0, review B1). Várka, kterou zastavila kontrola testů (spec B3) nebo review várky (spec B2), nesmí do commitu.
// Kdyby její opravy zůstaly necommitnuté ve stromu, vzal by je první živý commit obnovy (commit dřívější várky téže fáze, commit
// bezpečnosti, nasazení i závěru berou „zbylé změny“), dřív než by se kontrola opakovala. Blok je proto hned při zastavení odkládá
// stranou: agent pustí scripts/zbytek-rezu.sh, který necommitnuté změny mimo docs/ uloží do patche a strom vrátí na poslední commit;
// návrat patch jmenuje (zastavena_varka). Strom po zastavení tedy nenese nic neprověřeného, ať obnova přijde jakkoli.
// Obnova od fáze dluh: zadání sběru, oprav, doplnění testu, review i odložení první průchod nemění, takže se zastavená várka vrátí
// z cache až po odložení (stejný verdikt, stejný patch). Blok ji pak jednou zopakuje živě: zadání oprav nese větu o opakování,
// cestu k patchi a značku obnovy, kontroly běží znovu. Opakuje se jen první zastavená várka průchodu a jen při obnově od fáze dluh.
const ODLOZENI = { type: 'object', required: ['ok'], properties: {
  ok: { type: 'boolean', description: 'true jen tehdy, když příkaz skončil kódem 0 a mimo docs/ nezůstala žádná necommitnutá změna' },
  patch: str('cesta k patchi z výstupu příkazu; prázdné, když nebylo co uložit'), soubory: arr('uložené soubory z výstupu příkazu'),
  ponechano: arr('soubory, které příkaz nechal ve stromu a do patche nedal'), duvod: str('při neúspěchu výstup příkazu'), predavka: PREDAVKA,
} }
let opakovaniVarky = null
const opakujeSe = faze => !!opakovaniVarky && opakovaniVarky.faze === faze
const opakovanaVeta = () => ` Várka se po zastavení opakuje: její dřívější opravy neprošly kontrolou a pracovní strom je nenese${opakovaniVarky.patch ? `; leží v patchi ${opakovaniVarky.patch} a opravu své položky z něj smíš převzít (git apply --include=<soubor> <patch>)` : ''}. Každou opravu ověř znovu proti položce.`
const odlozVarku = (fazeVarky, proc, znovu) => runSePredavkou(`${ramec}

Úkol: odložení zastavené várky kolečka (${fazeVarky}). Várka neprošla kontrolou a její opravy nesmí do commitu: ${proc.slice(0, 400)}. Opravy leží necommitnuté v pracovním stromě. Spusť \`bash ${a.plugin_root}/scripts/zbytek-rezu.sh ${cwd} 0\`: příkaz uloží necommitnuté změny mimo docs/ do patche v docs/e2e/ a strom vrátí na poslední commit. Odložení dělá jen tento příkaz; git stash, checkout ani restore sám nepouštěj. Vrať ok (true jen tehdy, když příkaz skončil kódem 0 a \`git status --porcelain -- . ':(exclude)docs'\` nic nevypíše), patch (cesta z výstupu příkazu; prázdné, když nebylo co uložit), soubory (uložené soubory z výstupu), ponechano (co příkaz nechal ve stromu) a při neúspěchu duvod (výstup příkazu). Nic neopravuj a necommituj; dokumenty v docs/ nech být.${znovu ? obnovaVeta('Dluh') : ''}`,
  { label: `odložení:kolečko:${fazeVarky}`, phase: 'Dluh', agentType: 'dev-pipeline:deploy', schema: ODLOZENI, ...M.sonM })
const obnovaOdDluhu = !!obnova && FAZE[obnova.od][1] === 'dluh'
const zastavVarku = async (fazeVarky, detail, hned = false) => {
  let z = await odlozVarku(fazeVarky, detail, hned || opakujeSe(fazeVarky))
  // Neúspěšné odložení z přerušeného běhu se při obnově zkusí znovu živě (strom mezitím mohl uklidit orchestrátor).
  if (!(z && z.ok === true) && obnovaOdDluhu && !hned && !opakujeSe(fazeVarky) && !agentiDole) z = await odlozVarku(fazeVarky, detail, true)
  const odlozeno = !!(z && z.ok === true)
  const patch = z ? norm(S(z.patch).trim()) : ''
  const konec = odlozeno
    ? (patch ? `várka není commitnutá, její opravy jsou odložené v ${patch} a strom je vrácen na poslední commit` : 'várka není commitnutá a strom nenese žádnou její změnu')
    : `várka není commitnutá a její opravy se nepodařilo odložit (${z ? S(z.duvod).trim().slice(0, 200) || 'bez důvodu' : nic(`odložení:kolečko:${fazeVarky}`, 'agent odložení')}): zůstávají v pracovním stromě; obnov s od_faze „dluh:odlozit“ (blok je odloží jako první krok), nebo je předem odlož příkazem bash ${a.plugin_root}/scripts/zbytek-rezu.sh ${cwd} 0`
  log(`${fazeVarky}: zastavená várka ${odlozeno ? `odložena${patch ? ` do ${patch}` : ' (nebylo co uložit)'}` : 'NEODLOŽENA, její opravy zůstávají v pracovním stromě'}`)
  const zastavena_varka = { varka: fazeVarky, patch, ve_stromu: !odlozeno, soubory: cisty(z && z.soubory).map(norm).slice(0, 12), ...(cisty(z && z.ponechano).length ? { ponechano: cisty(z.ponechano).slice(0, 6) } : {}) }
  // Neodložené zbytky: obnova_od nese doplněk, se kterým obnova začne fázi Dluh odložením; jinak by je vzal první živý commit.
  return { odlozeno, patch, selhani: { detail: `${detail}; ${konec}`, navic: { zastavena_varka, ...(odlozeno ? {} : { obnova_od: 'dluh:odlozit' }) } } }
}
// Testy a dokumenty, které opravovaný text drží doslova, smí oprava srovnat i mimo svůj balíček (1.17.0): sběr dá do balíčku jen soubor
// s vadou, takže oprava závěrečného řádku nástroje končila odmítnutím „mimo soubory balíčku“ kvůli jeho vlastnímu testu a PRD.
const ZUZENI_CITELNOSTI = ' Položky jsou vady čitelnosti z E2E: oprav je zúžením (text, popisek, formát hodnoty, jednotka, rozložení); novou funkci ani změnu rozhodovací logiky nedělej. Nový test se u těchto oprav nevyžaduje a pole testy nevyplňuj: ověří je E2E kolečka čtením plochy. Test, který opravovaný text drží doslova, a větu PRD nebo scénáře, která ho cituje, srovnej s opravou (jen dotčená místa, Edit), i když nejsou v seznamu souborů; druh „mimo soubory balíčku“ je jen pro další zdrojový soubor.'
// Každá oprava dluhu s testem (1.13.0, spec B3): opravy dluhu šly do produkce bez testu a nic je živě neověřilo. Test napřed (červený),
// pak oprava (zelený); položku bez možného testu agent neopravuje a odmítne s druhem „bez testu“ (zůstává otevřená). Várky čitelnosti
// test nenesou: jejich zadání opravu omezuje na text a rozložení a ověří je E2E kolečka.
const TEST_DLUHU = ' Každá oprava jde ven s testem: nejdřív napiš test, který bez opravy padá, a spusť ho (červený běh), pak oprav a spusť ho znovu (zelený běh). V testy vrať za každou opravenou položku její id, cestu k testu a jeden řádek výstupu červeného běhu. Položku, ke které takový test napsat nejde, neopravuj a odmítni ji s druhem „bez testu“. Soubor testu smíš založit nebo doplnit i mimo seznam souborů balíčku, když patří k opravovanému souboru; test cizího souboru neměň.'
const fixDluh = (faze, zdroje, b, i, citelnost = false) => runSePredavkou(`${ramec}

Úkol: oprav dluh z docs/follow-ups.md (vlna dluhu kolečka). Report ${cwd}/docs/follow-ups.md, tvoje nálezy: ${(b.polozky || []).map(x => x.id).join(', ')}. Položky: ${spojCele((b.polozky || []).map(x => `${x.id}: ${x.text}${x.misto ? ` [místo: ${x.misto}]` : ''}`), DLUH_ZADANI, ' · ')}. Sahej jen do souborů: ${b.soubory.join(', ')}; jiné soubory mohou souběžně opravovat jiní agenti. Spouštěj jen dotčené testy a typecheck${rychleText}; plnou suitu nespouštěj, patří bráně. Každá položka je hypotéza: ověř proti kódu. Co už je vyřešené nebo bezpředmětné (kód věc řeší, soubor nebo mechanismus už neexistuje), neopravuj a vrať v uz_vyreseno_ids. Co míří vedle, odmítni s důvodem; nový mechanismus ani změnu kontraktu nebo rozhodovací logiky nedělej, takovou položku odmítni s druhem „nový mechanismus“, položku, jejíž oprava potřebuje soubory mimo tvůj balíček, s druhem „mimo soubory balíčku“, ostatní odmítnuté s druhem „jiné“. Ve follow-ups nic neškrtej (přeškrtne závěr). Identifikátory opravených položek vrať v opravene_ids. Necommituj.${citelnost ? ZUZENI_CITELNOSTI : TEST_DLUHU}${opakujeSe(faze) ? opakovanaVeta() : ''} ${udrzba ? VARKA_S_REVIEW : POSLEDNI_VARKA}${standardy}${opakujeSe(faze) ? obnovaVeta('Dluh') : ''}`,
  { label: `fix:kolečko:${faze}:${i + 1}`, phase: 'Dluh', agentType: 'dev-pipeline:fix', schema: FIX, ...M.opusM })
const fixDluhCitelnost = (faze, zdroje, b, i) => fixDluh(faze, zdroje, b, i, true)
// Doplnění testu (spec B3): jedno volání na balíček nad položkami, které první oprava vrátila v opravene_ids bez záznamu v testy. Agent
// test doplní, nebo opravu položky ze stromu odstraní a odmítne ji „bez testu“. Značku obnovy nese jen v opakování várky (níž).
const fixDluhTest = (faze, b, i, bez) => runSePredavkou(`${ramec}

Úkol: doplň testy k opravám dluhu z docs/follow-ups.md (vlna dluhu kolečka), které v tomto balíčku souborů vznikly bez testu. Report ${cwd}/docs/follow-ups.md, tvoje nálezy: ${bez.map(x => x.id).join(', ')}. Položky: ${spojCele(bez.map(x => `${x.id}: ${x.text}`), DLUH_ZADANI, ' · ')}. Pracovní strom jejich opravy nese (git diff). Ke každé položce napiš test, který bez opravy padá: opravu dočasně odstav, spusť test a opiš jeden řádek červeného výstupu, opravu vrať a spusť test zelený. V testy vrať id položky, cestu k testu a řádek červeného běhu a id nech v opravene_ids. Položku, ke které takový test napsat nejde, nenech opravenou: její opravu ze stromu odstraň ručně (jen změny této položky) a odmítni ji s druhem „bez testu“. Sahej jen do souborů: ${b.soubory.join(', ')} a do souborů testů, které k nim patří; jiné soubory mohou souběžně měnit jiní agenti. Spouštěj jen dotčené testy a typecheck${rychleText}; plnou suitu nespouštěj, patří bráně. Ve follow-ups nic neškrtej. Necommituj.${standardy}${opakujeSe(faze) ? obnovaVeta('Dluh') : ''}`,
  { label: `fix:kolečko:${faze}:${i + 1}:test`, phase: 'Dluh', agentType: 'dev-pipeline:fix', schema: FIX, ...M.opusM })
// Kontrola testů po opravách várky dluhu (spec B3): položka v opravene_ids bez úplného záznamu v testy (id, test, červený běh) jde do
// jednoho doplňovacího volání svého balíčku. Návrat balíčku se pak složí z obou volání: položka, kterou doplnění odmítlo, už není
// opravená a nese druh „bez testu“ (zůstává otevřená, závěr ji nepřeškrtne). Položka bez testu i bez odmítnutí várku zastaví před bránou.
const maTest = (f, id) => (f && Array.isArray(f.testy) ? f.testy : []).some(t => t && S(t.id).trim() === id && S(t.test).trim() && S(t.cervena).trim())
const doplnTesty = faze => async (balicky, vysledky) => {
  const kDoplneni = balicky.map((b, i) => ({ b, i, bez: vysledky[i] ? (b.polozky || []).filter(x => cisty(vysledky[i].opravene_ids).includes(x.id) && !maTest(vysledky[i], x.id)) : [] })).filter(x => x.bez.length)
  if (!kDoplneni.length) return null
  log(`${faze}: ${kDoplneni.reduce((n, x) => n + x.bez.length, 0)} oprav bez testu v ${kDoplneni.length} balíčcích (${kDoplneni.flatMap(x => x.bez.map(p => p.id)).join(', ')}), každý balíček dostane jedno doplňovací volání`)
  const doplneni = await parallel(kDoplneni.map(x => () => fixDluhTest(faze, x.b, x.i, x.bez)))
  const zbyva = []
  kDoplneni.forEach((x, j) => {
    const f = vysledky[x.i], d = doplneni[j]
    const odm = new Map(((d && d.odmitnuto) || []).filter(o => o && S(o.id).trim()).map(o => [S(o.id).trim(), o]))
    const vracene = x.bez.filter(p => odm.has(p.id))
    const bezOboji = x.bez.filter(p => !odm.has(p.id) && !maTest(d, p.id))
    const jeVracena = id => vracene.some(p => p.id === id)
    const spoj = k => cisty([...(f[k] || []), ...((d && d[k]) || [])])
    vysledky[x.i] = {
      ...f,
      opravene_ids: cisty(f.opravene_ids).filter(id => !jeVracena(id)),
      opraveno: Math.max(0, (Number(f.opraveno) || 0) - vracene.length),
      testy: [...(Array.isArray(f.testy) ? f.testy : []), ...(d && Array.isArray(d.testy) ? d.testy : [])],
      odmitnuto: [...(f.odmitnuto || []).filter(o => !jeVracena(S(o && o.id).trim())), ...vracene.map(p => ({ id: p.id, duvod: S(odm.get(p.id).duvod).trim() || 'k opravě nejde napsat test, který bez ní padá', druh: 'bez testu' }))],
      zmenena_mista: spoj('zmenena_mista'), follow_ups: spoj('follow_ups'), spory: spoj('spory'), jinak_nez_nalez: spoj('jinak_nez_nalez'),
      ...(d ? { typecheck: f.typecheck === true && d.typecheck === true, testy_zelene: f.testy_zelene === true && d.testy_zelene === true, rozsireny_zasah: f.rozsireny_zasah === true || d.rozsireny_zasah === true, rozsireny_popis: cisty([f.rozsireny_popis, d.rozsireny_popis]).join(' | ') } : {}),
      davek: 2,
    }
    if (vracene.length) log(`${faze}: balíček ${x.i + 1}: oprava ${vracene.map(p => p.id).join(', ')} vrácena a položka odmítnuta bez testu, zůstává otevřená`)
    if (bezOboji.length) zbyva.push(`${bezOboji.map(p => `${p.id} „${p.text.slice(0, 120)}“`).join(', ')} (balíček ${x.i + 1}: ${x.b.soubory.slice(0, 3).join(', ')}${d ? '' : `; ${nic(`fix:kolečko:${faze}:${x.i + 1}:test`, 'agent doplnění testu')}`})`)
  })
  return zbyva.length ? `oprava dluhu bez testu ani po doplňovacím volání: ${zbyva.join('; ')}` : null
}
// Review várky (režim údržby, spec B2): po opravách várky, která změnila strom, jedno kolo code-review nad jejím diffem (rozsah opravná
// várka). Blokující nálezy opraví jedna vlna oprav po balíčcích review; druhé kolo review není. Blokující nález, který oprava
// neodstranila (není v opravene_ids: neopravený, odmítnutý, oprava bez výsledku, nález bez balíčku), várku zastaví před bránou, stejně
// jako review bez výsledku: údržbový běh nasazuje sám a neprověřená várka do commitu nejde. Značku obnovy nese review jen v opakování
// várky (níž).
const reviewVarky = (fazeVarky, mista) => runSePredavkou(`${ramec}

Úkol: code-review várky oprav kolečka (${fazeVarky}). Rozsah: VÝHRADNĚ opravná várka: ${mista.join(' | ') || 'viz pracovní strom'} (necommitnuté změny, git diff proti poslednímu commitu); nový soubor posuď celý, co prošlo dřívějším review, znovu nekontroluj. U každé opravy posuď, jestli míří na kořen a jestli nemění chování mimo položku, kterou opravuje. Report do ${rep('code-review', 'varka', fazeVarky.replace(/\s+/g, '-'))}. ${ZADANI_REVIEW}${standardy}${opakujeSe(fazeVarky) ? obnovaVeta('Dluh') : ''}`,
  { label: `review:kolečko:${fazeVarky}`, phase: 'Dluh', agentType: 'dev-pipeline:code-review', schema: REVIEW, ...M.opusH })
const revizeVarky = async (fazeVarky, vysledky, navic) => {
  const opravy = vysledky.filter(Boolean)
  if (!opravy.some(zmenilo)) return null
  const re = await reviewVarky(fazeVarky, cisty(opravy.flatMap(f => f.zmenena_mista || [])))
  if (!re) return `review várky nevrátilo výsledek (${nic(`review:kolečko:${fazeVarky}`, 'code-review agent')})`
  if (re.report_path) st.reports.push(re.report_path)
  st.reviewVarek.varek++; st.reviewVarek.nalezu += Number(re.nalezu) || 0; st.reviewVarek.blokujicich += Number(re.blokujicich) || 0
  log(`${fazeVarky}: review várky: ${re.nalezu} nálezů, ${re.blokujicich} blokujících`)
  if (!(re.blokujicich > 0)) {
    for (const id of cisty(re.follow_up_ids)) st.follow_ups.push(sOsudem(`${id} (FOLLOW-UP z ${S(re.report_path)})`, { oblast: 'review', osud: 'oprava' }))
    return null
  }
  const bal = balickyZ(re)
  const followIds = new Set(cisty(re.follow_up_ids))
  const blokujici = cisty(bal.flatMap(b => b.zdroje.flatMap(z => z.ids))).filter(id => !followIds.has(id))
  if (!blokujici.length) return `review várky hlásí ${re.blokujicich} blokujících nálezů, které nejsou v žádném balíčku k opravě (${S(re.report_path)})`
  if (blokujici.length < re.blokujicich) log(`${fazeVarky}: review várky hlásí ${re.blokujicich} blokujících, balíčky jich jmenují ${blokujici.length}; opravují se jmenované`)
  followMimoBalicky([re])
  const faze = `${fazeVarky} review`
  const vys = await parallel(bal.map((b, i) => () => fixBalicekDavkami(faze, b, i)))
  followZOprav(bal.map((b, i) => ({ f: vys[i], b })), fuMapa([re]))
  vys.filter(Boolean).forEach(sber)
  navic.fixAgentu += vys.filter(Boolean).reduce((s, f) => s + (Number(f.davek) || 1), 0)
  bal.forEach((b, i) => { if ((b.security || (vys[i] && vys[i].security)) && zmenilo(vys[i])) navic.sec.push({ soubory: b.soubory, popis: `${cisty(b.zdroje.flatMap(z => z.ids)).join(', ') || 'bezpečnostní nálezy'}: ${cisty(vys[i].zmenena_mista).slice(0, 6).join('; ')}` }) })
  const zbyla = bal.flatMap((b, i) => {
    const f = vys[i], opravene = new Set(cisty(f && f.opravene_ids))
    return cisty(b.zdroje.flatMap(z => z.ids)).filter(id => !followIds.has(id) && !opravene.has(id)).map(id => {
      const odm = ((f && f.odmitnuto) || []).find(o => o && S(o.id).trim() === id)
      return `${id} (${!f ? nic(`fix:kolečko:${faze}:${i + 1}`, 'fix agent') : odm ? `odmítnuto${S(odm.druh).trim() === 'bez testu' ? ' bez testu' : ''}: ${S(odm.duvod).trim().slice(0, 200)}` : 'oprava ho nevrátila mezi opravenými'})`
    })
  })
  return zbyla.length ? `review várky: blokující nález zůstal neopravený: ${zbyla.join('; ')} (${S(re.report_path)})` : null
}
// Kontrola po opravách várky: nejdřív testy (obecný dluh, spec B3), v režimu údržby pak review várky.
const poVarce = (fazeVarky, testy) => async (balicky, vysledky, navic) => {
  const vadaTestu = testy ? await doplnTesty(fazeVarky)(balicky, vysledky) : null
  if (vadaTestu || !udrzba) return vadaTestu
  return revizeVarky(fazeVarky, vysledky, navic)
}
if (!bezi('dluh')) log('dluh: fáze není v args.faze, přeskočena')
else if (!a.plugin_root) log('dluh: bez plugin_root se vlna dluhu nekoná (skript follow-ups.py)')
else {
  // Položka vzatá v dřívější várce se do další nevrátí: vylučuje se podle řádku a, když řádek chybí, podle normalizovaného textu
  // (follow-ups se mezi várkami nemění, škrtá až závěr); nic se tak nepřeškrtne dvakrát (review 1.10.0 N15). Seznamy jsou společné
  // várkám čitelnosti i obecného dluhu, číslování položek (D1, D2, …) běží přes oba druhy.
  const normText = t => S(t).replace(/\s+/g, ' ').trim().toLowerCase()
  const vynech = [], vzateTexty = new Set()
  let vzato = 0
  // Text za značkami řezu a osudu začíná „čitelnost:“ (tvar, který zapisuje stavba i kolečko z E2E).
  const jeCitelnost = t => /^(?:\[[^\]]*\]\s*)*čitelnost:/i.test(S(t).trim())
  // Várky jednoho druhu. Vrací detail selhání brány nebo commitu (kolečko končí fází dluh), u várky zastavené kontrolou objekt
  // {detail, navic} s polem zastavena_varka pro návrat, jinak null.
  const selhaniVarky = x => typeof x === 'string' ? selhani('dluh', x) : selhani('dluh', x.detail, x.navic)
  const varky = async d => {
    for (let varka = 1; varka <= d.max; varka++) {
      const kde = varka > 1 ? `${d.jmeno} (várka ${varka})` : d.jmeno
      const sd = await d.sber(varka)
      const polozkyVarky = []
      const bal = sd ? (sd.balicky || []).map(b => ({ soubory: cisty((b && b.soubory || []).map(norm)), polozky: (b && b.polozky || []).filter(x => x && S(x.id).trim() && S(x.text).trim()).map(x => ({ id: S(x.id).trim(), text: (t => t.length > 600 ? `${t.slice(0, 599)}…` : t)(S(x.text).trim()), ...(Number(x.radek) > 0 ? { radek: Math.round(Number(x.radek)) } : {}), ...(S(x.misto).trim() ? { misto: S(x.misto).trim().slice(0, 200) } : {}) })) })).filter(b => b.soubory.length && b.polozky.length).slice(0, 8) : []
      let opakovane = 0, cizi = 0
      for (const b of bal) {
        b.polozky = b.polozky.filter(x => {
          if ((x.radek && vynech.includes(x.radek)) || vzateTexty.has(normText(x.text)) || polozkyVarky.some(y => normText(y.text) === normText(x.text))) { opakovane++; return false }
          if (d.jen && !d.jen(x.text)) { cizi++; return false }
          return polozkyVarky.length < DLUH_VARKA && !polozkyVarky.some(y => y.id === x.id) && polozkyVarky.push(x)
        })
      }
      if (cizi) log(`${kde}: ${cizi} položek${d.cizi}`)
      if (opakovane) log(`${kde}: ${opakovane} položek vzatých v dřívější várce nebo zdvojených (podle řádku nebo textu) vyřazeno`)
      const balicky = bal.filter(b => b.polozky.length).map(b => ({ soubory: b.soubory, security: false, zdroje: [{ report: `${cwd}/docs/follow-ups.md`, ids: b.polozky.map(x => x.id) }], polozky: b.polozky }))
      if (!sd) { log(`${kde}: agent sběru nevrátil výsledek, ${varka > 1 ? 'další várka se nekoná' : d.nekona}`); break }
      if (S(sd.chyba).trim()) { log(`${kde}: ${S(sd.chyba).slice(0, 200)}; ${varka > 1 ? 'další várka se nekoná' : d.nekona}`); break }
      d.poSberu(sd)
      if (!balicky.length) { log(varka > 1 ? `${kde}: ${d.zadnaDalsi}` : `${d.jmeno}: ${d.zadna}`); break }
      log(`${kde}: ${polozkyVarky.length} položek v ${balicky.length} balíčcích (${d.souhrnSberu(sd)})`)
      const fazeVarky = varka > 1 ? `${d.jmeno} ${varka}` : d.jmeno
      const pustVarku = () => vlna(fazeVarky, 'Dluh', `${d.zprava}${varka > 1 ? ` (várka ${varka})` : ''}`, sluc(balicky), new Map(), d.fixer, d.testy || udrzba ? poVarce(fazeVarky, d.testy) : null)
      // Várka, kterou zastavila kontrola testů nebo review, se odloží stranou (review B1). Při obnově od fáze dluh se první taková
      // várka jednou zopakuje živě; sběry z oprav prvního průchodu (follow-ups, odmítnuté, reporty) se před opakováním vrátí.
      const snimek = { follow_ups: [...st.follow_ups], spory: [...st.spory], odmitnute: [...st.odmitnute], jinak: [...st.jinak], reports: [...st.reports], reviewVarek: { ...st.reviewVarek } }
      let vd = await pustVarku()
      let zastaveni = !vd.ok && vd.neprovereno ? await zastavVarku(fazeVarky, S(vd.detail)) : null
      if (zastaveni && zastaveni.odlozeno && obnovaOdDluhu && !opakovaniVarky && !agentiDole) {
        opakovaniVarky = { faze: fazeVarky, patch: zastaveni.patch }
        log(`${kde}: várka zastavená na kontrole se při obnově od fáze dluh jednou opakuje${zastaveni.patch ? `, opravy přerušeného průchodu jsou v ${zastaveni.patch}` : ''}`)
        Object.assign(st, snimek)
        vd = await pustVarku()
        zastaveni = !vd.ok && vd.neprovereno ? await zastavVarku(fazeVarky, S(vd.detail)) : null
      }
      const fixy = (vd.vysledky || []).filter(Boolean)
      const opravene = new Set(fixy.flatMap(f => cisty(f.opravene_ids)))
      const uzVyresene = new Set(fixy.flatMap(f => cisty(f.uz_vyreseno_ids)).filter(id => !opravene.has(id)))
      const textId = new Map(polozkyVarky.map(x => [x.id, x.text]))
      st.dluhOpravene.push(...polozkyVarky.filter(x => opravene.has(x.id)).map(x => x.text))
      st.dluhUzVyresene.push(...polozkyVarky.filter(x => uzVyresene.has(x.id)).map(x => x.text))
      for (const o of fixy.flatMap(f => f.odmitnuto || [])) {
        const t = textId.get(S(o && o.id).trim())
        if (t && (o.druh === 'mimo soubory balíčku' || o.druh === 'nový mechanismus') && !st.kandidati.some(k => k.polozka === t)) st.kandidati.push({ polozka: t, duvod: o.druh })
      }
      const opravenoVarky = polozkyVarky.filter(x => opravene.has(x.id)).length, uzVarky = polozkyVarky.filter(x => uzVyresene.has(x.id)).length
      // Odmítnuté „bez testu“ (spec B3) zůstávají otevřené a závěr je nepřeškrtne; návrat nese jejich počet.
      const bezTestuVarky = d.testy ? polozkyVarky.filter(x => !opravene.has(x.id) && fixy.some(f => (f.odmitnuto || []).some(o => o && S(o.id).trim() === x.id && o.druh === 'bez testu'))).length : 0
      vzato += polozkyVarky.length
      vynech.push(...polozkyVarky.map(x => x.radek).filter(Boolean))
      for (const x of polozkyVarky) vzateTexty.add(normText(x.text))
      d.pocty.polozek += polozkyVarky.length; d.pocty.opraveno += opravenoVarky; d.pocty.uz_vyreseno += uzVarky; d.pocty.varek = varka
      d.pocty.bez_testu = (d.pocty.bez_testu || 0) + bezTestuVarky
      d.zapis()
      log(`${kde}: opraveno ${opravenoVarky}, už vyřešeno ${uzVarky}, odmítnuto nebo neopraveno ${polozkyVarky.length - opravenoVarky - uzVarky}${bezTestuVarky ? `, z toho bez testu ${bezTestuVarky}` : ''}`)
      if (!vd.ok) return zastaveni ? zastaveni.selhani : S(vd.detail)
      if (!opravenoVarky && !uzVarky) { log(`${kde}: várka nic nevyřídila, další várka se nekoná`); break }
    }
    return null
  }
  // Várky čitelnosti: celkem a položky bez místa hlásí sběr; zbyva = otevřené položky čitelnosti, které po kolečku zůstanou ve follow-ups
  // (odmítnuté a neopravené, bez nalezeného místa a ty nad strop várek).
  const cit = { polozek: 0, opraveno: 0, uz_vyreseno: 0, varek: 0 }
  const bezMistaRadky = []
  let citCelkem = 0, bezMista = 0, citZjisteno = false
  const zapisCitelnost = () => { st.dluh = { ...st.dluh, citelnost: { polozek: cit.polozek, opraveno: cit.opraveno, zbyva: citZjisteno ? Math.max(0, Math.max(citCelkem, cit.polozek) - cit.opraveno - cit.uz_vyreseno) : null } } }
  // Obnova po várce, kterou nešlo odložit (od_faze „dluh:odlozit“): zbytky jdou stranou jako první krok fáze, živě a se značkou
  // obnovy. Cache fáze tím končí, várky běží znovu od sběru nad čistým stromem. Když odložení neprojde ani teď, fáze nepokračuje.
  if (obnovaOdlozit) {
    const z = await zastavVarku('zbytky', 'obnova po zastavené várce, jejíž neprověřené opravy zůstaly v pracovním stromě', true)
    if (!z.odlozeno) return selhaniVarky(z.selhani)
  }
  if (!varekCitelnosti) log('dluh čitelnost: várky se nepouští (varky_citelnosti 0)')
  const selhaniCit = await varky({
    jmeno: 'dluh čitelnost', max: varekCitelnosti, zprava: 'kolecko: čitelnost z follow-ups', fixer: fixDluhCitelnost, jen: jeCitelnost, pocty: cit, zapis: zapisCitelnost,
    cizi: ', jejichž text nezačíná „čitelnost:“, vyřazeno (zůstávají obecnému dluhu)',
    sber: varka => sberCitelnosti(varka, vynech, vzato, bezMistaRadky),
    poSberu: sd => {
      if (sd.celkem != null && sd.celkem !== '' && Number.isFinite(Number(sd.celkem))) citZjisteno = true
      citCelkem = Math.max(citCelkem, Number(sd.celkem) || 0)
      for (const r of (Array.isArray(sd.bez_mista_radky) ? sd.bez_mista_radky : []).map(Number).filter(r => r > 0 && !bezMistaRadky.includes(r))) bezMistaRadky.push(Math.round(r))
      bezMista = Math.max(bezMista, bezMistaRadky.length, Number(sd.bez_mista) || 0)
    },
    souhrnSberu: sd => `otevřených položek čitelnosti celkem ${Number(sd.celkem) || '?'}${Number(sd.bez_mista) > 0 ? `, bez nalezeného místa vynecháno ${Number(sd.bez_mista)}` : ''}`,
    nekona: 'várky čitelnosti se nekonají', zadna: 'žádná položka čitelnosti k opravě', zadnaDalsi: 'žádná další položka čitelnosti',
  })
  zapisCitelnost()
  if (cit.polozek || citCelkem) log(`dluh čitelnost: ${cit.polozek} položek ve ${cit.varek} várkách, opraveno ${cit.opraveno}, už vyřešeno ${cit.uz_vyreseno}${bezMista ? `, bez nalezeného místa ${bezMista}` : ''}; ve follow-ups zůstává ${st.dluh.citelnost.zbyva} otevřených položek čitelnosti${cit.varek >= varekCitelnosti && st.dluh.citelnost.zbyva > 0 ? ` (strop ${varekCitelnosti} várek)` : ''}`)
  if (selhaniCit != null) return selhaniVarky(selhaniCit)
  const obecny = { polozek: 0, opraveno: 0, uz_vyreseno: 0, varek: 0 }
  // Obecný dluh položky čitelnosti nebere nikdy (review N1): ani ty, které várky čitelnosti nevzaly (bez nalezeného místa, nad strop várek,
  // zbylé po várce, která nic nevyřídila). Ty zůstávají ve follow-ups (spec N2) a dluh.citelnost.zbyva je tak pravdivé; obecný fix by je
  // opravil bez zúžení čitelnosti a závěr přeškrtl, ačkoli je návrat dál počítá jako otevřené.
  if (!varekDluhu) log('dluh: várky obecného dluhu se nepouští (varky_dluhu 0)')
  const selhaniDluhu = await varky({
    jmeno: 'dluh', max: varekDluhu, zprava: 'kolecko: dluh z follow-ups', fixer: fixDluh, pocty: obecny, testy: true,
    jen: x => !jeCitelnost(x), cizi: ' čitelnosti vyřazeno (zůstávají ve follow-ups, obecný dluh je nebere)',
    zapis: () => { st.dluh = { ...st.dluh, polozek: obecny.polozek, opraveno: obecny.opraveno, odmitnuto: obecny.polozek - obecny.opraveno - obecny.uz_vyreseno, uz_vyreseno: obecny.uz_vyreseno, varek: obecny.varek, bez_testu: obecny.bez_testu || 0 } },
    sber: varka => sberDluhu(varka, vynech, vzato),
    poSberu: () => {},
    souhrnSberu: sd => `otevřených [oprava] celkem ${Number(sd.celkem) || '?'}${Number(sd.bez_cesty) > 0 ? `, s neexistující cestou vyřazeno ${Number(sd.bez_cesty)}` : ''}`,
    nekona: 'vlna se nekoná', zadna: 'žádná položka [oprava] k opravě', zadnaDalsi: 'žádná další položka [oprava]',
  })
  if (selhaniDluhu != null) return selhaniVarky(selhaniDluhu)
  if (st.kandidati.length) log(`dluh: ${st.kandidati.length} kandidátů mini-řezu (mimo soubory balíčku, nový mechanismus) jde orchestrátorovi`)
}

// ---------- 3. bezpečnost ----------
let metodiky = 'bezpečnost přeskočena'
if (!bezi('bezpecnost')) log('bezpečnost: fáze není v args.faze, přeskočena')
else {
  vstup('Bezpečnost')
  const [sc, ss] = await parallel([() => secCocka(), () => secSkill()])
  for (const r of [sc, ss]) if (r && r.report_path) st.reports.push(r.report_path)
  if (!sc && !ss) return selhani('bezpečnost', `ani jedna bezpečnostní metodika nevrátila výsledek (${nic('security:kolečko:čočka', 'čočka')}; ${nic('security:kolečko:security-review', 'security-review')})`)
  st.security.nalezu = (sc ? sc.nalezu : 0) + (ss ? ss.nalezu : 0)
  st.security.blokujicich = (sc ? sc.blokujicich : 0) + (ss ? ss.blokujicich : 0)
  metodiky = `čočka ${sc ? `${sc.nalezu} nálezů` : 'bez výsledku'}; ${ss ? `${S(ss.metodika) || 'security-review'} ${ss.nalezu} nálezů` : 'security-review bez výsledku'}`
  log(`bezpečnost: ${metodiky}`)
  const bs = sluc([...balickyZ(sc), ...balickyZ(ss)]).map(b => ({ ...b, security: true }))
  followMimoBalicky([sc, ss])
  const vs = await vlna('bezpečnost', 'Bezpečnost', 'kolecko: bezpečnost', bs, fuMapa([sc, ss]))
  if (!vs.ok) return selhani('bezpečnost', vs.detail)
}

// ---------- 4. deploy a E2E ----------
// Kolečko s args.faze (1.13.0, spec A4) nasazuje a měří E2E jen tehdy, když některá oprava změnila strom: bez změny není co nasadit
// ani přeměřit a návrat nese deploy i E2E se stavem „nevztahuje-se“. Bez pole faze se nasazuje a měří vždy.
// Při obnově se nepřeskakuje nikdy (review B2): „žádná oprava strom nezměnila“ platí jen pro průchod bez obnovy, který fáze oprav
// proběhl sám. Obnova, která cache mine, opravy přerušeného běhu znovu nenajde (jsou commitnuté nebo leží ve stromu), a přeskočení
// by je nechalo nenasazené nebo je smetlo do commitu závěru bez brány.
if (fazeJen && !stromZmenen && !obnova && !srovnani) {
  log('deploy a E2E: žádná oprava kolečka nezměnila strom, nasazení a E2E se nevztahují; závěr proběhne')
  st.deploy = { stav: 'nevztahuje-se' }
  st.e2e = { vysledek: 'nevztahuje-se' }
  return zaver()
}
vstup('Deploy a E2E')
// Brána před nasazením jen nad změněným stromem (1.7.0): v běhu sonnet-5-5 běžela minutu po zelené bráně bezpečnosti nad týmž stromem
// (4,7 min). Zelená brána platí, když po ní žádný fix agent nesahal do stromu a při obnově byla přeměřená v tomto běhu (fáze
// od od_faze dál); brána z cache přerušeného běhu strom po zásahu člověka nezná.
const branaPlati = zelenaBrana && (!obnova || FAZE.findIndex(([t]) => t === zelenaBrana) >= obnova.od)
if (branaPlati) log(`brána před nasazením: poslední brána (po fázi ${zelenaBrana}) je zelená a od ní žádná oprava nesahala do stromu, znovu se nepouští`)
else { const bd = await brana('před nasazením', 'Deploy a E2E'); if (!bd.ok) return selhani('deploy', bd.detail) }
let d = await deploy(1, 'nasazení oprav')
if (!d) return selhaniDeploye(d, 1)
if (nenasazeno(d)) { st.deploy = zapisDeploy(d); return selhaniDeploye(d, 1) }
sberCommit(d)
st.deploy = zapisDeploy(d)
log(`deploy: ${d.stav}, commit ${d.commit}`)
// Bez společných souborů a dotčených řezů stačí zkouška kritických cest, kterou pustilo nasazení.
if (srovnani && !srovnani.soubory.length && !srovnani.rezy.length) {
  log('E2E: sloučení nezměnilo žádný společný soubor, měří ho kritické cesty nasazení')
  st.e2e = { vysledek: 'nevztahuje-se' }
  return zaver()
}
const se = await sestavE2E()
if (!se) return selhani('e2e', nic('e2e-scénáře:kolečko', 'agent E2E scénářů kolečka'))
nastavSkupiny(se.e2e_sekce, se.kriterii)
log(`E2E scénáře kolečka: ${se.kriterii} kritérií${se.poznamka ? ` (${S(se.poznamka).slice(0, 120)})` : ''}`)
// Součty sekcí předem (spec G1): odhad doby a sekce s čekáním. Živé kusy se od 1.12.0 nesčítají (spec A6): Povolení je na účel a hranice,
// ne na počet zápisů, a součet kusů není s čím porovnat.
if (e2eSekce.length) {
  const soucetSekci = f => e2eSekce.reduce((n, s) => n + (Number(s[f]) || 0), 0)
  log(`E2E sekce kolečka: ${e2eSekce.length} sekcí, odhad ${soucetSekci('doba')} min, s čekáním ${e2eSekce.filter(s => Number(s.cekani) > 0).length}${e2eSkupiny.length >= 2 ? `, ${e2eSkupiny.length} skupin verifikátorů` : ', jeden verifikátor'}`)
}
// Kritérium, které nejde změřit bez rozšíření Povolení, jde majiteli jako otázka (1.7.0), ne jako vadné kritérium po E2E.
// V režimu údržby (spec B2) se Povolení nerozšiřuje: takové kritérium jde do jen_testem, ne majiteli; i když ho agent vrátil v rozhodnuti.
if (udrzba) {
  st.jenTestem = cisty([...cisty(se.jen_testem), ...cisty(se.rozhodnuti)]).map(x => x.slice(0, 400))
  if (st.jenTestem.length) log(`E2E scénáře kolečka: ${st.jenTestem.length} kritérií mimo stálé Povolení vynecháno, opravu dokládá jen test (jen_testem)${cisty(se.rozhodnuti).length ? `; ${cisty(se.rozhodnuti).length} z nich agent vrátil v rozhodnuti` : ''}`)
} else for (const x of cisty(se.rozhodnuti)) st.rozhodnuti.push(`[E2E kolečka · Povolení] ${x} · otázka: rozšířit Povolení, nebo čekat`)
// Normalizace E2E (1.8.0, § 2.2, jako ve stavbě): fail_kriteria jako objekty {kriterium, selhani} (starší návrat: řetězce) jdou dál jako
// řetězce; prostredi jen s důkazem (bez důkazu FAIL); vada nasazení v prostredi_nasazeni (starší návrat: text v prostredi).
const vadaNasazeni = x => S(typeof (x && x.prostredi) === 'string' ? x.prostredi : x && x.prostredi_nasazeni).trim()
const normE2E = (x, kdo = 'E2E') => {
  // Čísla bez jmen (FAIL nad počet jmenovaných, PASS bez seznamu) se berou z návratu dřív, než normalizace seznamy změní.
  bezJmenE2E(x)
  const failObj = (x.fail_kriteria || []).filter(f => f && (typeof f === 'string' ? f.trim() : S(f.kriterium).trim()))
  x.fail_kriteria = cisty(failObj.map(f => typeof f === 'string' ? f : `${S(f.kriterium).trim()}${S(f.selhani).trim() ? `: ${S(f.selhani).trim()}` : ''}`.slice(0, 400)))
  x.prostredi_nasazeni = vadaNasazeni(x)
  const pk = (typeof x.prostredi === 'string' ? [] : x.prostredi || []).filter(y => y && typeof y === 'object' && S(y.kriterium).trim())
  const bezDukazu = pk.filter(y => !S(y.dukaz).trim())
  x.prostredi = pk.filter(y => S(y.dukaz).trim()).map(y => ({ kriterium: S(y.kriterium).trim().slice(0, 200), sekce: S(y.sekce).trim().slice(0, 120), dukaz: S(y.dukaz).trim().slice(0, 600), navrh: S(y.navrh).trim().slice(0, 300) }))
  if (bezDukazu.length) { log(`E2E: ${bezDukazu.length} kritérií prostředí bez důkazu, počítají se jako FAIL`); x.fail_kriteria.push(...bezDukazu.map(y => `${S(y.kriterium).trim()} (prostředí bez důkazu)`)) }
  x.citelnost = (x.citelnost || []).filter(y => y && typeof y === 'object' && S(y.co).trim()).map(y => ({ plocha: S(y.plocha).trim().slice(0, 160), co: S(y.co).trim().slice(0, 400), proc: S(y.proc).trim().slice(0, 300) }))
  // Počty až z normalizovaných seznamů (spec I2): prostředí bez důkazu už je mezi FAIL.
  return spoctiE2E(x, kdo)
}
const bezDuplicitCit = xs => { const v = new Map(); for (const x of xs) v.set(textKrit(`${S(x && x.plocha)}|${S(x && x.co)}`), x); return [...v.values()] }
const citelnostText = xs => (xs || []).map(x => `${S(x.plocha).trim()}: ${S(x.co).trim()}${S(x.proc).trim() ? ` (${S(x.proc).trim()})` : ''}`)
// Obnova s jen_kriteria (spec G2): verdikty ostatních kritérií z minulého kola a přeměřené se složí jako kolo 2, přeměřené kritérium se nepočítá dvakrát.
// zmerena = kritéria výběru, která návrat obnovy přeměřil (jmenuje je, nebo je nesou jeho čísla bez jmen); ostatní kritéria výběru si drží
// verdikt minulého kola.
const slozJenKriteria = (minule, x, zmerena) => {
  const ost = (minule.kriteria || []).filter(y => y && S(y.kriterium).trim() && !zmerena.some(j => stejneKrit(j, y.kriterium)))
  const dle = v => ost.filter(y => y.verdikt === v)
  const popisem = y => `${S(y.kriterium).trim()}${S(y.popis).trim() ? `: ${S(y.popis).trim()}` : ''}`
  // Převzaté verdikty jdou do seznamů k přeměřeným a počty se z nich skládají znovu (spec I2).
  return spoctiE2E({ ...x, spocteno: true, pass_kriteria: [...dle('pass').map(y => S(y.kriterium).trim()), ...(x.pass_kriteria || [])],
    fail_kriteria: cisty([...dle('fail').map(popisem), ...(x.fail_kriteria || [])]), castecna_kriteria: [...dle('castecne').map(popisem), ...(x.castecna_kriteria || [])], vadna_kriteria: [...dle('vadne').map(popisem), ...(x.vadna_kriteria || [])],
    prostredi: [...dle('prostredi').map(y => ({ kriterium: S(y.kriterium).trim(), sekce: '', dukaz: S(y.popis).trim() || 'verdikt z minulého kola', navrh: '' })), ...(x.prostredi || [])],
    zavazne_mimo_ak: cisty([...(minule.zavazne_mimo_ak || []), ...(x.zavazne_mimo_ak || [])]), kosmeticke: cisty([...(minule.kosmeticke || []), ...(x.kosmeticke || [])]), prenesena_kriteria: ost.length,
    report_path: [minule.report_path, x.report_path].filter(Boolean).join(' + ') })
}
// Kolo 2 nad jmenovanými FAIL kola 1 (jako slozE2E stavby): verdikt kola 2 přepisuje FAIL kola 1, ostatní verdikty kola 1 platí dál a mezi
// koly u nich vyhrává horší. FAIL kola 1, který kolo 2 nejmenuje, se bez FAIL v kole 2 počítá jako pass a log ho jmenuje; kritérium vyjmuté
// kvůli kroku mimo Povolení se neměřilo a čeká na majitele (bez_verdiktu).
const slozE2E = (e1, e2, vyjmuta, zKola1) => {
  const m1 = mapaE2E(e1), klice2 = [...mapaE2E(e2).keys()]
  const vKole2 = fk => klice2.some(x => stejneKrit(x, fk))
  const neFail = t => m1.get(klicKrit(t)) !== 'fail'
  const fail1 = cisty(e1.fail_kriteria)
  const mlcky0 = fail1.filter(fk => !vyjmuta.includes(fk) && !vKole2(fk))
  // Čísla kola 2 bez jmen patří mlčky přeměřeným FAIL kola 1 (jako slozE2E stavby, review N3): FAIL bez jmen platí celý, PASS bez jmen
  // jen do počtu mlčky přeměřených, které FAIL nepokryl; zbytek mlčky je pass. Jinak se totéž kritérium počítalo dvakrát.
  const fb2 = Number(e2.fail_bez_jmen) || 0, pb2 = Number(e2.pass_bez_jmen) || 0
  const failKryje = Math.min(fb2, mlcky0.length), passKryje = Math.min(pb2, mlcky0.length - failKryje)
  const mlcky = mlcky0.slice(failKryje + passKryje)
  if (failKryje + passKryje) log(`E2E 2: ${mlcky0.length} kritérií, která v kole 1 selhala, kolo 2 nejmenuje; ${failKryje + passKryje} z nich nesou čísla kola 2 bez jmen (fail ${failKryje}, pass ${passKryje})`)
  if (mlcky.length) log(`E2E 2: verifikátor nevrátil verdikt u ${mlcky.length} kritérií, která v kole 1 selhala (${mlcky.join(' | ').slice(0, 300)}); bez FAIL v kole 2 se počítají jako pass`)
  return spoctiE2E({ ...e2, ...zKola1, fail_bez_jmen: fb2, pass_bez_jmen: (Number(e1.pass_bez_jmen) || 0) + passKryje, spocteno: true,
    vadna_kriteria: cisty([...(e1.vadna_kriteria || []).filter(neFail), ...(e2.vadna_kriteria || [])]), prostredi: [...(e1.prostredi || []).filter(x => neFail(x && x.kriterium)), ...(e2.prostredi || [])],
    castecna_kriteria: [...(e1.castecna_kriteria || []), ...(e2.castecna_kriteria || [])], pass_kriteria: [...(e1.pass_kriteria || []), ...mlcky.map(fk => znackaKrit(fk) || fk), ...(e2.pass_kriteria || [])],
    bez_verdiktu: [...(e1.bez_verdiktu || []), ...fail1.filter(fk => vyjmuta.includes(fk) && !vKole2(fk))] })
}
const verdikt = e => (e.fail > 0 || (e.fail_kriteria || []).length) ? 'fail' : (e.vadna_kriteria || []).length ? 'vada-kriteria' : (e.prostredi || []).length ? 'prostredi' : e.castecne > 0 ? 'pass-castecne' : 'pass'
const zapisE2E = e => { st.e2e = { vysledek: verdikt(e), celkem: e.celkem, pass: e.pass, castecne: e.castecne, fail: e.fail, castecna_kriteria: e.castecna_kriteria || [], vadna_kriteria: e.vadna_kriteria || [], prostredi: (e.prostredi || []).map(x => x.kriterium), ...(e.citelnost && e.citelnost.length ? { citelnost: citelnostText(e.citelnost).slice(0, 8).map(t => t.slice(0, 240)), citelnost_pocet: e.citelnost.length } : {}), ...(cisty(e.prenesene_sekce).length ? { prenesene_sekce: cisty(e.prenesene_sekce) } : {}), ...(e.prenesena_kriteria ? { prenesena_kriteria: e.prenesena_kriteria } : {}) } }
let e = null
if (jenKriteria.length && !runtimeDopad) log('obnova.jen_kriteria: kolečko bez runtime dopadu přeměří všechna kritéria')
if (jenKriteria.length && runtimeDopad) {
  const minule = await e2eMinule()
  const znama = minule ? (minule.kriteria || []).filter(y => y && S(y.kriterium).trim()) : []
  if (!znama.length) log('obnova.jen_kriteria: verdikty minulého kola nejde přečíst, přeměří se všechna kritéria')
  else {
    log(`obnova.jen_kriteria: přeměří se ${jenKriteria.length} kritérií, zbytek z ${znama.length} verdiktů minulého kola se přebírá`)
    const x = await e2e(1, { jen: jenKriteria, report: rep('e2e', 'obnova', '1') })
    if (e2eNic(x, 1)) return selhani('e2e', e2eNic(x, 1))
    normE2E(x, 'E2E obnovy')
    if (vadaNasazeni(x)) { st.reports.push(x.report_path); return selhani('deploy', `E2E hlásí vadu nasazení: ${vadaNasazeni(x).slice(0, 600)}`) }
    // Neproběhlo není spadlo, po značkách (review N2): stráž nad počtem pustila návrat, který místo kritéria z výběru jmenoval kritérium
    // mimo něj, a FAIL přeměřovaného kritéria zmizel. Kritérium výběru, které návrat nejmenuje a nenesou ho ani jeho čísla bez jmen (ta
    // patří nejmenovaným kritériím výběru), si drží verdikt minulého kola; bez něj by jeho FAIL zmizel a obnova selže.
    const klice = [...mapaE2E(x).keys()]
    const nejmenovana = jenKriteria.filter(j => !klice.some(k => stejneKrit(k, j)))
    const cislaBez = Math.min(nejmenovana.length, (Number(x.fail_bez_jmen) || 0) + (Number(x.pass_bez_jmen) || 0))
    const drzi = nejmenovana.slice(cislaBez)
    const bezVerdiktu = drzi.filter(j => !znama.some(y => stejneKrit(j, y.kriterium)))
    if (bezVerdiktu.length) { st.reports.push(x.report_path); return selhani('e2e', `obnova.jen_kriteria: verifikátor nevrátil verdikt u ${bezVerdiktu.join(' | ')} a minulé kolo ho nemá`) }
    if (drzi.length) log(`obnova.jen_kriteria: verifikátor nevrátil verdikt u ${drzi.join(' | ')}; platí verdikt minulého kola`)
    e = slozJenKriteria(minule, x, jenKriteria.filter(j => !drzi.includes(j)))
  }
}
if (!e) e = await e2e(1)
if (e2eNic(e, 1)) return selhani('e2e', e2eNic(e, 1))
normE2E(e, 'E2E 1')
// Vada nasazení (nasazená revize není commit kolečka, přihlášení nefunguje) není nález pro fix agenta: kolečko selže ve fázi deploy a obnova jde od ní.
if (vadaNasazeni(e)) { st.reports.push(e.report_path); return selhani('deploy', `E2E hlásí vadu nasazení: ${vadaNasazeni(e).slice(0, 600)}`) }
st.reports.push(e.report_path); zapisE2E(e)
log(`E2E 1: ${verdikt(e)} (${e.pass}/${e.celkem}, částečně ${e.castecne}, fail ${e.fail}, vadná ${(e.vadna_kriteria || []).length}${e.prostredi.length ? `, prostředí ${e.prostredi.length}` : ''}${e.citelnost.length ? `, čitelnost ${e.citelnost.length}` : ''}${e2eSkupiny.length >= 2 && !jenKriteria.length ? `, ${e2eSkupiny.length} verifikátoři` : ''}${e.prenesena_kriteria ? `, převzato verdiktů ${e.prenesena_kriteria}` : ''})`)
if (verdikt(e) === 'fail') {
  zmenyOpravyE2E = new Set()
  const fe = await fixE2E(e, 1); sber(fe)
  // Nový krok nad platformou z opravy (§ 2.4, jako ve stavbě): s oporou v Povolení jde do nasazení jako další krok; bez opory se
  // oprava nenasadí (jen commit), kritérium jde majiteli jako otázka a kolo 2 ho nepřeměřuje.
  const nove = (fe && fe.novy_krok_po_nasazeni || []).filter(x => x && S(x.krok).trim()).map(x => ({ krok: S(x.krok).trim().slice(0, 300), duvod: S(x.duvod).trim().slice(0, 300), opora: S(x.opora).trim().slice(0, 300), kriterium: S(x.kriterium).trim().slice(0, 160) }))
  const sOporou = nove.filter(x => x.opora), bezOpory = nove.filter(x => !x.opora)
  const failKola1 = cisty(e.fail_kriteria)
  const vyjmuta = bezOpory.length ? (bezOpory.some(x => !x.kriterium) ? failKola1 : failKola1.filter(fk => bezOpory.some(x => stejneKrit(x.kriterium, fk)))) : []
  if (bezOpory.length) {
    log(`oprava po E2E vyžaduje krok nad platformou bez opory v Povolení (${bezOpory.map(x => x.krok).join(' | ').slice(0, 200)}): krok se neprovede, kód se nasadí bez něj, ${vyjmuta.length} kritérií jde majiteli jako otázka`)
    for (const x of bezOpory) st.rozhodnuti.push({ typ: 'novy_krok', kriterium: x.kriterium || vyjmuta.join(' | ').slice(0, 300), krok: x.krok, duvod: x.duvod })
  }
  if (sOporou.length) log(`oprava po E2E přidává krok po nasazení s oporou v Povolení: ${sOporou.map(x => x.krok).join(' | ').slice(0, 200)}`)
  // Oprava po E2E, která změnila kód, projde bránou (1.6.0, běh web-rijen: řezy 4 a 10 šly do nasazení bez brány); kód mimo apps
  // a packages bránou a jen commitem bez nasazení, jen docs commitem, oprava bez změny ani commitem. Krok s oporou vynutí nasazení;
  // krok bez opory nasazení nebrání (review N5): kód se nasadí bez něj a kolo 2 přeměří jen kritéria, která ten krok nepotřebují.
  const zasah = zasahOpravy(fe)
  if (zasah === 'kod' || zasah === 'mimo') await revizeOpravy(fe, 'opravy po E2E', 'oprava-e2e')
  const nasadit = sOporou.length ? 'kod' : zasah
  if (nasadit === 'kod') {
    if (zasah === 'kod' || zasah === 'mimo') { const bo = await brana('oprava po E2E', 'Deploy a E2E'); if (!bo.ok) return selhani('e2e', `oprava po E2E neprošla bránou: ${bo.detail}`) }
    const d2 = await deploy(2, 'oprava po E2E', secPoE2E, sOporou); if (!d2 || nenasazeno(d2)) return selhaniDeploye(d2, 2)
    sberCommit(d2); secPoE2E.length = 0
    d = d2; st.deploy = zapisDeploy(d)
  } else if (nasadit === 'mimo' || nasadit === 'docs') {
    if (zasah === 'mimo') { const bo = await brana('oprava po E2E', 'Deploy a E2E'); if (!bo.ok) return selhani('e2e', `oprava po E2E neprošla bránou: ${bo.detail}`) }
    const co = await commit('oprava po E2E', 'kolecko: oprava po E2E', 'Deploy a E2E', secPoE2E)
    if (!co || co.stav === 'failed') { sberSecurity(co); return selhani('e2e', co ? `commit opravy po E2E selhal: ${S(co.duvod)}` : nic('commit:kolečko:oprava po E2E', 'deploy agent (commit)')) }
    sberCommit(co); secPoE2E.length = 0
  } else log('E2E 1: oprava nic nezměnila, kolo 2 bez nového nasazení')
  const e1 = e
  // Kolo 2 přeměří jen jmenovaná FAIL kritéria kola 1 (bez kritérií vyjmutých kvůli kroku mimo Povolení). Když kolo 1 hlásí víc FAIL,
  // než jich jmenuje, nejde říct která, a kolo 2 měří všechna (revize 1.4.0: fail 2 bez jmen dal kolu 2 prázdný seznam a kolečko
  // prošlo bez přeměření). Bez runtime dopadu měří kolo 2 všechna kritéria vždy a skládat ho s kolem 1 by počty zdvojilo.
  const jmenovana = failKola1.filter(fk => !vyjmuta.includes(fk))
  const vse = !runtimeDopad || (Number(e1.fail_bez_jmen) || 0) > 0
  if (vse && runtimeDopad) log(`E2E 1: fail ${e1.fail}, z toho ${e1.fail_bez_jmen} bez jmen; kolo 2 přeměří všechna`)
  if (!vse && !jmenovana.length) {
    log('E2E: kolo 2 se nekoná, všechna FAIL kritéria kola 1 čekají na rozhodnutí majitele (krok mimo Povolení)')
    e = spoctiE2E({ ...e1, fail_bez_jmen: 0, fail_kriteria: [], bez_verdiktu: [...(e1.bez_verdiktu || []), ...failKola1] }); zapisE2E(e)
  } else {
    const prenos = vse && runtimeDopad ? skupinyKPrenosu(zmenyOpravyE2E) : new Set()
    zmenyOpravyE2E = null
    if (prenos.size) log(`E2E: ${prenos.size} ${prenos.size === 1 ? 'skupina sekcí se přenáší' : 'skupiny sekcí se přenášejí'} z kola 1 (oblasti mimo opravu): ${[...prenos].flatMap(i => e2eSkupiny[i]).join(' | ')}`)
    const e2 = await e2e(2, { fail: vse ? null : jmenovana, prenos })
    if (e2eNic(e2, 2)) return selhani('e2e', `${e2eNic(e2, 2)} v kole 2`)
    normE2E(e2, 'E2E 2')
    if (vadaNasazeni(e2)) return selhani('deploy', `E2E v kole 2 hlásí vadu nasazení: ${vadaNasazeni(e2).slice(0, 600)}`)
    // Plné přeměření, které nezměřilo nic, není pass (neproběhlo není spadlo).
    if (vse && !(Number(e2.celkem) > 0) && Number(e1.celkem) > 0) return selhani('e2e', `kolo 2 mělo přeměřit všechna kritéria (${e1.celkem}) a vrátilo celkem 0`)
    // Kolo 2 měřilo jen FAIL kritéria kola 1: výsledné počty se skládají z obou kol. Závažné nálezy, kosmetika a kritéria prostředí
    // z kola 1 se také nesmí ztratit (kolo 2 je jen smoke), jinak by bezpečnostní nález z kola 1 zmizel bez opravy.
    const zKola1 = { zavazne_mimo_ak: cisty([...(e1.zavazne_mimo_ak || []), ...(e2.zavazne_mimo_ak || [])]), kosmeticke: cisty([...(e1.kosmeticke || []), ...(e2.kosmeticke || [])]), prostredi: [...(e1.prostredi || []), ...(e2.prostredi || [])], citelnost: bezDuplicitCit([...(e1.citelnost || []), ...(e2.citelnost || [])]), prenesene_sekce: cisty([...(e1.prenesene_sekce || []), ...(e2.prenesene_sekce || [])]) }
    // Kolo 2 přes všechna kritéria bez přenesených skupin: čitelnost platí jen z něj, kolo 1 by ji zdvojilo. Kritéria prostředí platí jen
    // z kola 2 i s přenesenou skupinou (ta je v e2 přes mergeE2E): kritérium, které kolo 2 změřilo jako PASS, nejde majiteli jako otázka (review N1).
    if (vse) e = { ...e2, ...zKola1, prostredi: e2.prostredi || [], ...(prenos.size ? {} : { citelnost: e2.citelnost || [] }) }
    else e = slozE2E(e1, e2, vyjmuta, zKola1)
    st.reports.push(e2.report_path); zapisE2E(e)
    log(`E2E 2 (${vse ? 'všechna kritéria' : 'jen FAIL kola 1'}): ${verdikt(e)} (${e.pass}/${e.celkem}, fail ${e.fail})`)
    if (verdikt(e) === 'fail') {
      st.follow_ups.push(...citelnostText(e.citelnost).map(t => `[kolečko · E2E] [oprava] čitelnost: ${t}`))
      return selhani('e2e', `FAIL kritéria po opravě: ${(e.fail_kriteria || []).join(' | ') || `${e.fail} bez jmen`}`)
    }
  }
}
if ((e.vadna_kriteria || []).length) {
  log(`E2E: ${e.vadna_kriteria.length} vadných kritérií, bez opravy, jdou k rozhodnutí`)
  st.rozhodnuti.push(...e.vadna_kriteria.map(k => `[vadné kritérium E2E kolečka] ${k} · návrh: kritérium přepsat nebo vyřadit, chování nechat`))
}
// Kritéria prostředí (§ 2.2): bez opravy a bez opakování, majiteli jako otázka s důkazem a návrhem.
if ((e.prostredi || []).length) {
  log(`E2E: ${e.prostredi.length} kritérií nejde změřit kvůli prostředí, jdou majiteli jako otázka`)
  for (const x of e.prostredi) { const r = { typ: 'prostredi', kriterium: x.kriterium, ...(x.sekce ? { sekce: x.sekce } : {}), dukaz: x.dukaz, navrh: x.navrh }; st.prostredi.push(r); st.rozhodnuti.push(r) }
}
st.follow_ups.push(...(e.kosmeticke || []).map(k => `[kolečko · E2E] [oprava] E2E kosmetika: ${k}`))
// Čitelnost v kolečku nespouští opravný cyklus (spec D3): follow-ups [oprava] a jmenovitě do zprávy, orchestrátor ji může zařadit do mini-řezu.
if ((e.citelnost || []).length) {
  log(`E2E: ${e.citelnost.length} vad čitelnosti jde do follow-ups a do zprávy, opravný cyklus se nekoná`)
  st.follow_ups.push(...citelnostText(e.citelnost).map(t => `[kolečko · E2E] [oprava] čitelnost: ${t}`))
}
if ((e.zavazne_mimo_ak || []).length) {
  log(`E2E: ${e.zavazne_mimo_ak.length} závažných nálezů mimo kritéria: oprava bez commitu, brána, deploy se samostatným commitem fix(security)`)
  // Neopravený nebo nenasazený závažný nález jde do follow_ups i do rozhodnuti: v revizi 1.4.0 ho fix-security bez výsledku
  // i selhaný deploy(3) ztratily a kolečko skončilo s review_passed true.
  const neopraveno = proc => cisty(e.zavazne_mimo_ak).forEach(z => {
    st.follow_ups.push(`[kolečko · bezpečnost] [oprava] E2E bezpečnost kolečka, neopraveno: ${z} (${proc})`)
    st.rozhodnuti.push(`[E2E bezpečnost kolečko · neopraveno] ${z} · ${proc}; návrh: opravit a nasadit před uzavřením vize`)
  })
  const fs = await fixSecurityE2E(e); sber(fs)
  if (!fs) { log('fix-security nevrátil výsledek, nálezy jdou do follow-ups a rozhodnutí'); neopraveno(nic('fix-security:kolečko:e2e', 'fix-security')) }
  else if (zmenilo(fs)) {
    if (['kod', 'mimo'].includes(zasahOpravy(fs))) await revizeOpravy(fs, 'bezpečnost po E2E', 'fix-security')
    const bb = await brana('bezpečnost po E2E', 'Deploy a E2E')
    if (!bb.ok) { neopraveno('oprava neprošla bránou, zůstává v pracovním stromě'); return selhani('e2e', `bezpečnostní oprava neprošla bránou: ${bb.detail}`) }
    const d3 = await deploy(3, 'bezpečnostní oprava po E2E', [{ soubory: cestyZ(fs.zmenena_mista), popis: `závažné nálezy E2E mimo kritéria: ${e.zavazne_mimo_ak.join(' | ').slice(0, 600)}; oprava: ${cisty(fs.zmenena_mista).join('; ').slice(0, 400)}` }, ...secPoE2E])
    // Selhaný deploy bezpečnostní opravy je selhání kolečka i mimo infra: review_passed nesmí vzniknout a commit závěru by opravu
    // smetl do „kolecko: závěr“ bez fix(security) a bez nasazení (revize 1.4.0).
    if (!d3 || nenasazeno(d3)) { neopraveno(d3 && d3.stav === 'odlozeno' ? `nasazení opravy odloženo${S(d3.nejdriv).trim() ? ` do ${S(d3.nejdriv).trim()}` : ''}` : d3 && d3.stav === 'bez-slotu' ? 'nasazení opravy čeká na volný slot' : d3 && d3.stav === 'srovnat-main' ? 'oprava je commitnutá a nasazení čeká na srovnání s hlavní větví' : 'oprava je v pracovním stromě necommitnutá a nenasazená'); return selhaniDeploye(d3, 3, 'deploy bezpečnostní opravy po E2E: ') }
    sberCommit(d3); d = d3; st.deploy = zapisDeploy(d)
  } else log('E2E: bezpečnostní oprava nic nezměnila, nálezy zůstávají jako follow-up')
}

// ---------- 5. závěr ----------
// Funkce (1.13.0, spec A4): závěr volá i kolečko, které nasazení a E2E přeskočilo. Přeskočená fáze jde do journalu slovem, ne nulami.
async function zaver() {
  vstup('Závěr')
  const kola = [
    st.thermo ? `thermo ${st.thermo.nalezu}/${st.thermo.blokeru} (opraveno ${st.thermo.opraveno})` : 'thermo přeskočeno',
    st.review.kolo1 ? `kolo 1 ${st.review.kolo1.nalezu} nálezů, ${st.review.kolo1.blokujicich} blokujících, ${st.review.kolo1.fix_agentu} fix agentů` : 'kolo 1 přeskočeno',
    bezi('dluh') ? `dluh ${st.dluh.polozek} položek ve ${st.dluh.varek} várkách, opraveno ${st.dluh.opraveno}, už vyřešeno ${st.dluh.uz_vyreseno}${st.dluh.bez_testu ? `, bez testu odmítnuto ${st.dluh.bez_testu}` : ''}${udrzba ? `, review várek ${st.reviewVarek.varek}: ${st.reviewVarek.nalezu} nálezů, ${st.reviewVarek.blokujicich} blokujících` : ''}${st.dluh.citelnost.polozek || st.dluh.citelnost.zbyva ? `, čitelnost z follow-ups ${st.dluh.citelnost.polozek} položek, opraveno ${st.dluh.citelnost.opraveno}, zbývá ${st.dluh.citelnost.zbyva}` : ''}` : 'dluh přeskočen',
    bezi('bezpecnost') ? `bezpečnost ${st.security.nalezu} nálezů, ${st.security.blokujicich} blokujících, commity ${cisty(st.security.commity).length}` : 'bezpečnost přeskočena',
  ].join('; ')
  const c = await close({ kola, commity: cisty([...st.commity, ...st.security.commity]), security: cisty(st.security.commity), metodiky, odmitnute: cisty(st.odmitnute), jinak: cisty(st.jinak), rozhodnuti: dedupR(st.rozhodnuti), follow_ups: osudy(st.follow_ups), reports: cisty(st.reports), dluh: cisty(st.dluhOpravene), dluhUz: cisty(st.dluhUzVyresene), e2e: st.e2e.vysledek === 'nevztahuje-se' ? 'nevztahuje-se (žádná oprava nezměnila strom, nasazení a E2E neběžely)' : `${st.e2e.vysledek} ${st.e2e.pass}/${st.e2e.celkem}${st.e2e.castecne ? ` (částečně ${st.e2e.castecne})` : ''}` })
  st.review_passed = !!(c && c.ok && c.review_passed)
  st.vysledekSoubor = c && c.ok ? S(c.vysledek_soubor).trim() : ''
  if (!st.vysledekSoubor) log(`závěr: plné seznamy do ${vysledekPath} nezapsal, návrat je nese celé`)
  if (!st.review_passed) log(`závěr: marker docs/.review-passed nevznikl${c && c.poznamka ? ` (${S(c.poznamka).slice(0, 120)})` : ''}`)
  st.chybejici.push(...cisty(c && c.chybejici_commity))
  // Porušení kontrol projektu nad docs/, která závěr nezpůsobil (spec B4): návrat je nese, kolečko kvůli nim neselže.
  st.kontrolyDocs = cisty(c && c.kontroly_docs).map(x => x.slice(0, 400))
  if (st.kontrolyDocs.length) log(`závěr: ${st.kontrolyDocs.length} porušení kontrol projektu nad docs/ zůstává (závěr je nezpůsobil), návrat je nese v kontroly_docs`)
  if (st.chybejici.length) log(`závěr: commity neexistují: ${st.chybejici.join(', ')} (hlášené, ale git cat-file je neuznal)`)
  const cz = await commit('závěr', 'kolecko: závěr', 'Závěr')
  if (cz && cz.stav !== 'failed') sberCommit(cz)
  else log(`závěr: commit docs selhal (${cz ? S(cz.duvod).slice(0, 120) : 'bez výsledku'}), dokumenty zůstávají v pracovním stromě`)
  log(`kolečko hotové: ${cisty([...st.commity, ...st.security.commity]).filter(h => !st.chybejici.includes(h)).length} commitů, ${dedupR(st.rozhodnuti).length} rozhodnutí, dluh opraveno ${st.dluh.opraveno}${st.dluh.citelnost.polozek ? `, čitelnost opraveno ${st.dluh.citelnost.opraveno} z ${st.dluh.citelnost.polozek}` : ''}, review_passed ${st.review_passed}`)
  return navrat('hotovo', '', '')
}
return zaver()
