# Čítač dávek — co je v PLC a jak ho dostat do vizualizace

## V PLC hotovo

V [BatchSequencer.TcPOU](../MPCAUP_Tanky/PLC_Tank/POUs/BatchSequencer.TcPOU):

```iecst
// Citac dokoncenych davek. Neni RETAIN - restart PLC jej vynuluje.
{attribute 'OPC.UA.DA' := '1'}
BatchCount : INT;
{attribute 'OPC.UA.DA' := '1'}
bResetCount : BOOL;         // vynuluje citac (tlacitko Res. count)
```

Inkrement je v kroku 50 sekvence, tedy tam, kde várka končí:

```iecst
50:	// batch finished - krok se provede prave jednou za davku
	IF BatchCount < 32767 THEN	// bez preteceni zpatky na nulu
		BatchCount := BatchCount + 1;
	END_IF
	IF bCyclic THEN
		State := 10;
	ELSE
		State := 0;
	END_IF
```

Proč právě tam: krok 50 se v každé várce provede přesně jednou — hned
v témže cyklu z něj sekvence odskočí na 10 (cyklický režim) nebo na 0.
Nemůže se tedy stát, že by se jedna várka spočítala dvakrát.

Reset je nahoře u obsluhy `bStop`, aby šel zmáčknout kdykoli:

```iecst
IF bResetCount THEN
	bResetCount := FALSE;
	BatchCount := 0;
END_IF
```

Počítají se **dokončené** várky. Várka zrušená tlačítkem STOP nebo zastavená
poruchou se nepočítá, protože se do kroku 50 nikdy nedostane. To je podle mě
správně — čítač má říkat, kolik se vyrobilo, ne kolik se zkusilo.

Typ je `INT` a formát `%d`, stejně jako u `Mixing.ParamTimeSec` a
`Mixing.ElapsedTimeSec`, které už ve vizualizaci jsou.

Projekt jsem s touhle změnou přeložil: 0 failed projects.

> **Čítač se nuluje při restartu PLC.** Pokud má přežít restart, stačí ho
> přesunout do `VAR RETAIN` bloku. Neudělal jsem to, protože to vyžaduje
> nastavení persistentní paměti v konfiguraci a pro předvedení to není
> potřeba.

## Ve vizualizaci — 5 minut klikání

Nejjednodušší cesta je **zkopírovat prvek, který už děláš to samé**, a změnit
mu dvě vlastnosti. Ručně to v XML needitovat — geometrie prvků je v
`Visualization.TcVIS` uložená v nedokumentovaných číselných polích a šlo by to
rozbít.

### 1. Zobrazení počtu

1. V TcXaeShell otevři **VISUs → Visualization**.
2. Najdi textové pole, které zobrazuje **„Míchání %d s“** (panel Phase
   Mixing). Je to `VisuFbElemTextfield` navázaný na
   `Global.Tank1.Mixing.ElapsedTimeSec` a je **jen pro čtení** — přesně to,
   co potřebuješ.
3. Klikni na něj, **Ctrl+C**, **Ctrl+V**. Kopie se objeví vedle, přetáhni ji
   do panelu **Batch sequence** pod tlačítka START/STOP.
4. V okně **Properties** změň dvě věci:

   | vlastnost | nová hodnota |
   |---|---|
   | **Texts → Text** | `Dávek: %d` |
   | **Text variables → Text variable** | `BatchSequencer.BatchCount` |

To je všechno. Protože jsi kopíroval prvek bez vstupní konfigurace, nové pole
je taky jen pro čtení a nikdo do čítače neklikne.

> Kdybys kopíroval místo toho některé z editovatelných polí (Fill level,
> Req. temp…), mělo by nové pole v **Input configuration** akci
> *Write Variable* a obsluha by si do čítače mohla napsat, co chce.
> Pak tu akci smaž.

### 2. Tlačítko pro vynulování

1. Najdi na kterémkoli panelu fáze tlačítko **Res. Done**.
2. **Ctrl+C**, **Ctrl+V**, přetáhni vedle čítače.
3. V **Properties** změň:

   | vlastnost | nová hodnota |
   |---|---|
   | **Texts → Text** | `Res. count` |
   | **Input configuration → Toggle → Variable** | `BatchSequencer.bResetCount` |

   (U `Res. Done` je tam `…Cmd.ResetDone`, takže jen přepíšeš cestu.)

Pokud má tlačítko místo textu **Text id** odkaz do `GlobalTextList`, buď tam
přidej novou položku, nebo text id smaž a napiš text přímo — pro jedno
tlačítko je to jednodušší.

### 3. Vyzkoušení

1. **Build → Build Solution**, **Activate Configuration**, **Login**,
   **Start**.
2. V panelu Batch sequence zapni **Cyclic** a dej **START**.
3. Po každém dokončeném vypuštění má čítač povyskočit o jedničku.
4. **Res. count** ho vynuluje.

Rychlejší zkouška bez čekání na celou várku: v online pohledu na
`BatchSequencer` zapiš `State := 50` a potvrď. Čítač se zvedne o jedničku
a sekvence odskočí dál.

## Než začneš

**V TcXaeShell (PID 3044) máš projekt otevřený od 20:54, tedy z doby před
touhle úpravou.** `BatchSequencer.TcPOU` se od té doby na disku změnil. Když
ten soubor uložíš z editoru, čítač přepíšeš zpátky. Nech si ho načíst znovu z
disku — TwinCAT se sám zeptá „file has been changed outside the editor“ —
nebo soubor zavři bez uložení a otevři znovu.

## Zbývá dopsat do dokumentace

Až prvky na obrazovce budou, přidat do manuálu
([MANUAL.md](MANUAL.md), [kap_manual.tex](kap_manual.tex)):

- do tabulky polí jen pro čtení řádek `Dávek: %d` → `BatchSequencer.BatchCount`
- do tabulky tlačítek řádek `Res. count` → vynuluje čítač dokončených várek
- větu, že se počítají jen dokončené várky a že restart PLC čítač nuluje
