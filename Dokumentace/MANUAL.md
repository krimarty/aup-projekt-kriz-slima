# Manuál k vizualizaci — návod pro operátora

Technologie: jedna nádrž s napouštěcím a vypouštěcím ventilem, míchadlem
a ohřevem. Vizualizace `Visualization.TcVIS` je jediné operátorské rozhraní
k této technologii.

---

## 1. Proč jsou panely tři různé druhy

Řízení je rozdělené do tří vrstev a každá má na obrazovce vlastní druh panelu.
Tohle je klíč k celé vizualizaci — bez něj vypadají tlačítka jako nahodilá změť.

| vrstva | co řídí | panely | charakteristická tlačítka |
|---|---|---|---|
| **řídicí modul** | jeden kus zařízení | Filling Valve, Draining Valve, Mixer, Heater | Open / Close, On / Off, Res. SUF |
| **modul zařízení (fáze)** | jeden krok procesu, který trvá | Phase Filling, Heating, Mixing, Draining | Start / Stop / Pause / Resume, Res. Done |
| **sekvence** | celou várku | Batch sequence | START / STOP / Cyclic |

Rozdíl mezi první a druhou vrstvou je podstatný:

- **Řídicí modul nemá rozpracovanost.** Ventil je otevřený, nebo zavřený.
  Nedá se „pozastavit", proto na jeho panelu žádné Pause není.
- **Fáze rozpracovanost má.** Míchání má odměřeno 12 z 20 sekund, napouštění
  je na 1,2 z 1,5 metru. Proto má fáze plný stavový model a tlačítka Pause
  a Resume, která tu rozpracovanost zmrazí a zase rozjedou.

Vrstvy na sebe navazují: sekvence velí fázím, fáze velí modulům, moduly velí
výstupům. Každá vrstva může být nezávisle přepnuta do ručního režimu.

---

## 2. AUT a MAN — kdo zrovna velí

Tahle dvojice je na **každém** panelu a je to nejdůležitější ovládací prvek
celé vizualizace. Určuje, čí povely bude daný blok poslouchat.

| tlačítko | proměnná | význam |
|---|---|---|
| **AUT** | `Cmd.AutCtrl` | řízení převezme nadřazená vrstva (sekvence nebo fáze) |
| **MAN** | `Cmd.ManCtrl` | řízení převezme operátor tlačítky na panelu |

Pod každým z nich je kontrolka (`State.AutCtrl`, `State.ManCtrl`), která
ukazuje, **který režim je právě aktivní**. Svítit má vždy právě jedna.

> **Ruční tlačítka fungují jen v režimu MAN.** Když je blok v AUT, tlačítka
> Open, Close, On, Off, Start, Stop se dají zmáčknout, ale blok je ignoruje.
> Tohle je nejčastější důvod, proč „to nereaguje".

Přepnutí do MAN je také způsob, jak za běhu várky zasáhnout do jednoho
zařízení, aniž bys zastavoval celou sekvenci.

---

## 3. Panely řídicích modulů

### 3.1 Filling Valve a Draining Valve

**Tlačítka**

| tlačítko | proměnná | co udělá |
|---|---|---|
| AUT | `Cmd.AutCtrl` | předá řízení ventilu fázi |
| MAN | `Cmd.ManCtrl` | převezme řízení operátor |
| **Open** | `Cmd.OpenMan` | povel otevřít |
| **Close** | `Cmd.CloseMan` | povel zavřít |
| **Res. SUF** | `Cmd.ResetSUF` | zruší poruchu rozběhu a odblokuje ventil |

**Kontrolky**

| kontrolka | proměnná | svítí, když |
|---|---|---|
| pod AUT | `State.AutCtrl` | ventil je v automatu |
| pod MAN | `State.ManCtrl` | ventil je v ručním režimu |
| vedle Open | `State.OpenOut` | je aktivní **povel** otevřít |
| vedle Close | `State.CloseOut` | je aktivní **povel** zavřít |
| **Opened** | `State.Open` | koncový spínač hlásí **otevřeno** |
| **Closed** | `State.Closed` | koncový spínač hlásí **zavřeno** |
| **SUF** | `State.StartupFail` | ventil nedojel do polohy včas |

> **Rozdíl mezi OpenOut a Opened je celý smysl tohoto bloku.**
> `OpenOut` je to, co ventilu *poroučíme*. `Opened` je to, co o sobě ventil
> *hlásí* koncovým spínačem. Když se tyhle dvě věci dlouho neshodují, je něco
> špatně — a právě to hlídá SUF.

**Jak vzniká SUF (Start-Up Fail, porucha rozběhu)**

Jakmile je povel otevřít aktivní, povel zavřít není aktivní a zpětná vazba
„otevřeno" nepřichází, rozběhne se časovač `OpenFailTimer` nastavený na
`Time2Open`. Když doběhne dřív, než dorazí zpětná vazba, nastaví se
`StartupFail`, ventil se odstaví a sám se už nerozjede. Totéž zrcadlově
pro zavírání.

Je to ochrana proti tichému selhání: zaseklý ventil nebo utržená zpětná
vazba by jinak zůstaly nepovšimnuté a sekvence by čekala donekonečna.

**Kvitování poruchy:** odstranit příčinu, pak **Res. SUF**. Dokud SUF svítí,
ventil nereaguje ani na ruční povely.

> **Poznámka k rozdílu mezi panely:** Filling Valve má navíc kontrolky
> `OpenOut` a `CloseOut` vedle tlačítek Open a Close, Draining Valve je nemá.
> Je to nesymetrie vizualizace, ne rozdíl v chování — oba ventily jsou
> instance téhož bloku `Valve_2DO` a chovají se stejně.

### 3.2 Mixer

**Tlačítka**

| tlačítko | proměnná | co udělá |
|---|---|---|
| AUT | `Cmd.AutCtrl` | předá řízení fázi míchání |
| MAN | `Cmd.ManCtrl` | převezme řízení operátor |
| **On** | `Cmd.TurnOnMan` | zapne míchadlo |
| **Off** | `Cmd.TurnOffMan` | vypne míchadlo |
| **Res. SUF** | `Cmd.ResetSUF` | zruší poruchu rozběhu |

**Kontrolky**

| kontrolka | proměnná | svítí, když |
|---|---|---|
| pod AUT / MAN | `State.AutCtrl` / `State.ManCtrl` | aktivní režim |
| **Run** | `State.Run` | míchadlo se točí (zpětná vazba od motoru) |
| **Error** | `State.Err` | porucha hlášená ze zařízení |
| **SUF** | `State.StartUpFail` | motor se po zapnutí nerozběhl včas |

Stejný princip jako u ventilu: povel k běhu versus skutečná zpětná vazba
`Run`. Když se motor po zapnutí nerozběhne, naskočí SUF.

### 3.3 Heater

**Tlačítka**

| tlačítko | proměnná | co udělá |
|---|---|---|
| AUT | `Cmd.AutCtrl` | předá řízení fázi ohřevu, běží PID regulátor |
| MAN | `Cmd.ManCtrl` | převezme řízení operátor |
| **On** | `Cmd.TurnOnMan` | povolí ohřev |
| **Off** | `Cmd.TurnOffMan` | zakáže ohřev |

**Kontrolky**

| kontrolka | proměnná | svítí, když |
|---|---|---|
| pod AUT / MAN | `State.AutCtrl` / `State.ManCtrl` | aktivní režim |
| **Enabled** | `State.EnableOut` | ohřev je povolen |
| **Error** | `State.Err` | porucha |

> **Proč ohřev nemá SUF.** Ventil i motor mají zpětnou vazbu, která musí do
> určité doby dorazit — buď dojel, nebo ne. Topení žádnou takovou vazbu nemá,
> topí se plynule a teplota roste postupně. Místo poruchy rozběhu má proto
> hlídání horní meze: když teplota přesáhne 95 °C na dobu delší než 1 s,
> sepne `ThresholdTimer` a ohřev se odstaví.

V automatu drží teplotu PID regulátor s parametry `Kp = 1,8` a `Tn = 90 s`
(návrh je popsaný v `Identifikace/POSTUP.md`). V ručním režimu se zadává
přímo topný výkon v procentech.

---

## 4. Panely fází

Všechny čtyři panely — **Phase Filling, Phase Heating, Phase Mixing,
Phase Draining** — mají úplně stejnou sadu prvků. Liší se jen tím, jaký krok
procesu řídí a kdy hlásí hotovo.

**Tlačítka**

| tlačítko | proměnná | co udělá |
|---|---|---|
| AUT | `Cmd.AutCtrl` | řízení fáze převezme sekvence |
| MAN | `Cmd.ManCtrl` | řízení převezme operátor |
| **Start** | `Cmd.StartMan` | spustí krok |
| **Stop** | `Cmd.StopMan` | **zruší** krok, rozpracovanost se zahodí |
| **Pause** | `Cmd.PauseMan` | **pozastaví** krok, rozpracovanost zůstane |
| **Resume** | `Cmd.ResumeMan` | pokračuje tam, kde se přestalo |
| **Res. Done** | `Cmd.ResetDone` | potvrdí dokončení a vrátí fázi do klidu |

**Kontrolky**

| kontrolka | proměnná | svítí, když |
|---|---|---|
| pod AUT / MAN | `State.AutCtrl` / `State.ManCtrl` | aktivní režim |
| **Idle** | `State.Idle` | fáze je v klidu a čeká na povel |
| **Run** | `State.Running` | krok právě probíhá |
| **Pause** | `State.Paused` | krok je pozastavený |
| **Done** | `State.Done` | krok byl dokončen |

### Stavy fáze

```
        Start                 cíl dosažen
Idle ───────────> Running ──────────────> Done
 ^                 │   ^                   │
 │          Pause  │   │  Resume           │ Res. Done
 │                 v   │                   │
 │               Paused                    │
 │                 │                       │
 └─────────────────┴───────────────────────┘
          Stop
```

### Rozdíl mezi Stop a Pause

Tohle je jediná věc na celé obrazovce, kterou si lze snadno splést, a přitom
na ní záleží.

**Pause zmrazí rozpracovanost. Stop ji zahodí.**

U míchání se odměřený čas přičítá jen tehdy, když fáze běží **a** motor se
opravdu točí. Pause shodí `Running`, takže se čítač zastaví — po Resume se
pokračuje z dvanácti sekund, ne od nuly. Stop vrátí fázi do Idle a při dalším
Startu se měří znovu celých dvacet.

U napouštění je rozpracovanost fyzická, tedy hladina v nádrži. Pause zavře
ventil, voda zůstane, Resume dopouští k téže cílové hladině.

### Proč je potřeba Res. Done

Kontrolka **Done drží**, dokud ji někdo nezhasne. Musí držet, protože na ni
čeká sekvence — kdyby zhasla v okamžiku, kdy je cíle dosaženo, sekvence by ji
mohla minout mezi dvěma cykly a várka by se zasekla.

- v **ručním** režimu ji zhasne operátor tlačítkem **Res. Done**
- v **automatu** ji zhasne další povel ke spuštění, o to se operátor nestará

### Kdy která fáze hlásí Done

| fáze | hotovo, když |
|---|---|
| Phase Filling | hladina dosáhla zadané hodnoty |
| Phase Heating | teplota dosáhla zadané hodnoty |
| Phase Mixing | doběhl zadaný čas míchání |
| Phase Draining | hladina klesla pod zadanou mez |

---

## 5. Panel Batch sequence

Ovládá celou várku: napouštění → ohřev s mícháním → domíchání → vypouštění.

| prvek | proměnná | co udělá |
|---|---|---|
| **START** | `bStart` | spustí várku od začátku |
| **STOP** | `bStop` | zastaví všechny fáze a vrátí sekvenci do výchozího stavu |
| **Cyclic** | `bCyclic` | přepne opakování — po dokončení várky se hned spustí další |
| kontrolka **cyclic mode** | `bCyclic` | svítí, když je opakování zapnuté |

### Co se stane po stisku START

| krok | co sekvence udělá | čeká na |
|---|---|---|
| 1 | přepne všechny čtyři fáze do **AUT** | — |
| 2 | spustí **napouštění** na 1,5 m | Done napouštění |
| 3 | spustí **ohřev na 60 °C a současně míchání** | Done ohřevu |
| 4 | **domíchání** po dobu 20 s | doběhnutí časovače |
| 5 | spustí **vypouštění** na 0,03 m | Done vypouštění |
| 6 | zastaví míchadlo | — |
| 7 | při zapnutém Cyclic zpět na krok 2, jinak konec | — |

> **Proč se míchá už během ohřevu.** Nad 40 °C musí míchadlo běžet, jinak
> simulátor várku znehodnotí. Proto krok 3 spouští ohřev i míchání najednou
> a míchání dostane prakticky nekonečnou dobu běhu — není to doba míchání,
> ale pokyn „běž, dokud tě nezastavím". Skutečné domíchání odměřuje až krok 4.

### Reakce na poruchu

Když během várky vznikne porucha některého zařízení, sekvence **zastaví
napouštění a ohřev, ale míchadlo nechá běžet**. Horká várka se musí míchat
i při poruše.

Sekvence pak zůstane v poruchovém stavu a čeká. Dostat ji z něj lze **jedině
tlačítkem STOP**, a to až po odstranění příčiny. Samo se to nerozjede.

> **Pozor:** fázi lze pozastavit pouze operátorem v ručním režimu. Sekvence
> tlačítko Pause nemá — pauza celé várky není implementovaná. Jediné, čím lze
> běžící várku přerušit, je STOP, a ten ji zruší, nepozastaví.

---

## 6. Typické postupy

### Ruční ovládání jednoho zařízení

1. Na panelu zařízení stisknout **MAN** a ověřit, že se rozsvítila kontrolka
   pod MAN.
2. Ovládat tlačítky **Open / Close**, resp. **On / Off**.
3. Po skončení přepnout zpět na **AUT**, jinak zařízení nebude reagovat
   na sekvenci.

### Ruční spuštění jednoho kroku procesu

1. Na panelu fáze stisknout **MAN**.
2. Ověřit, že podřízená zařízení jsou v **AUT** — fáze jim musí mít co
   poroučet. Například Phase Filling potřebuje Filling Valve v režimu AUT.
3. **Start**. Rozsvítí se **Run**.
4. Po dosažení cíle zhasne Run a rozsvítí se **Done**.
5. **Res. Done**, fáze se vrátí do **Idle**.

### Automatická várka

1. Všechny čtyři fáze i všechna zařízení přepnout na **AUT**.
2. V panelu Batch sequence stisknout **START**.
3. Průběh sledovat na kontrolkách Run a Done jednotlivých fází — postupně
   se rozsvěcují, jak várka prochází kroky.
4. **Cyclic** zapnout, pokud má po dokončení hned začít další várka.

### Po poruše

1. Odstranit příčinu — povolit zaseklý ventil, zrušit chybu zařízení.
2. Kvitovat **Res. SUF** na panelu daného zařízení. Kontrolka SUF zhasne.
3. Na panelu Batch sequence stisknout **STOP**, čímž se sekvence vrátí
   do výchozího stavu.
4. Spustit znovu tlačítkem **START**.

---

## 7. Co vizualizace neumí

Tohle patří do manuálu stejně jako to, co umí — operátor musí vědět, kde
je hranice.

**Vizualizace nezobrazuje žádné číselné hodnoty.** Není na ní vidět:

- výška hladiny
- teplota vody
- aktuální topný výkon
- odměřený čas míchání

**Vizualizace neumožňuje zadat parametry receptury.** Cílová hladina, cílová
teplota, doba míchání ani mez pro vypuštění se z obrazovky nastavit nedají.

Operátor tedy z vizualizace pozná **stav** technologie (co běží, co je hotové,
kde je porucha), ale ne její **hodnoty**. Měřené veličiny i parametry se dnes
musí sledovat a nastavovat v online pohledu na proměnné ve vývojovém prostředí,
případně zaznamenávat v TwinCAT Scope.

> **Námět na rozšíření.** Doplnit do vizualizace bargraf hladiny, číselné
> zobrazení teploty a topného výkonu a editovatelná pole pro parametry
> receptury. Všechny potřebné proměnné v programu existují
> (`Filling.WaterLevel`, `Heating.WaterTemp`, `Heater.State.HeatingOut`,
> `BatchSequencer.FillLevel`, `ReqTemp`, `MixTime`, `DrainLevel`) — chybí
> jen prvky na obrazovce. Je to nejlevnější a nejviditelnější vylepšení,
> které tahle vizualizace může dostat.

---

## 8. Rychlý přehled všech tlačítek

| tlačítko | kde | co udělá |
|---|---|---|
| AUT | všude | řízení převezme nadřazená vrstva |
| MAN | všude | řízení převezme operátor |
| Open | ventily | otevřít |
| Close | ventily | zavřít |
| On | Mixer, Heater | zapnout |
| Off | Mixer, Heater | vypnout |
| Res. SUF | ventily, Mixer | kvitovat poruchu rozběhu |
| Start | fáze | spustit krok |
| Stop | fáze | zrušit krok, rozpracovanost se zahodí |
| Pause | fáze | pozastavit krok, rozpracovanost zůstane |
| Resume | fáze | pokračovat po pauze |
| Res. Done | fáze | potvrdit dokončení, návrat do Idle |
| START | Batch sequence | spustit celou várku |
| STOP | Batch sequence | zastavit várku, návrat do výchozího stavu |
| Cyclic | Batch sequence | opakovat várku stále dokola |
