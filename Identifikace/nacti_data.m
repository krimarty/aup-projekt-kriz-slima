%% NACTI_DATA  Nacteni zaznamu z TwinCAT Scope pro identifikaci soustavy
%
%  Kapitola 11.1.1 skript MPC-AUP.
%
%  Ocekava soubor sys_data.csv exportovany ze Scope takto:
%     Scope -> Export -> Character Separated Values
%     CSV-Separator:      Semicolon
%     Decimal mark:       Point
%     Header configuration: None
%     Parametry exportu:  Cull Timestamp
%
%  Takovy soubor ma pro KAZDY kanal dva sloupce - casovou znacku a hodnotu:
%     133758861805030000;0;133758861805030000;0
%     \_____ kanal 1 _____/ \_____ kanal 2 _____/
%
%  Casova znacka je LDAP/FILETIME, tedy pocet 100ns intervalu od 1.1.1601.
%  Prevod na sekundy je proto nasobeni 1e-7; nas zajima jen cas od zacatku
%  zaznamu, takze se prvni vzorek odecte a absolutni datum resit nemusime.

clear; clc; close all;

soubor = 'sys_data.csv';
if ~isfile(soubor)
    error(['Soubor %s nenalezen. Exportuj zaznam ze Scope ' ...
           '(Scope -> Export) do pracovniho adresare.'], soubor);
end

%% 1) Nacteni
try
    M = readmatrix(soubor, 'FileType', 'text', 'Delimiter', ';', ...
                   'DecimalSeparator', '.', 'NumHeaderLines', 0);
catch
    M = dlmread(soubor, ';');      % starsi MATLAB
end

M = M(all(isfinite(M), 2), :);     % zahodit nekompletni radky
if mod(size(M, 2), 2) ~= 0
    error(['Ocekavam sudy pocet sloupcu (cas+hodnota pro kazdy kanal), ' ...
           'nasel jsem %d. Zkontroluj, ze je v exportu zapnuty Cull Timestamp.'], ...
           size(M, 2));
end

pocet_kanalu = size(M, 2) / 2;
fprintf('Nacteno %d vzorku, %d kanalu.\n', size(M, 1), pocet_kanalu);

%% 2) Prevod casu a rozdeleni na kanaly
%  Kazdy kanal ma vlastni casovou osu, ale Scope je vzorkuje spolecne,
%  takze se lisi nanejvys o zlomek periody. Pro dalsi praci staci prvni.
t = (M(:, 1) - M(1, 1)) * 1e-7;        % [s] od zacatku zaznamu
y = M(:, 2:2:end);                     % hodnoty vsech kanalu

Ts = median(diff(t));
fprintf('Vzorkovaci perioda: %.3f s   delka zaznamu: %.1f s (%.1f min)\n', ...
        Ts, t(end), t(end) / 60);

%% 3) Rozpoznani kanalu
%  Scope exportuje kanaly v poradi, v jakem jsou v grafu, a to nemusi
%  odpovidat poradi, ve kterem jsme je zakladali (ve strome se radi
%  abecedne). Misto hadani se kanaly rozpoznaji podle toho, jak se chovaji:
%     skutecna teplota - meni se temer v kazdem vzorku (spojity, zasumeny)
%     topny vykon      - skokovy: dlouho konstantni, jednou se zmeni
%     zadana teplota   - po celou dobu mereni konstantni
%
%  Kdyby to urcilo spatne, vypln poradi rucne, napr. poradi = [2 1 3]:
%     poradi(1) = zadana, poradi(2) = skutecna, poradi(3) = vykon
poradi = [];

rozsah = max(y, [], 1) - min(y, [], 1);
zmeny  = mean(abs(diff(y, 1, 1)) > 1e-6, 1);       % jak casto se signal meni

if isempty(poradi)
    [~, i_skut] = max(zmeny);                      % nejvic zmen = merena teplota
    zbytek = setdiff(1:pocet_kanalu, i_skut);

    if pocet_kanalu >= 3
        [~, kam] = max(rozsah(zbytek));            % ze zbylych se vykon meni, zadana ne
        i_vykon  = zbytek(kam);
        i_zadana = zbytek(zbytek ~= i_vykon);
        poradi   = [i_zadana(1), i_skut, i_vykon];
    else
        poradi = [zbytek(1), i_skut];
    end
end

popisky = {'Zadana teplota [°C]', 'Skutecna teplota [°C]', 'Topny vykon [%]'};
nazvy = arrayfun(@(k) sprintf('Kanal %d', k), 1:pocet_kanalu, ...
                 'UniformOutput', false);
for k = 1:numel(poradi)
    nazvy{poradi(k)} = popisky{k};
end

fprintf('Rozpoznane kanaly (sloupec -> signal):\n');
for k = 1:numel(poradi)
    fprintf('   sloupec %d -> %s   (rozsah %.2f, zmeny %.0f %% vzorku)\n', ...
            poradi(k), popisky{k}, rozsah(poradi(k)), 100 * zmeny(poradi(k)));
end

%% 4) Kontrolni vykresleni
figure('Name', 'Namerena data', 'Color', 'w');
plot(t, y, 'LineWidth', 1.2);
grid on; xlabel('cas [s]'); ylabel('hodnota');
legend(nazvy, 'Location', 'best');
title('Zaznam z TwinCAT Scope');

%% 5) Volba vstupniho a vystupniho signalu
%  u = akcni velicina (vstup soustavy), y = regulovana velicina (vystup).
%
%  POZOR na to, co jsi vlastne menil:
%   - merenim v RUCNIM rezimu pri pevnem topnem vykonu dostanes odezvu
%     SAMOTNE SOUSTAVY (otevrena smycka) - z te se identifikuje spravne.
%     Pak je u = topny vykon [%], y = skutecna teplota.
%   - merenim se zapnutym PID meris UZAVRENOU SMYCKU; identifikace z ni
%     popisuje regulator i soustavu dohromady a pro navrh se nehodi.
%     Pak je u = zadana teplota, y = skutecna teplota.
%     Tuhle variantu vedou skripta, protoze exportuji jen obe teploty.

if numel(poradi) >= 3
    u = y(:, poradi(3));        % topny vykon - otevrena smycka
    vstup = 'Topny vykon [%]';
else
    u = y(:, poradi(1));        % zadana teplota - uzavrena smycka
    vstup = 'Zadana teplota [°C]';
    warning(['Mas jen 2 kanaly, takze identifikujes uzavrenou smycku. ' ...
             'Pro poradny model zmer odezvu v rucnim rezimu ' ...
             'a exportuj i kanal Topny vykon.']);
end
vystup = y(:, poradi(2));       % skutecna teplota

%% 6) Nulove pocatecni podminky
%  Kap. 11.1.1: "Chystame se dale identifikovat prenos systemu, ktery je
%  definovany pro nulove pocatecni podminky. Je tedy treba zajistit to, aby
%  oba prubehy (vstupni i vystupni signal) splnovaly podminku f(0) = 0."
%
%  Prakticky: od obou signalu se odecte jejich vychozi hodnota, takze skok
%  zacina z nuly. Bez toho identifikace spocita prenos, ktery sedi na
%  posunuta data, a zesileni soustavy vyjde spatne.
u0 = mean(u(1:max(1, round(0.02 * numel(u)))));      % prumer z prvnich 2 % zaznamu
y0 = mean(vystup(1:max(1, round(0.02 * numel(vystup)))));
u = u - u0;
vystup = vystup - y0;
fprintf('Odecteny pocatecni podminky: u0 = %.3f, y0 = %.3f\n', u0, y0);

%% 7) Dva zpusoby, jak pokracovat
%  a) PRES GUI, presne podle skript (kap. 11.1.2):
%     promenna sysdata ma prvni sloupec vstup a druhy vystup, takze
%     v okne System Identification se zadava doslova to, co je ve skriptech:
%        Input:         sysdata(:,1)
%        Output:        sysdata(:,2)
%        Starting time: 0
%        Sample time:   hodnota Ts vypsana vyse
sysdata = [u vystup];

figure('Name', 'Data pro identifikaci (nulove PP)', 'Color', 'w');
plot(t, sysdata, 'LineWidth', 1.2);
grid on; xlabel('cas [s]'); ylabel('odchylka od vychoziho stavu');
legend({vstup, 'Skutecna teplota [°C]'}, 'Location', 'best');
title('Vstup a vystup po odecteni pocatecnich podminek');

%  b) PRIMO PRIKAZEM - vyzaduje System Identification Toolbox
maIdent = ~isempty(ver('ident'));
if maIdent
    data = iddata(vystup, u, Ts);
    data.InputName  = vstup;
    data.OutputName = 'Skutecna teplota [°C]';
    data.TimeUnit   = 'seconds';
end

%% 8) Zalozni odhad modelu primo z prechodove charakteristiky
%  Klasicka metoda, ktera nepotrebuje zadny toolbox navic:
%     zesileni     K   = zmena vystupu / zmena vstupu v ustalenem stavu
%     casova konst tau = doba, za kterou vystup dosahne 63,2 % sve zmeny
%  Odpovida tomu, co skripta chteji vycist z charakteristiky rucne
%  (typ soustavy, zesileni, rad). Pro soustavu 1. radu je to dostacujici
%  a vysledek jde rovnou pouzit pro navrh regulatoru.

nkon = max(1, round(0.02 * numel(u)));
du = mean(u(end-nkon+1:end))      - mean(u(1:nkon));
dy = mean(vystup(end-nkon+1:end)) - mean(vystup(1:nkon));

[~, i_skok] = max(abs(diff(u)));
y_cil = vystup(i_skok) + 0.632 * dy;
if dy >= 0
    i_tau = find(vystup >= y_cil, 1, 'first');
else
    i_tau = find(vystup <= y_cil, 1, 'first');
end

if abs(du) < eps || isempty(i_tau)
    warning('Ve zaznamu nenasel skok vstupu - zalozni odhad nelze spocitat.');
    sys_odhad = [];
else
    Kss = dy / du;
    tau = t(i_tau) - t(i_skok);
    sys_odhad = tf(Kss, [tau 1]);

    fprintf('\n--- Odhad z prechodove charakteristiky ---\n');
    fprintf('skok vstupu   : %+.2f\n', du);
    fprintf('zmena vystupu : %+.2f\n', dy);
    fprintf('zesileni K    : %.4f\n', Kss);
    fprintf('casova konst. : %.1f s\n', tau);
    if t(end) - t(i_skok) < 4 * tau
        warning(['Zaznam je kratsi nez 4 casove konstanty (%.0f s). ' ...
                 'Zesileni bude podhodnocene - prodluz mereni.'], 4 * tau);
    end
end

%% 9) Co dal
fprintf('\nPripraveno:\n');
fprintf('  sysdata     matice [vstup vystup] pro okno System Identification\n');
if maIdent
    fprintf('  data        objekt iddata pro prikaz tfest\n');
end
if ~isempty(sys_odhad)
    fprintf('  sys_odhad   prenos odhadnuty z charakteristiky\n');
end

fprintf('\nKap. 11.1.2 - identifikace:\n');
if maIdent
    fprintf('  systemIdentification\n');
    fprintf('    Import data -> Time domain data\n');
    fprintf('    Input sysdata(:,1), Output sysdata(:,2), Starting time 0, Sample time %.3f\n', Ts);
    fprintf('    Estimate -> Transfer Function Models, Continuous-time\n');
    fprintf('    Estimation Options -> Initial condition: Zero, metoda IV\n');
    fprintf('    pocet polu a nul podle tvaru charakteristiky, pak Estimate\n');
    fprintf('    uspesnost overit pres Model output (Best fit)\n');
    fprintf('  nebo primo:  sys = tfest(data, 1, 0, NaN)\n');
else
    fprintf('  POZOR: System Identification Toolbox NENI nainstalovany,\n');
    fprintf('  takze systemIdentification ani tfest nefunguji. Bud ho doinstaluj\n');
    fprintf('  (Home -> Add-Ons -> Get Add-Ons), nebo pouzij sys_odhad vyse -\n');
    fprintf('  ten je spocitany primo z charakteristiky a toolbox nepotrebuje.\n');
end

fprintf('\nKap. 11.1.3 - navrh: smycka v Simulinku (model + PID Controller +\n');
fprintf('  Saturation 0..100), v PID bloku forma Ideal, pak Tune.\n');
fprintf('  Rychlejsi varianta:  C = pidtune(sys_odhad, ''PI'')\n');
