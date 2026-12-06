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
> **95 °C po dobu 1 s**, a uvolní ji až pod 90 °C. Při 100 % výkonu to podle
> komentáře v kódu roste ~1,45 °C/s, takže se tam dostaneš rychle. Proto 60 %
> a ne 100 % — a měření hlídej.

## 3. Export

`Scope → Export`, krok po kroku podle kap. 11.1:

| volba | hodnota |
|---|---|
| formát | Character Separated Values |
| kanály | teploty **a topný výkon** |
| časová perioda | ponechat doporučenou (uloží se celý záznam) |
| parametry exportu | Cull Timestamp |
| CSV-Separator | Semicolon |
| Decimal mark | Point |
| Header configuration | None |
| název | `sys_data.csv` |

Skripta exportují jen obě teploty. **Exportuj i topný výkon** — bez něj nemáš
vstupní signál soustavy a zůstane ti jen uzavřená smyčka.

Výsledek vypadá takhle, pro každý kanál dvojice sloupců čas a hodnota:

```
133758861805030000;0;133758861805030000;0
133758861806030000;0;133758861806030000;0
```

Časová značka je LDAP/FILETIME, tedy počet 100 ns intervalů od roku 1601.

## 4. MATLAB

Soubor `sys_data.csv` dej do stejné složky jako `nacti_data.m` a spusť skript.
Načte data, převede časové značky na sekundy, vykreslí průběh a připraví
proměnnou `data` typu `iddata`.

Pak kap. 11.1.2:

```matlab
systemIdentification        % Import data -> Data object -> data
```

Zkus odhadnout *Transfer Function Model* nejdřív s jedním pólem, pak se dvěma,
a porovnej *Best Fits*. Ohřev kapaliny bývá dobře popsaný setrvačným článkem
prvního řádu s dopravním zpožděním.

Kap. 11.1.3 — návrh:

```matlab
pidTuner(sys, 'PI')         % sys = model vyexportovaný z identifikace
```

Posuvníky *Response time* a *Transient Behavior*, pak *Update block*.
Derivační složku nech vypnutou — komentář v kódu správně říká, že čidlo
teploty je zašuměné a D složka by šum zesilovala.

## 5. Přenos parametrů zpět do PLC

MATLAB dává PID v paralelním tvaru (`Kp`, `Ki`, `Kd`), ale `FB_CTRL_PID`
v TwinCATu chce **standardní tvar** s časovými konstantami. Převod:

```
fKp = Kp
tTn = Kp / Ki        [s]   integrační časová konstanta
tTv = Kd / Kp        [s]   derivační časová konstanta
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

## 6. Ověření

Přepni ohřev zpět do automatu, zadej žádanou teplotu a natoč stejný graf znovu.
Do technické zprávy patří obojí — průběh s původními a s novými parametry.
To je přesně to, co znamená „optimalizace regulačního děje".
