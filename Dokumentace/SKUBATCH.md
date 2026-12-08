# Jak rozjet SkuBatch (kapitola 12 skript)

Postup podle `2025_Skripta MPC-AUP v1.5.pdf`, kap. 12.1–12.8, přizpůsobený
tomuhle projektu. Rozdělené na to, co musíš udělat ty (účet u Beckhoffa,
captcha, přihlašovací údaje k pracovišti) a co je v projektu připravené.

## Co už je hotové

- Datové struktury `TPhase*` mají `Cmd`, `State` a parametry v korunu — tedy
  přesně to, co SkuMES očekává. Nebyly nijak měněné.
- Atributy pro OPC UA jsou nastavené:
  - `Global.TcGVL` — `{attribute 'OPC.UA.DA' := '1'}` a
    `{attribute 'OPC.UA.DA.StructuredType' := '1'}` nad `Tank1 : TTank`
  - `BatchSequencer` — atribut nad `bStart`, `bStop`, `bCyclic`, `State`,
    `FillLevel`, `ReqTemp`, `MixTime`, `DrainLevel`
- Fáze umí být ovládané zvenčí: `Cmd.AutCtrl` + `Cmd.StartAut` /
  `Cmd.StopAut`, hlásí `State.Done`.

## Krok 0 — licence

Bez platné licence neprojde Activate Configuration a OPC UA server
nenaběhne.

1. V TwinCAT: **SYSTEM → License**.
2. Záložka **Order Information** — zkontroluj, že je v seznamu
   **TF6100 OPC-UA Server**. Pokud není, přidej ho (tlačítko pod seznamem).
3. Záložka **Manage Licenses** → **Generate File** → vyplnit captchu.
   **Captchu musíš vyplnit ty**, já ji za tebe neopíšu.
4. Trial licence platí 7 dní a jde regenerovat pořád dokola.

## Krok 1 — nainstalovat TF6100

Tohle je ta chybějící věc. TF6100 na tomhle počítači **není**, takže se
OPC UA server nemá odkud spustit. Potřebuješ tři balíčky z
[beckhoff.com](https://www.beckhoff.com) (chce to přihlášení tvým účtem,
takže stahování je na tobě):

| balíček | k čemu |
|---|---|
| `TF6100-OPC-UA-Server` | samotný server v PLC — **povinné** |
| `TF6100-OPC-UA-Configurator` | konfigurace serveru — **povinné** |
| `TF6100-OPC-UA-Client` | testovací klient, hodí se na ověření |

Instaluje se na stejný stroj, kde běží SoftPLC (tedy sem). Po instalaci
restart TwinCATu.

## Krok 2 — TMC soubor

Popisný soubor `PLC_Tank.tmc` se generuje z PLC projektu a server z něj
bere seznam symbolů.

1. V Solution Exploreru pravým na **PLC_Tank** → **Properties**.
2. Zkontroluj, že je zapnuté generování TMC (volba *Generate TMC file*).
3. **Build → Build Solution**, pak **Activate Configuration** a **Login**,
   **Start**.

Soubor `PLC_Tank.tmc` v projektu už existuje, ale po každé změně atributů
ho je potřeba nechat vygenerovat znovu.

## Krok 3 — nakonfigurovat OPC UA server

1. Spusť **TwinCAT OPC UA Configurator**.
2. Na liště **Edit**, jako URL serveru zadej `opc.tcp://localhost:4840`.
3. **Get Endpoints**, vyber první endpoint, **Add**, zavři okno.
4. Vyber server z rozbalovacího seznamu na liště a dej **Connect**.
5. Objeví se dialog na přihlašovací údaje. Pozor — **tyhle údaje teď
   nastavuješ**, ne zadáváš cizí. Skripta předepisují:
   - Username: `testuser`
   - Password: `mpcaup2030`
6. Na otázku, jestli vyčíst aktuální konfiguraci serveru, odpověz **Ano**.

Server je nakonfigurovaný. Ověř klientem TF6100-OPC-UA-Client, že vidíš
`Global.Tank1` a jeho podstruktury — jestli tam nejsou, chybí atributy
nebo se nevygeneroval TMC.

## Krok 4 — SkuMES

Webová aplikace: **http://skumes.skupra.cz**

- jméno `pcX`, heslo `studentX`, kde **X je číslo tvého pracoviště**
- registrace vlastního účtu jde, ale takový uživatel smí jen nahlížet

### Zkontrolovat napojení na PLC

**Hlavní → PLC**, vyber svou stanici. Nastavuje se tam:

- **URL OPC serveru** — `opc.tcp://<ip tvého PC>:4840`
- **NodeId** — prefix do objektové hierarchie. Ve skriptech je v příkladu
  `Data`, protože tam se tak jmenuje datový blok. **U nás se GVL jmenuje
  `Global` a instance tanku `Tank1`**, takže prefix musí mířit na
  `Global.Tank1`. Tohle je nejčastější místo, kde to nefunguje.
- profil zabezpečení a případně login/heslo z kroku 3

V tabulce **Jednotky** má být jednotka odpovídající tanku. Po kliknutí na
řádek se definují moduly zařízení (fáze) a **jejich jména musí přesně
odpovídat jménům ve struktuře v PLC**:

| v SkuMES | v PLC |
|---|---|
| Filling | `Global.Tank1.Filling` |
| Heating | `Global.Tank1.Heating` |
| Mixing | `Global.Tank1.Mixing` |
| Draining | `Global.Tank1.Draining` |

Kromě jména se u modulů zařízení nic nenastavuje — struktura se předpokládá
známá a neměnná.

## Krok 5 — receptura

**Plán výroby → Receptury.**

Receptura má životní cyklus: **Nová** (jde parametrizovat) → **Schválená**
(jde z ní vyrábět, ale už se nedá měnit) → **Archivovaná**. Schválenou
recepturu změníš jedině duplikací, která vytvoří novou ve stavu Nová
s vyšší verzí.

### Karta Fáze receptury

U každé fáze se zadává název, parametry a sledované procesní hodnoty.

**Parametry** ve formátu `Název=Hodnota`, jeden na řádek. Dovolené jsou jen
ty, které v PLC skutečně existují:

| fáze | parametr | hodnota pro naši várku |
|---|---|---|
| Filling | `ParamFillLevel=1.5` | m |
| Heating | `ParamReqTemp=70` | °C |
| Mixing | `ParamTimeSec=20` | s |
| Draining | `ParamDrainLevel=0.03` | m |

**Procesní hodnoty** (jeden název na řádek) — dovolené jsou jen názvy přímo
v korunu datového objektu fáze:

| fáze | procesní hodnoty |
|---|---|
| Filling | `WaterLevel` |
| Heating | `WaterTemp` |
| Mixing | `ElapsedTimeSec` |
| Draining | `WaterLevel` |

> Skripta jsou psané pro Simatic S7-1500, kde jsou parametry v podsložce
> `Param`. V našem TwinCAT projektu jsou s prefixem `Param…` přímo v korunu
> struktury (`TPhaseFilling.ParamFillLevel`). **Tohle si ověř v konfiguraci
> jako první věc** — pokud by SkuMES parametry nepřijal, zkus zápis bez
> prefixu (`FillLevel=1.5`).

### Karta Sekvence fází

Definuje se počáteční fáze, návaznosti a koncová fáze. Pro naši várku:

```
Filling  (počáteční)
   │
   ├──> Heating ─┐
   └──> Mixing  ─┴──> Draining  (koncová)
```

Tedy: po napouštění se tok rozdělí na ohřev a míchání souběžně, po dokončení
obou se spojí do vypouštění.

**Počáteční a koncovou fázi je nutné vyplnit.** Program nekontroluje
nesmyslné zadání ani zacyklení.

## Krok 6 — naplánovat a spustit dávku

1. **Plán výroby → Vyrobit**, vyber recepturu.
2. Vyber procesní buňku a jednotku (Tank1). **Dále**.
3. **Namapuj fáze procedury na moduly zařízení.** Tady dávej pozor — program
   tě neupozorní, když fázi napouštění namapuješ na modul míchání. Všechny
   moduly mají stejné rozhraní a BATCH je od sebe nerozliší.
4. Případně uprav parametry řídicí receptury (klonu hlavní receptury).
5. Zadej počet dávek (max. 5) a smysluplný název, ať je odlišíš od dávek
   z jiných pracovišť. **Naplánovat!**
6. **Přejít na spuštění** → v **Seznamu operací** zaškrtni dávku a dej
   **Zařadit vybrané do výroby**.

### Před spuštěním zkontroluj v PLC

- všechna zařízení (oba ventily, míchadlo, ohřev) v režimu **AUT**
- nádrž prázdná a vychladlá
- `BatchSequencer.State = 0`, tedy náš vlastní sekvencer stojí

Vlastní sekvencer v kroku 0 nic nedělá (jen kopíruje hladinu do fáze
vypouštění), takže si se SkuBatchem nelezou do cesty. Jen ho **nespouštěj
současně** tlačítkem START — pak by o fáze bojovaly dva nadřízené systémy.

## Krok 7 — report

**Plán výroby → Vyrobeno**, u dávky ikona reportu. Report obsahuje obecné
informace, parametry řídicí receptury, podrobný průběh (se exportem
procesních hodnot do CSV), podpis a štítky s čárovými kódy.

**Report si vytiskni — podle zadání je přílohou dokumentace.**

## Shrnutí: co blokuje předvedení

| věc | stav | kdo to udělá |
|---|---|---|
| struktury a atributy v PLC | hotovo | — |
| trial licence | vypršela 8. 12. | ty (captcha) |
| licence TF6100 v Order Information | není | ty |
| instalace TF6100 (3 balíčky) | **není** | ty (účet Beckhoff) |
| konfigurace OPC UA serveru | čeká na instalaci | podle kroku 3 |
| NodeId `Global.Tank1` v SkuMES | zkontrolovat | podle kroku 4 |
| receptura a sekvence fází | vytvořit | podle kroku 5 |
| vyrobená dávka + report | vytvořit | podle kroků 6 a 7 |
