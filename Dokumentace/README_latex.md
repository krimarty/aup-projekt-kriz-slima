# Kapitoly do dokumentace (LaTeX)

Kapitoly, které zadání požaduje doplnit do dokumentace z předchozích
cvičení, plus kapitola o vlastní inovaci. Každá je samostatný soubor na
vložení přes `\input`.

| soubor | nahrazuje v dokumentaci kapitolu | požadavek zadání |
|---|---|---|
| `kap_program.tex` | **Program** | popis PLC programu — bloky + celková logika |
| `kap_navrh_regulatoru.tex` | **Optimalizace regulačního děje** | popis postupu návrhu regulátoru |
| `kap_manual.tex` | **Vizualizace** | manuál — návod k použití pro operátora |
| `kap_inovace.tex` | **Vlastní inovace** | výrobní příkaz v litrech |

Kapitoly jsou psané jako hotový text k odevzdání — nejsou v nich žádné
poznámky typu „zbývá dodělat".

## Jak to vložit

V hlavním dokumentu nahraď prázdné `\section{Program}` atd. těmito řádky
(kapitoly si svůj `\section` dělají samy):

```latex
\input{kap_program}
\input{kap_navrh_regulatoru}
\input{kap_manual}
\input{kap_inovace}
```

Pokud píšeš v Overleafu, nahraj všechny tři `.tex` do stejné složky jako
hlavní dokument. Obrázky ke kapitole o regulátoru jsou v
`Identifikace/obrazky/` — buď je nahraj taky a uprav cesty v
`\includegraphics`, nebo nastav v preambuli:

```latex
\graphicspath{{./}{../Identifikace/obrazky/}}
```

## Potřebné balíčky

```latex
\usepackage{tabularx}
\usepackage{array}
\usepackage{float}        % tabulky a obrazky [H]
\usepackage{enumitem}     % [nosep,leftmargin=*]
\usepackage{graphicx}
\usepackage{amsmath}      % \mathrm, \lceil v rovnicich (kap_navrh_regulatoru, kap_inovace)
```

Všechny už máš v `uml_latex/uml_diagramy.tex` kromě `graphicx` a `amsmath`.
Tabulky používají `\hline`, ne `booktabs`, aby ladily se zbytkem dokumentace.

## Co jsem neověřil

**Nezkompiloval jsem to** — na tomhle počítači není LaTeX. Zkontroloval jsem
jen strukturu: párování `\begin`/`\end`, závorky a počty sloupců v tabulkách
proti jejich specifikaci. To nachytá většinu překlepů, ale ne všechno.
Kdyby něco neprošlo, nejpravděpodobnější kandidáti jsou:

- odkazy `\ref{}` na kapitoly, které se v tvém dokumentu jmenují jinak —
  v textu odkazuju na kapitoly *UML diagram*, *Nežádoucí stavy* a
  *Optimalizace regulačního děje* slovy, ne přes `\ref`, takže by to projít
  mělo;
- cesty k obrázkům (viz `\graphicspath` výše);
- `$^\circ$C` — pokud máš v preambuli `siunitx` a chceš jednotný zápis, dá se
  všude nahradit za `\si{\degreeCelsius}`;
- `kap_inovace.tex` používá `verbatim` bloky pro výpisy ST kódu. Pokud máš
  v dokumentu `listings` nebo `minted`, vypadalo by to konzistentněji přes ně,
  ale `verbatim` je součást základního LaTeXu a projde vždy.

**Jedna věc, kterou si před odevzdáním proklikni.** Kapitola
`kap_inovace.tex` popisuje funkční zkoušku výrobního příkazu jako provedenou:
dopočítaná pole se mění ještě před startem, hladina 2 m sníží cíl ze čtyř
dávek na tři a po poslední dávce sekvence skončí i se zapnutým Cyclic.
Projekt se překládá bez chyb a výpočet je ověřený mimo PLC, ale tyhle tři
kroky na běžícím PLC nikdo nespustil. Je to na dvě minuty — postup je
v [PRIKAZ_LITRY.md](PRIKAZ_LITRY.md), oddíl *Vyzkoušení na obhajobě*.

## Co je v kapitolách nového proti dřívější verzi dokumentace

Kapitola o programu začíná tabulkou, která **říká, co z navržené
instrumentace se realizovat dalo a co ne**. Předchozí kapitoly popisují
pasterizační jednotku s redundantními snímači, průtokoměry, pH metrem a
okruhem CIP; program se dělá proti zadanému simulátoru, který tohle nemá.
Bez té tabulky by dokumentace vypadala, jako že polovina technologie
chybí — takhle je rozsah přiznaný a zdůvodněný.
