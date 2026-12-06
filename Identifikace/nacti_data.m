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

%% 3) Pojmenovani kanalu
%  Poradi odpovida poradi kanalu v grafu Scope, ze ktereho se exportovalo.
%  Uprav podle toho, co jsi skutecne exportoval.
if pocet_kanalu == 2
    nazvy = {'Zadana teplota [°C]', 'Skutecna teplota [°C]'};
elseif pocet_kanalu == 3
    nazvy = {'Zadana teplota [°C]', 'Skutecna teplota [°C]', 'Topny vykon [%]'};
else
    nazvy = arrayfun(@(k) sprintf('Kanal %d', k), 1:pocet_kanalu, ...
                     'UniformOutput', false);
end

%% 4) Kontrolni vykresleni
figure('Name', 'Namerena data', 'Color', 'w');
plot(t, y, 'LineWidth', 1.2);
grid on; xlabel('cas [s]'); ylabel('hodnota');
legend(nazvy, 'Location', 'best');
title('Zaznam z TwinCAT Scope');

%% 5) Priprava pro System Identification Toolbox
%  u = akcni velicina (vstup soustavy), y = regulovana velicina (vystup).
%
%  POZOR na to, co jsi vlastne menil:
%   - merenim v RUCNIM rezimu pri pevnem topnem vykonu dostanes odezvu
%     SAMOTNE SOUSTAVY (otevrena smycka) - z te se identifikuje spravne.
%     Pak je u = topny vykon [%], y = skutecna teplota.
%   - merenim se zapnutym PID merit UZAVRENOU SMYCKU; identifikace z ni
%     popisuje regulator i soustavu dohromady a pro navrh se nehodi.
%     Pak je u = zadana teplota, y = skutecna teplota.

if pocet_kanalu >= 3
    u = y(:, 3);        % topny vykon - otevrena smycka
    vstup = 'Topny vykon [%]';
else
    u = y(:, 1);        % zadana teplota - uzavrena smycka
    vstup = 'Zadana teplota [°C]';
    warning(['Mas jen 2 kanaly, takze identifikujes uzavrenou smycku. ' ...
             'Pro poradny model zmer odezvu v rucnim rezimu ' ...
             'a exportuj i kanal Topny vykon.']);
end
vystup = y(:, 2);       % skutecna teplota

data = iddata(vystup, u, Ts);
data.InputName  = vstup;
data.OutputName = 'Skutecna teplota [°C]';
data.TimeUnit   = 'seconds';

fprintf('\nPripraveno: promenna "data" (iddata).\n');
fprintf('Dalsi krok - kap. 11.1.2:  systemIdentification\n');
fprintf('  Import data -> Data object -> data\n');
fprintf('  Estimate -> Transfer Function Models (zkus 1 pol bez nuly,\n');
fprintf('  pak 2 poly; sleduj Best Fits v pravem dolnim rohu)\n');
fprintf('\nKap. 11.1.3 - navrh regulatoru:  pidTuner(sys, ''PI'')\n');
fprintf('  kde sys je model vyexportovany z identifikace do Workspace.\n');
