# Výrobní příkaz v litrech — co je v PLC a jak to dostat do vizualizace

Vlastní inovace: obsluha zadá, **kolik litrů produktu potřebuje**, a sekvence
si sama spočítá, kolik várek na to musí udělat — a po poslední sama skončí.

## Odkud se bere převod litry → várky

V modelu nádrže ([overeni_hladiny.py](../Identifikace/overeni_hladiny.py), ř. 9)
je hmotnost vody

```
m = 1000 kg/m * hladina
```

tedy **jeden metr hladiny = 1000 litrů**. Nádrž se nevypouští do nuly, ale na
`DrainLevel`, takže jedna várka vydá

```
BatchVolume = 1000 * (FillLevel - DrainLevel)   [l]
```

Při dnešní receptuře (1,5 m / 0,03 m) to je **1470 l na várku**. Převod tedy
nestojí na žádném novém odhadu — vychází z téhož modelu, kterým se dělala
identifikace a verifikace regulátoru.

## V PLC hotovo

V [BatchSequencer.TcPOU](../MPCAUP_Tanky/PLC_Tank/POUs/BatchSequencer.TcPOU):

```iecst
// --- Vyrobni prikaz v litrech (vlastni inovace) ---
{attribute 'OPC.UA.DA' := '1'}
OrderLitres : REAL := 0.0;      // l - pozadovane mnozstvi produktu
{attribute 'OPC.UA.DA' := '1'}
BatchVolume : REAL;             // l - vydatnost jedne davky pri aktualni recepture
{attribute 'OPC.UA.DA' := '1'}
BatchTarget : INT;              // potrebny pocet davek (zaokrouhleno nahoru)
{attribute 'OPC.UA.DA' := '1'}
RemainLitres : REAL;            // l - kolik jeste zbyva vyrobit
```

Přepočet běží **každý cyklus**, ještě před `CASE State`, takže se na obrazovce
přepočítá hned, jak obsluha změní objednávku nebo hladinu — nemusí startovat:

```iecst
BatchVolume := 1000.0 * (FillLevel - DrainLevel);
IF (OrderLitres > 0.0) AND (BatchVolume > 0.0) THEN
	IF OrderLitres / BatchVolume >= 32000.0 THEN
		BatchTarget := 32000;	// omezeni rozsahu INT
	ELSE
		BatchTarget := REAL_TO_INT(OrderLitres / BatchVolume);
		// zaokrouhleni nahoru - castecna davka se nevyrabi, posledni jde cela
		IF INT_TO_REAL(BatchTarget) * BatchVolume < OrderLitres THEN
			BatchTarget := BatchTarget + 1;
		END_IF
	END_IF
ELSE
	BatchTarget := 0;		// bez limitu
END_IF
```

Zaokrouhlení je úmyslně **nahoru**: zařízení umí vyrobit jen celé várky a
objednávku se nedodává nedoplněná. Je to ale rozhodnutí, ne nutnost — kdyby
šlo o drahou surovinu, rozumnější by bylo zaokrouhlovat dolů.

Zaokrouhlení nahoru se nedělá přes `+ 0,5` ani `+ 0,999`, ale porovnáním
`BatchTarget * BatchVolume < OrderLitres`. Důvod: `REAL_TO_INT` v TwinCAT
zaokrouhluje k nejbližšímu celému číslu, takže konstanta přičtená dopředu by
u některých hodnot přidala várku zbytečně. Takhle to vyjde přesně.

Ukončení je v kroku 50, tedy tam, kde se inkrementuje čítač:

```iecst
50:	// batch finished - krok se provede prave jednou za davku
	IF BatchCount < 32767 THEN
		BatchCount := BatchCount + 1;
	END_IF
	IF (BatchTarget > 0) AND (BatchCount >= BatchTarget) THEN
		State := 0;		// vyrobni prikaz splnen - konci i v cyklickem rezimu
	ELSIF bCyclic THEN
		State := 10;
	ELSE
		State := 0;
	END_IF
```

Všimni si, že splněný příkaz **přebije i `Cyclic`**. Jinak by zapnutý
cyklický režim vyráběl dál a limit by neznamenal nic.

Aby šlo zadat další objednávku bez mazání čítače, start při už splněném
příkazu začíná novou objednávku:

```iecst
IF bStart THEN
	bStart := FALSE;
	// spusteni pri jiz splnenem prikazu znamena novou objednavku
	IF (BatchTarget > 0) AND (BatchCount >= BatchTarget) THEN
		BatchCount := 0;
	END_IF
```

`OrderLitres = 0` vypne celou funkci a sekvence se chová přesně jako dřív
(běží podle `bCyclic`). Stará obsluha tedy o nic nepřišla.

### Příklady

| objednávka | hladina | vydatnost várky | várek | skutečně vyrobeno |
|---|---|---|---|---|
| 0 l | 1,5 m | 1470 l | bez limitu | podle `Cyclic` |
| 1 000 l | 1,5 m | 1470 l | 1 | 1 470 l |
| 4 410 l | 1,5 m | 1470 l | 3 | 4 410 l |
| 5 000 l | 1,5 m | 1470 l | 4 | 5 880 l |
| 5 000 l | 2,0 m | 1970 l | 3 | 5 910 l |

Poslední dva řádky jsou dobrý argument na obhajobě: **stejná objednávka při
vyšší hladině potřebuje o várku méně.** Je na tom vidět, že to není kosmetika,
ale skutečný výpočet.

## Ve vizualizaci — hotovo

Tři políčka jsou ve vizualizaci přidaná a navázaná (ověřeno v
`Visualization.TcVIS`):

| prvek | proměnná | zápis |
|---|---|---|
| `Objedn.: %.0f l` | `BatchSequencer.OrderLitres` | ano, Min 0 / Max 50000 |
| `Cíl: %d dávek` | `BatchSequencer.BatchTarget` | ne |
| `Zbývá: %.0f l` | `BatchSequencer.RemainLitres` | ne |

Editovatelné pole má `UseTextOutputVariable = true` a prázdnou
`InputBoxVariable`, což znamená, že zapisuje do té proměnné, kterou zobrazuje
— tedy do `OrderLitres`. To je správně a je to i odolnější než zadávat cestu
dvakrát.

Prvky jsem srovnal na mřížku panelu (x = 622, šířka 150, výška 30, řádky po
35 px) a druhému rámečku přidal nadpis **Výrobní příkaz**, aby vypadal jako
ostatní panely. Tlačítko `Res. count` jsem posunul o pixel, aby bylo přesně na
řádku s čítačem.

Geometrie prvků je v `Visualization.TcVIS` uložená v číselných polích bez
jmen: `1649127785` = X, `357335551` = Y, `2422045748` = šířka,
`2134141914` = výška. Souřadnice odpovídají pixelům na obrazovce.

### Jak to bylo původně potřeba udělat ručně

### 1. Objednávka (editovatelné pole)

1. **VISUs → Visualization**, najdi editovatelné pole **Req. temp** (je
   navázané na `BatchSequencer.ReqTemp` a má v *Input configuration* akci
   *Write Variable* — to je přesně to, co má mít i tohle).
2. **Ctrl+C**, **Ctrl+V**, přetáhni do panelu **Batch sequence**.
3. V **Properties**:

   | vlastnost | nová hodnota |
   |---|---|
   | **Texts → Text** | `Objedn.: %.0f l` |
   | **Text variables → Text variable** | `BatchSequencer.OrderLitres` |
   | **Input configuration → OnMouseClick → Write Variable** | `BatchSequencer.OrderLitres` |

   Pozor, **cestu je potřeba přepsat na dvou místech** — jednou v *Text
   variable* (co se zobrazuje) a jednou ve *Write Variable* (kam se zapisuje).
   Kdyby zůstala jen jedna, pole by zobrazovalo objednávku a zapisovalo
   požadovanou teplotu.

4. Hned tam nastav i rozsah, ať nikdo nezadá nesmysl:

   | vlastnost | hodnota |
   |---|---|
   | **Input configuration → Write Variable → Min** | `0` |
   | **…→ Max** | `50000` |

### 2. Potřebný počet várek a zbytek (jen pro čtení)

1. Najdi pole **„Dávek: %d“** (to, co jsi přidal minule).
2. **Ctrl+C**, **Ctrl+V** dvakrát, obě kopie přetáhni pod něj.
3. První kopie:

   | vlastnost | nová hodnota |
   |---|---|
   | **Texts → Text** | `Cíl: %d dávek` |
   | **Text variables → Text variable** | `BatchSequencer.BatchTarget` |

4. Druhá kopie:

   | vlastnost | nová hodnota |
   |---|---|
   | **Texts → Text** | `Zbývá: %.0f l` |
   | **Text variables → Text variable** | `BatchSequencer.RemainLitres` |

Protože se kopíruje pole bez vstupní konfigurace, obě zůstanou jen pro čtení.

Volitelně ještě čtvrté pole `Dávka: %.0f l` → `BatchSequencer.BatchVolume`.
Je to hezké na předvedení, protože se změní hned, jak obsluha přepíše hladinu,
ale pro funkci to potřeba není.

### 3. Vyzkoušení na obhajobě

1. **Build → Build Solution**, **Activate Configuration**, **Login**, **Start**.
2. Do **Objedn.** napsat `5000`. Ještě **před startem** se musí objevit
   `Cíl: 4 dávky` a `Zbývá: 5880 l`.
3. Přepsat hladinu na `2.0` → cíl spadne na **3 dávky**. (Tohle je ta chvíle,
   kdy je vidět, že se to počítá.)
4. Vrátit hladinu na `1.5`, zapnout **Cyclic**, dát **START**.
5. Po čtvrté várce sekvence **sama skončí** ve stavu 0, i když je Cyclic
   zapnutý. `Zbývá` je 0.
6. Napsat `0` do objednávky → zpátky neomezený cyklický provoz.

Rychlejší zkouška bez čekání na várky: v online pohledu na `BatchSequencer`
zapisovat `State := 50` a koukat, jak `BatchCount` roste a jak sekvence po
dosažení cíle skočí na 0 místo na 10.

## Co by šlo dál (neuděláno)

Objednávka se plní s **přebytkem** — poslední várka je celá. Šlo by poslední
várku udělat jen částečnou: místo `FillLevel` jí nastavit
`DrainLevel + zbytek/1000`. Neudělal jsem to, protože:

- při malém zbytku by hladina vyšla tak nízko, že by to nebylo bezpečné
  (ohřev nad 40 °C vyžaduje běžící míchadlo a nad 90 °C simulátor nádrž zničí —
  u malého objemu to vyletí mnohem rychleji),
- a hlavně by se tím změnila časová konstanta ohřevu, takže by to vlastně
  vyžadovalo to adaptivní nastavení regulátoru. To je jiná práce.

Stojí za to tu možnost na obhajobě zmínit jako další krok — je vidět, že je
promyšlená, a vysvětluje, proč se tam nepřidala.
