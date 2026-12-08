# Optimalizace regulačního děje — postup měření

Kapitola 11 skript MPC-AUP, v tabulce hodnocení **2 body**.

Cílem je nahradit odhadnuté parametry PID regulátoru parametry, které vycházejí
ze změřeného chování soustavy. Současný stav v `POUs/Heater.TcPOU`:

```iecst
pidParameters.fKp := 10;        //P
pidParameters.tTn := T#20S;     //I - soustava ~1.45 C/s pri 100 %, ztraty ~0.4 C/s
pidParameters.tTv := T#0S;      //D vypnuto - cidlo teploty je zasumene
```

Ty hodnoty jsou odhad od oka. Kapitola 11 chce měření, identifikaci a návrh.

---

## Co už je připravené

Scope projekt `Identifikace` je součástí solution a má předvázané kanály, takže
se nemusíš proklikávat Target Browserem:

**Graf „Identifikace ohřevu"**

| skupina | kanál | symbol |
|---|---|---|
| Teplota | Žádaná teplota | `Global.Tank1.Heater.ParamHeatingSetPointAutomat` |
| Teplota | Skutečná teplota | `Global.Tank1.Heating.WaterTemp` |
| Topný výkon | Topný výkon | `Global.Tank1.Heater.State.HeatingOut` |

**Graf „Hladina a ventily"**

| skupina | kanál | symbol |
|---|---|---|
| Hladina | Výška hladiny | `Global.Tank1.Filling.WaterLevel` |
| Ventily | Napouštěcí ventil | `Global.Tank1.ValveFilling.State.StColor` |
| Ventily | Vypouštěcí ventil | `Global.Tank1.ValveDraining.State.StColor` |

Obě teploty jsou v jedné souřadné soustavě, jak to vyžaduje kap. 11.1.
Kanály jsou vázané symbolicky na ADS port 851, AmsNetId `127.0.0.1.1.1`.

---

## Kde se tenhle postup liší od skript

Kostra je podle kapitoly 11, ale ve dvou věcech jdu jinudy. Obojí je vědomé
a dá se obhájit — jen o tom musíš vědět, kdyby se někdo ptal.

| | skripta | tady | proč |
|---|---|---|---|
| měření | exportují **jen obě teploty**, tedy odezva se zapnutým PID | navíc **topný výkon**, měření v ručním režimu | ze zapnuté smyčky se identifikuje regulátor i soustava dohromady, viz níž |
| načtení dat | ruční import přes *Home → Import Data* do matice | skript `nacti_data.m` | stejný výsledek, jen reprodukovatelný; navíc ošetří nulové počáteční podmínky |

Pokud bys chtěl jít přesně podle skript, stačí v kroku 3 exportovat jen obě
teploty a v kroku 5 použít `sysdata(:,1)` jako vstup — skript ten případ
pozná sám a jen tě upozorní, že jde o uzavřenou smyčku.

## 1. Příprava

- Platná licence TwinCAT (trial se generuje na 7 dní, captcha)
- Spuštěný simulátor `maup.NET.exe`
- Aktivovaná konfigurace, runtime v režimu Run
- Nádrž napuštěná — ohřev prázdné nádrže nic nevypovídá

## 2. Otevřená, ne uzavřená smyčka

**Tohle je nejdůležitější rozhodnutí celého měření.**

Když natočíš odezvu se zapnutým PID, měříš chování **uzavřené smyčky** — tedy
regulátoru i soustavy dohromady. Identifikovat z toho model soustavy jde jen
oklikou a výsledek je špatný. Návrh regulátoru z modelu, který už regulátor
obsahuje, nedává smysl.

Pro identifikaci potřebuješ **odezvu samotné soustavy**: skokově změnit topný
výkon a sledovat, jak teplota roste. Projekt to umí — v ručním režimu jde výkon
zadat přímo:

```iecst
// Heater.TcPOU, region "Power"
IF NOT ioHeatStruct.State.EnableOut THEN
    ioHeatStruct.State.HeatingOut := 0;
ELSIF ioHeatStruct.State.ManCtrl THEN
    ioHeatStruct.State.HeatingOut := LIMIT(0.0, ioHeatStruct.ParamHeatingPowerManual, 100.0);
ELSE
    ioHeatStruct.State.HeatingOut := ioHeatStruct.PID.fOut;
END_IF;
```

V ručním režimu je navíc PID držený v `eCTRL_MODE_RESET`, takže nenabíhá
integrační složka a neovlivní měření.

Postup:

1. Ohřev přepnout do **ručního** režimu — `Global.Tank1.Heater.Cmd.ManCtrl`
2. Výkon nastavit na **0 %** — `Global.Tank1.Heater.ParamHeatingPowerManual`
3. Ohřev zapnout — `Global.Tank1.Heater.Cmd.TurnOnMan`
4. Počkat, až se teplota ustálí (to je výchozí bod skoku)
5. Spustit záznam (**F5**)
6. Nechat ~30 s klidu, pak skokem nastavit výkon na **60 %**
7. Nechat běžet, dokud teplota nedoroste k ustálené hodnotě nebo aspoň
   nepřekoná dvě třetiny náběhu
8. Zastavit záznam (**F6**)

> **Pozor na ochranu:** `Heater.TcPOU` hlásí poruchu, když teplota přesáhne
> **90 °C po dobu 1 s**, a uvolní ji až pod 85 °C (zadání kap. 4.1.1: nad 95 °C
> se technologie zničí). Při 100 % výkonu to podle komentáře v kódu roste
> ~1,45 °C/s, takže se tam dostaneš rychle. Proto 60 % a ne 100 % — a měření
> hlídej. Původní měření (kap. 9 níž) proběhlo ještě s ochranou na 95 °C.
>
> **A pozor na míchadlo:** od 38 °C ohřev vyžaduje běžící míchadlo (blokace
> v `Heater.TcPOU`), jinak se topení vypne a měření se zkazí. Míchadlo se
> samo nuceně rozběhne, ale než naběhne, chvíli netopí — pusť ho radši ručně
> už před skokem výkonu.

## 3. Export

`Scope → Export`, krok po kroku podle kap. 11.1:

| volba | hodnota |
|---|---|
| formát | Character Separated Values |
| kanály | **Zadana teplota, Skutecna teplota, Topny vykon** |
| časová perioda | ponechat doporučenou (uloží se celý záznam) |
| Timelines | **All** |
| Include EOF-Tag | **odškrtnout** |
| Full Timestamp | nechat odškrtnuté |
| Scale values before export | nechat odškrtnuté |
| CSV-Separator | Semicolon |
| Decimal mark | Point |
| Header configuration | None |
| název | `sys_data.csv` |

> **Pozor na stránku „Select channels".** Má dva sloupce: vlevo **Excluded**,
> vpravo **Included** — a exportuje se ten **pravý**. Je snadné to pochopit
> obráceně a vyexportovat přesně ty kanály, které nechceš.
>
> Spolehlivý postup: **Exclude all**, pak v levém sloupci kliknout na řádek
> **Identifikace ohrevu** (vezme celý graf) a dát **Include selected**.
> Vpravo pak musí stát *Skutecna teplota*, *Zadana teplota*, *Topny vykon*.
>
> Ještě než export spustíš, ulož si samotný záznam: **File → Save As**, typ
> `.svdx`. Scope ho jinak drží jen v paměti a po zavření okna je nenávratně
> pryč — měření by se muselo opakovat.

> Skripta na téhle stránce uvádějí volbu **Cull Timestamp**. V novější verzi
> průvodce se tak nejmenuje — odpovídá jí skupina **Timelines** nastavená na
> **All**, tedy „každý kanál dostane vlastní sloupec s časem".

Skripta exportují jen obě teploty. **Exportuj i topný výkon** — bez něj nemáš
vstupní signál soustavy a zůstane ti jen uzavřená smyčka.

Výsledek vypadá takhle — pro každý kanál dvojice sloupců čas a hodnota,
v pořadí *Skutecna teplota*, *Zadana teplota*, *Topny vykon*:

```
0;25.0434036;0;0;0;0
100;25.0868053;100;0;100;0
200;25.0868053;200;0;200;0
```

Časová značka je **relativní čas od začátku záznamu v milisekundách** —
0, 100, 200 odpovídá vzorkování po 100 ms. Kdyby byl zapnutý *Full
Timestamp*, byl by místo toho absolutní LDAP/FILETIME (počet 100 ns
intervalů od roku 1601, číslo řádu 10¹⁷), jak to mají ve skriptech.
`nacti_data.m` pozná obojí a napíše, co načetl.

## 4. Načtení dat (kap. 11.1.1)

Soubor `sys_data.csv` dej do stejné složky jako `nacti_data.m` a spusť skript.
Nahrazuje ruční import přes *Home → Import Data*: načte CSV, převede časové
značky z FILETIME na sekundy, rozdělí sloupce na kanály a vykreslí průběh.

Dělá navíc jednu věc, kterou skripta výslovně vyžadují a při ručním importu
na ni snadno zapomeneš — **nulové počáteční podmínky**:

> „Chystáme se dále identifikovat přenos systému, který je definovaný pro
> nulové počáteční podmínky. Je tedy třeba zajistit to, aby oba průběhy
> (vstupní i výstupní signál) splňovaly podmínku f(0) = 0."

Od obou signálů se proto odečte jejich výchozí hodnota. Bez toho vyjde
zesílení soustavy špatně.

Výsledkem je proměnná **`sysdata`** — první sloupec vstup, druhý výstup,
přesně jak to očekává okno System Identification ve skriptech.

## 5. Identifikace (kap. 11.1.2)

```matlab
systemIdentification
```

1. *Import data → Time domain data*
2. **Input:** `sysdata(:,1)`, **Output:** `sysdata(:,2)`,
   **Starting time:** `0`, **Sample time:** hodnota `Ts`, kterou skript vypsal
   (skripta počítají se 100 ms, tedy `0.1`)
3. *Estimate → Transfer Function Models*
4. Počet pólů a nul podle tvaru charakteristiky, model **Continuous-time**
5. Záložka *Estimation Options*: **Initial condition = Zero**, metoda nech *IV*
6. *Estimate*, pak *Model output* — ukáže **Best fit** v procentech.
   Skripta mají jako příklad 99,74 %; pod ~80 % zkus jiný počet pólů.
7. Model přetáhni do *To Workspace*

Kdo nechce klikat, totéž příkazem: `sys = tfest(data, 1, 0, NaN)`
a kontrola přes `compare(data, sys)`. Je to stejný algoritmus, jen bez GUI —
do zprávy se ale hodí obrázek *Model output* s hodnotou Best fit.

> **Na tomhle počítači System Identification Toolbox chybí.** Ověřeno v obou
> instalacích (R2023a i R2025b) — `systemIdentification`, `ident`, `tfest`
> ani `iddata` nejsou k dispozici. Control System Toolbox a Simulink tam
> naopak jsou, takže krok 6 funguje.
>
> Dvě možnosti:
>
> 1. **Doinstalovat** — *Home → Add-Ons → Get Add-Ons → System Identification
>    Toolbox*. Ve školní licenci bývá zahrnutý.
> 2. **Použít záložní odhad.** `nacti_data.m` spočítá model přímo
>    z přechodové charakteristiky klasickou metodou — zesílení jako poměr
>    ustálených změn, časová konstanta jako doba do 63,2 % změny — a uloží ho
>    do proměnné `sys_odhad`. Žádný toolbox navíc nepotřebuje a pro soustavu
>    prvního řádu je to plnohodnotný vstup pro návrh.
>
> Druhá cesta je navíc přesně to, co skripta chtějí vyčíst z charakteristiky
> ručně („typ soustavy, zesílení soustavy, přibližně určit řád systému"),
> jen spočítané místo odhadnuté z obrázku.
>
> Ověřeno na umělých datech se známým modelem (K = 0,8, τ = 300 s):
> skript vrátil K = 0,783 a τ = 289 s. Odchylka vzniká tím, že záznam
> trval jen čtyři časové konstanty — čím déle měříš, tím přesnější to je,
> a skript na krátký záznam sám upozorní.

## 6. Návrh regulátoru (kap. 11.1.3)

> **Hotový model:** skript `simulink_regulator.m` tuhle smyčku postaví sám
> (přesně podle bodů níž), uloží ji do `regulace_ohrevu.slx`, odsimuluje skok
> žádané teploty 24,7 → 70 °C pro nové i původní parametry a uloží graf
> `simulink_overeni.png`. Výsledky jsou v kap. 10 tohoto návodu.
>
> Tlačítko **Tune** v bloku PID Controller potřebuje *Simulink Control
> Design*, který na tomhle PC chybí (je tu jen Simulink a Control System
> Toolbox). Parametry jsou proto navržené ve skriptu `nacti_data.m` a
> Simulink slouží k ověření návrhu se saturací — doinstaluj si ho přes
> Add-Ons, pokud chceš projít i ladění posuvníky.

Skripta vedou návrh **v Simulinku**, ne z příkazové řádky:

1. Sestav standardní regulační smyčku: identifikovaný model jako soustava,
   blok **PID Controller** (*Continuous*) jako regulátor
2. Přidej blok **Saturation** (*Discontinuities*) a nastav meze **0 a 100** —
   akční zásah je omezený a návrh to musí respektovat
3. Dvojklik na PID Controller → typ **PI**, forma **Ideal**
4. Záložka *PID Advanced*: *Limit output* na stejné meze a *Anti-windup*
   metodu (např. **Clamping**)
5. Záložka *Main* → **Tune** → posuvníky *Response time* a *Transient
   Behavior* → **Update block**

Formu **Ideal** vybírají skripta proto, že jí odpovídá tvar PID v PLC.
V textu je sice napsané „PLC Simatic" (skripta vznikla pro Siemens), ale pro
`FB_CTRL_PID` v TwinCATu to platí úplně stejně — je to standardní tvar
s časovými konstantami.

Derivační složku nech vypnutou. Komentář v kódu to zdůvodňuje správně: čidlo
teploty je zašuměné a D složka by šum zesilovala.

## 7. Přenos parametrů zpět do PLC

`FB_CTRL_PID` chce standardní tvar s časovými konstantami. Co opsat závisí na
tom, jakou formu jsi v PID bloku zvolil:

**Forma Ideal** (doporučená, vedou ji skripta) — blok ukazuje `P`, `I`, `D`
v zápisu `P·(1 + I/s + D·s)`:

```
fKp = P
tTn = 1 / I          [s]
tTv = D              [s]
```

**Forma Parallel** nebo výstup příkazu `pidtune` — zápis `Kp + Ki/s + Kd·s`:

```
fKp = Kp
tTn = Kp / Ki        [s]
tTv = Kd / Kp        [s]
```

Do `POUs/Heater.TcPOU` se pak zapíše například:

```iecst
pidParameters.fKp := 7.4;
pidParameters.tTn := T#34S;
pidParameters.tTv := T#0S;
```

`tTn` a `tTv` jsou typu `TIME`, takže se zadávají jako `T#34S`, ne jako číslo.

> **Při prvním otevření solution** se objeví dialog *„Theme changed — Colortheme
> has changed. Update colors of 'Identifikace'?"*. To je normální chování Scope
> projektů, ptají se, jestli mají přebarvit grafy podle motivu IDE. Odpověz,
> jak chceš; *No* nechá barvy kanálů tak, jak jsou nastavené. Zaškrtnutím
> *Remember my answer and don't ask again* se ptát přestane.

## 8. Ověření

Přepni ohřev zpět do automatu, zadej žádanou teplotu a natoč stejný graf znovu.
Do technické zprávy patří obojí — průběh s původními a s novými parametry.
To je přesně to, co znamená „optimalizace regulačního děje".

## 9. Výsledek měření (6. 12. 2026)

Ohřev z klidu v ručním režimu, skok topného výkonu 0 na 60 % v čase 97,1 s,
vzorkování 100 ms, celkem 227,7 s. Měření se zastavilo při 93,4 °C, tedy
před ustálením — teplota mířila na hlídaných 95 °C.

Model proložený celou odezvou metodou nejmenších čtverců:

```
         1,515 · exp(-3,2 s)
G(s) = -----------------------
              90,4 s + 1
```

| veličina | hodnota |
|---|---|
| zesílení K | 1,515 °C na procento výkonu |
| časová konstanta tau | 90,4 s |
| dopravní zpoždění L | 3,2 s |
| klidová teplota při nulovém výkonu | 24,7 °C |
| odchylka proložení | 0,314 °C |
| šum čidla před skokem | 0,296 °C |

Odchylka proložení je na úrovni šumu čidla, takže první řád s malým
zpožděním odezvu vystihuje a vyšší řád by nepřidal nic měřitelného.

Záznam pokrývá jen 1,45 časové konstanty a teplota stihla 75 % své konečné
změny. **Pravidlo 63,2 % by z něj dalo K = 1,14 a tau = 60,8 s**, tedy o 25
a 33 % míň. Proto `nacti_data.m` místo něj prokládá celou odezvu — ustálenou
hodnotu dopočítá z tvaru křivky a krátký záznam mu nevadí. Pravidlo se
dopočítá taky, ale jen jako kontrola.

### Pracovní bod

| žádaná teplota | potřebný výkon |
|---|---|
| 50 °C | 17 % |
| 60 °C | 23 % |
| 70 °C | 30 % |
| 80 °C | 36 % |

Při trvalých 100 % by se teplota ustálila na 176 °C. To je samozřejmě jen
matematika modelu, ne fyzika — ale vysvětluje to, proč se měření při 60 %
rozběhlo k 95 °C a muselo se zastavit.

### Návrh PI

Lambda (IMC) ladění, kde lambda je požadovaná časová konstanta uzavřené
smyčky: `Kp = tau / (K · (lambda + L))`, `Tn = tau`.

| lambda | Kp | Tn | překmit | doba ustálení |
|---|---|---|---|---|
| 60 s | 0,94 | 90 s | 0 % | 239 s |
| 45 s | 1,23 | 90 s | 0 % | 180 s |
| **30 s** | **1,79** | **90 s** | **0 %** | **121 s** |

`pidtune` dává Kp = 0,76 a Tn = 35 s, ale s 13 % překmitu a ustálením za
268 s — ve všech třech ohledech horší. Doporučená je proto poslední řádka
tabulky.

Do [Heater.TcPOU](../MPCAUP_Tanky/PLC_Tank/POUs/Heater.TcPOU):

```iecst
pidParameters.fKp := 1.8;
pidParameters.tTn := T#90S;
pidParameters.tTv := T#0S;
```

> **Aktualizace 8. 12.:** tyhle parametry nahradil návrh v kap. 12
> (`fKp := 3.5`, `tTn := T#50S`), který počítá i s omezením výkonu.

Původní hodnoty byly `fKp := 10` a `tTn := T#20S`. Simulace v kap. 10
ukazuje, že na modelu nejsou nestabilní — jsou rychlejší, ale s menší
rezervou stability a s větším přenosem šumu na topení. Volba mezi nimi je
kompromis, který rozhodne ověřovací měření (kap. 8).

D složka zůstává vypnutá: šum čidla má směrodatnou odchylku 0,296 °C a
derivace by ho pustila rovnou na akční veličinu.

## 10. Ověření v Simulinku (8. 12. 2026)

Spuštěno `simulink_regulator.m`: smyčka PID Controller (Ideal, PI, Limit
output 0..100, anti-windup Clamping) → Saturation 0..100 → identifikovaná
soustava. Skok žádané teploty z 24,7 na 70 °C (teplota várky
v `BatchSequencer`).

![Ověření v Simulinku](simulink_overeni.png)

| parametry | Kp | Tn | překmit | ustálení do ±1 °C | max. výkon | bezpečnost v zesílení | šum čidla → výkon |
|---|---|---|---|---|---|---|---|
| **nové** (identifikace, lambda = 30 s) | 1,8 | 90 s | 0 % | 116 s | 84 % | 16,3 | 0,5 % |
| původní (odhad) | 10 | 20 s | 0 % | 37 s | 100 % | 2,8 | 3,0 % |

Kritické zesílení soustavy je Ku = 29,7 (perioda kmitů 12,6 s).

Pro srovnání další ladění na stejném modelu:

| ladění | Kp | Tn | překmit | ustálení | GM |
|---|---|---|---|---|---|
| lambda = 15 s | 3,28 | 90 s | 0 % | 156 s | 8,9 |
| lambda = 10 s | 4,52 | 90 s | 0 % | 158 s | 6,5 |
| lambda = 6 s | 6,49 | 90 s | 0 % | 144 s | 4,5 |
| Kp = 5, Tn = 60 s | 5 | 60 s | 0 % | 92 s | 5,8 |
| `pidtune` | 0,76 | 35 s | 13 % | 266 s | 37,6 |

**Co z toho plyne:**

- Při skoku o 45 °C je akční zásah dlouho v saturaci (100 %). Lambda
  ladění předpokládá lineární smyčku bez saturace, proto větší Kp s Tn = τ
  odezvu **nezrychlí** — o konci náběhu rozhoduje integrační složka.
- Původní parametry jsou na modelu nejrychlejší a bez překmitu, ale mají
  nejmenší rezervu (zesílení soustavy smí vzrůst jen 2,8×, např. při menší
  hladině vody je soustava rychlejší) a šum čidla rozkmitává topení o ±3 %.
- Nové parametry jsou pomalejší, ale velmi robustní, s klidným akčním
  zásahem. Pro pasterizaci, kde je překročení teploty nepřípustné (mez
  95 °C) a 2 minuty náběhu proti celé várce nehrají roli, je to obhajitelná
  volba.
- Rozhodnutí potvrdí **ověřovací měření** na simulátoru (kap. 8): natočit
  ve Scope várku s oběma sadami parametrů a porovnat s grafem výše.

## 11. Test regulátoru na soustavě

Do téhle chvíle je regulátor ověřený jen na modelu. Tohle je zkouška, která
patří do zprávy.

### Příprava

1. **Regenerovat trial licenci** — bez ní Activate Configuration neprojde.
2. V IDE nechat znovu načíst `Heater.TcPOU` z disku. Soubor se od poslední
   editace v IDE změnil (parametry PID a převod na řádku 118); uložení
   z editoru by změny přepsalo zpátky.
3. Activate Configuration, Login, Start.
4. Nádrž napuštěná, oba ventily zavřené, voda **vychladlá na okolní teplotu**.
   Po měření přechodové charakteristiky zůstane kolem 93 °C a vychladnutí
   na 26 °C trvá asi 6 minut. Studený start je pro test podstatný — ukáže
   chování při velké regulační odchylce.

### Měření

1. Scope, graf **Identifikace ohrevu**, Start Record.
2. Ohřev přepnout do **automatu**.
3. `ParamHeatingSetPointAutomat` nastavit na **60**, zapsat přes Write Values.
4. Nechat běžet aspoň 5 minut, ať je vidět i ustálený stav.
5. Pro druhou část zkoušky změnit žádanou hodnotu na **70** a nechat dalších
   5 minut běžet. Integrátor je už nabitý, takže je to jiná situace než
   studený start a stojí za to ji ukázat.
6. Stop Record, uložit jako `.svdx`, exportovat jako `test_regulatoru.csv`.

### Co má vyjít

Simulace uzavřené smyčky s identifikovaným modelem, saturací 0 až 100 %
a anti-windupem. V PLC jsou od 8. 12. parametry z kap. 12 (`Kp = 3,5`,
`Tn = 50 s`); pro srovnání i předchozí ladění `Kp = 1,8`, `Tn = 90 s`:

| veličina | 25 → 60 °C, Kp 3,5 / Tn 50 | 60 → 70 °C, Kp 3,5 / Tn 50 | 25 → 60 °C, Kp 1,8 / Tn 90 | 60 → 70 °C, Kp 1,8 / Tn 90 |
|---|---|---|---|---|
| počáteční výkon | 100 % | 59 % | 64 % | 41 % |
| maximální výkon | 100 % (asi 7 s) | 61 % | 66 % | 42 % |
| překmit | 0,7 °C | 0,7 °C | 0 °C | 0 °C |
| čas do pásma +-1 °C | 46 s | 27 s | 108 s | 72 s |
| ustálený výkon | 23 % | 30 % | 23 % | 30 % |
| trvalá regulační odchylka | 0 °C | 0 °C | 0 °C | 0 °C |

Při studeném startu s novými parametry narazí výkon na 100 % jen asi na
7 s, pak je smyčka v lineární oblasti a předpověď má platit docela přesně.

> **Pozor na šum.** Čidlo teploty má směrodatnou odchylku 0,296 °C, takže
> se ustálená teplota bude pohybovat v pásmu zhruba +-0,9 °C kolem žádané
> a topný výkon bude kmitat asi o +-1 % (to je `Kp` krát šum). To není
> závada regulátoru, to je šum měření. Proto je kritérium pásmo +-1 °C
> a ne těsnější.

### Co znamená, když to nevyjde

| příznak | příčina |
|---|---|
| překmit přes 5 °C | `Kp` je vysoké nebo vyšlo zesílení soustavy menší, než je |
| pomalé kmitání s periodou v minutách | `tTn` je příliš krátké |
| trvalá odchylka od žádané hodnoty | integrační složka nepracuje, nebo výstup trvale saturuje |
| výkon trvale na 100 % | žádaná teplota je nad tím, co soustava uhraje |
| ustálení výrazně pomalejší než 46 s (studený start na 60 °C) | zesílení soustavy je ve skutečnosti menší, model je třeba přeidentifikovat |

### Nepovinně: odolnost proti poruše

Hezčí důkaz funkce integrační složky než samotný skok žádané hodnoty:
nechat teplotu ustálit na 60 °C a pak krátce otevřít napouštěcí ventil.
Přiteče studená voda, teplota klesne a regulátor ji musí sám vrátit zpátky
na 60 °C bez trvalé odchylky. Do zprávy je to dobrý obrázek.

## 12. Návrh regulátoru nástrojem PID Tuner (8. 12. 2026)

Skript `navrh_regulatoru.m` projde postup kap. 11.1.3 a vygeneruje obrázky
do `obrazky/`. Potřebuje Simulink Control Design (už je nainstalovaný).

### Postup

1. **Identifikace** — proložení naměřené přechodové charakteristiky
   modelem prvního řádu se zpožděním (kap. 9).

   ![Identifikace](obrazky/obr1_identifikace.png)

2. **Regulační smyčka v Simulinku** podle skript: PID Controller ve formě
   Ideal (PI, Limit output 0..100, anti-windup Clamping), Saturation 0..100,
   identifikovaná soustava.

   ![Model v Simulinku](obrazky/obr2_model_simulink.png)

3. **Linearizace a ladění.** Soustava se linearizuje přímo z modelu
   (`linearize`, stejně jako tlačítko *Tune*) a `pidtune` hledá PI
   regulátor pro mřížku rychlostí odezvy (posuvník *Response time*,
   šířka pásma 0,005–0,15 rad/s) a fázových bezpečností 60–80° (posuvník
   *Transient Behavior*) — 125 návrhů. Každý se odsimuluje i se saturací.

   ![Vliv rychlosti odezvy](obrazky/obr3_ladeni_rychlost.png)

   Nejlepší návrh samotného PID Tuneru pro skok na 70 °C je Kp = 4,75,
   Tn = 29 s. PID Tuner ale ladí lineární smyčku a na jeden skok — při
   jiném skoku je saturace jinak dlouhá a tenhle návrh přeleze o 1,5 °C.

4. **Doladění na provozní situace.** Návrhy PID Tuneru a jemná mřížka kolem
   nich (jako ruční posun posuvníků) se ověří na třech situacích:
   studený start na 70 °C, studený start na 60 °C a změna 60 → 70 °C.
   Kritéria: překmit nejvýš 0,7 °C v každé situaci (zbytek do pásma
   ±1 °C fáze Heating je rezerva na šum čidla), bezpečnost v zesílení
   aspoň 4 (model platí pro jednu hladinu), šum na výkonu pod 2 %.
   Vybere se nejrychlejší.

   | parametry | 24,7 → 70 °C | 24,7 → 60 °C | 60 → 70 °C | bezpečnost v zesílení |
   |---|---|---|---|---|
   | PID Tuner Kp 4,75 / Tn 29 s | 0,75 °C / 45 s | 1,19 °C / 67 s | 1,48 °C / 56 s | 6,0 |
   | **vybráno Kp 3,5 / Tn 50 s** | **0,19 °C / 62 s** | **0,69 °C / 46 s** | **0,67 °C / 27 s** | **8,3** |
   | předchozí Kp 1,8 / Tn 90 s | 0 °C / 116 s | 0 °C / 109 s | 0 °C / 72 s | 16,3 |

   (překmit / doba do pásma ±1 °C od skoku)

5. **Rezervy stability** vybraného návrhu:

   ![Frekvenční charakteristika](obrazky/obr4_bode_rezervy.png)

6. **Ověření v Simulinku** proti předchozím a původním parametrům:

   ![Ověření v Simulinku](obrazky/obr5_overeni_simulink.png)

   | parametry | překmit | ustálení | max. výkon | bezpečnost v zesílení |
   |---|---|---|---|---|
   | **nové Kp 3,5 / Tn 50 s** | 0,5 % | 62 s | 100 % | 8,3 |
   | předchozí Kp 1,8 / Tn 90 s | 0 % | 116 s | 84 % | 16,3 |
   | původní Kp 10 / Tn 20 s | 0 % | 37 s | 100 % | 2,8 |

### Výsledek

V [Heater.TcPOU](../MPCAUP_Tanky/PLC_Tank/POUs/Heater.TcPOU):

```iecst
pidParameters.fKp := 3.5;
pidParameters.tTn := T#50S;
pidParameters.tTv := T#0S;
```

Oproti předchozímu ladění je náběh na teplotu zhruba dvakrát rychlejší
při stále velké rezervě stability (8,3 proti 2,8 u původního odhadu).
Překmit do 0,7 °C zůstává v pásmu ±1 °C, takže fáze ohřevu ho nepozná.
Potvrzení na soustavě: test v kap. 11 (očekávané hodnoty jsou tam už
přepočítané pro nové parametry).

## 13. Závislost na hladině (8. 12. 2026)

Identifikace proběhla při jedné hladině, ale tepelná kapacita nádrže
se s množstvím vody mění. Pro kontrolu je tepelný model přepsaný přímo
z metody `Tank.Run()` simulátoru `maup.NET` (skript `overeni_hladiny.py`,
stačí Python bez knihoven):

```
plášť:  C_T · dTt/dt = P − bTV·(Tt − Tv)                     C_T = 300 kg · 465 J/kgK
voda:   (m0 + m)·c · dTv/dt = bTV·(Tt − Tv) − bVO·(Tv − To)
        P = 15 MW · výkon/100, bTV = 50 kW/K, bVO = 100 kW/K, m0 = 300 kg
```

- **Zesílení na hladině nezávisí:** K = 15 MW / (100 · bVO) = 1,5 °C/%
  (identifikace: 1,515).
- **Časová konstanta s hladinou roste:** τ = (m0 + 1000·h)·c / bVO
  = 12,5 + 41,8·h s — od 25 s při 0,3 m do 96 s při 2 m. Identifikovaných
  90,4 s odpovídá hladině asi 1,86 m.
- **Zpoždění** dělá plášť nádrže (asi 3 s, identifikace: 3,2 s).

Identifikovaný model tedy fyzice simulátoru odpovídá. Regulátor
Kp = 3,5 / Tn = 50 s na přesném modelu (překmit / doba do pásma ±1 °C):

| hladina | τ | 25 → 70 °C | 25 → 60 °C | 60 → 70 °C |
|---|---|---|---|---|
| 0,3 m | 25 s | 0 °C / 111 s | 0 °C / 88 s | 0 °C / 11 s |
| 1,0 m | 54 s | 0 °C / 86 s | 0 °C / 48 s | 0,12 °C / 20 s |
| **1,5 m (receptura)** | **75 s** | **0 °C / 62 s** | **0,27 °C / 43 s** | **0,47 °C / 25 s** |
| 2,0 m (maximum) | 96 s | 0,55 °C / 62 s | 1,13 °C / 98 s | 0,76 °C / 30 s |

Regulátor je stabilní a bez kmitání na celém rozsahu hladin. Při malé
hladině je soustava rychlá a odezva jen pomalejší (bez překmitu), při
plné nádrži překmitne nejvýš o 1,1 °C — fáze ohřevu jen chvíli počká
na návrat do pásma. Pro hladinu z receptury (1,5 m) je odezva nejlepší.

Pro srovnání: původní odhad Kp 10 / Tn 20 s při malé hladině kmitá
(překmit 2 °C, pět průchodů žádanou hodnotou při 1 m).

Kdyby bylo potřeba stejnou odezvu na všech hladinách, šlo by parametry
přepočítávat podle hladiny (`Tn ≈ τ(h)`), tzv. gain scheduling. Pro tuhle
úlohu to potřeba není.
