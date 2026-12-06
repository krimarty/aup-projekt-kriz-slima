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
%  Pozn.: volba "Cull Timestamp" ze skript se v novejsim pruvodci jmenuje
%  jinak - odpovida ji skupina Timelines nastavena na All.
%
%  Takovy soubor ma pro KAZDY kanal dva sloupce - casovou znacku a hodnotu:
%     0;1.61393225;0;1;0;1
%     100;1.59526908;100;1;100;1
%     \__ kanal 1 __/ \_ k2 _/ \_ k3 _/
%
%  Format casu resi sekce 2 - zvlada obe varianty, ktere Scope zapisuje.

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
%
%  Scope umi zapsat cas dvema zpusoby podle volby Full Timestamp
%  v pruvodci exportem:
%     zapnuta  - absolutni LDAP/FILETIME, pocet 100ns intervalu od r. 1601
%                (133758861805030000; takhle to maji skripta)
%     vypnuta  - relativni cas od zacatku zaznamu v milisekundach
%                (0, 100, 200, 300 ...)
%  Rozlisi se podle velikosti cisla - FILETIME je radove 10^17.
ts = M(:, 1);
if max(ts) > 1e15
    t = (ts - ts(1)) * 1e-7;
    format_casu = 'absolutni FILETIME (100 ns)';
else
    t = (ts - ts(1)) * 1e-3;
    format_casu = 'relativni cas v ms';
end
y = M(:, 2:2:end);                     % hodnoty vsech kanalu

Ts = median(diff(t));
fprintf('Format casu: %s\n', format_casu);
fprintf('Vzorkovaci perioda: %.3f s   delka zaznamu: %.1f s (%.1f min)\n', ...
        Ts, t(end), t(end) / 60);
if Ts <= 0 || Ts > 60
    warning(['Vzorkovaci perioda %.4g s vypada nesmyslne. Zkontroluj, ' ...
             'jestli prvni sloupec CSV opravdu obsahuje cas.'], Ts);
end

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

%% 8) Model soustavy z prechodove charakteristiky
%  Klasicke pravidlo "63,2 %" predpoklada, ze se vystup behem zaznamu USTALI.
%  Kdyz se mereni zastavi driv - treba proto, ze teplota mirila na 95 °C,
%  kde v Heater.TcPOU sepne ThresholdTimer - podhodnoti pravidlo zesileni
%  i casovou konstantu o desitky procent.
%
%  Proto se tu cela odezva proklada modelem
%
%        G(s) = K * exp(-L*s) / (tau*s + 1)
%
%  metodou nejmensich ctvercu. Prolozeni funguje i na nedomerene odezve,
%  protoze ustalenou hodnotu dopocita z tvaru krivky. Pravidlo 63,2 % se
%  vypise uz jen jako kontrola.
%
%  Dopravni zpozdeni L je v modelu proto, ze skutecna odezva se na zacatku
%  rozjizdi pomaleji nez cisty prvni rad - teplo musi projit do vody a k
%  cidlu. Kdyz L vyjde skoro nulove, soustava zadne nema.

maCST = ~isempty(ver('control'));
nkon  = max(1, round(0.02 * numel(u)));
du    = mean(u(end-nkon+1:end)) - mean(u(1:nkon));
[~, i_skok] = max(abs(diff(u)));

sys_odhad = [];
if abs(du) < eps || i_skok >= numel(u) - 10
    warning(['Ve zaznamu neni pouzitelny skok vstupu - model nelze odhadnout. ' ...
             'Zmer odezvu v rucnim rezimu: nech soustavu chvili v klidu, ' ...
             'pak skokem nastav topny vykon.']);
else
    tk     = t(i_skok:end) - t(i_skok);              % cas od skoku
    y_pred = mean(vystup(1:max(1, i_skok - 1)));     % klidova hodnota pred skokem
    yn     = (vystup(i_skok:end) - y_pred) / du;     % odezva na jednotkovy skok

    % Pro pevne tau a L je model linearni v zesileni, takze se zesileni
    % dopocita vzorcem a hleda se jen dvojice [tau L]: hrube po sekundach,
    % pak jemne kolem nalezeneho L.
    L_nej = 0; tau_nej = tk(end) / 3;
    for faze = 1:2
        if faze == 1
            Lm = 0 : max(Ts, 1) : min(30, 0.25 * tk(end));
        else
            Lm = max(0, L_nej - max(Ts, 1)) : Ts : (L_nej + max(Ts, 1));
        end
        nej = Inf;
        for L = Lm
            [tau_z, e] = hledej_tau(tk, yn, L);
            if e < nej
                nej = e; L_nej = L; tau_nej = tau_z;
            end
        end
    end
    tau = tau_nej;
    L   = L_nej;
    [~, Kss] = chyba(tk, yn, tau, L);

    % kvalita prolozeni se posuzuje proti sumu mereni pred skokem
    s = zeros(size(tk));
    m = tk >= L;
    s(m) = 1 - exp(-(tk(m) - L) / tau);
    rez  = std((yn - Kss * s) * du);
    sumv = std(vystup(1:max(2, i_skok - 1)));

    % kontrolni vypocet starym pravidlem
    dy_mer = mean(vystup(end-nkon+1:end)) - mean(vystup(1:nkon));
    i_63 = find(sign(dy_mer) * (vystup - y_pred) >= ...
                sign(dy_mer) * 0.632 * dy_mer, 1, 'first');

    fprintf('\n--- Model soustavy ---\n');
    fprintf('skok vstupu          : %+.1f   (v case %.1f s)\n', du, t(i_skok));
    fprintf('zesileni K           : %.4f\n', Kss);
    fprintf('casova konstanta tau : %.1f s\n', tau);
    fprintf('dopravni zpozdeni L  : %.1f s\n', L);
    fprintf('odchylka prolozeni   : %.3f   (sum mereni pred skokem %.3f)\n', rez, sumv);
    fprintf('zaznam pokryva %.2f casove konstanty, vystup dosahl %.0f %% konecne zmeny\n', ...
            tk(end) / tau, 100 * (vystup(end) - y_pred) / (Kss * du));
    if ~isempty(i_63)
        fprintf('kontrola pravidlem 63,2 %%: K = %.4f, tau = %.1f s', ...
                dy_mer / du, t(i_63) - t(i_skok));
        if tk(end) < 4 * tau
            fprintf('   <-- podhodnoceno, zaznam neni ustaleny\n');
        else
            fprintf('\n');
        end
    end
    if rez > 3 * sumv
        warning(['Model se od dat lisi vic nez trojnasobek sumu mereni. ' ...
                 'Soustava nejspis neni prvniho radu - podivej se na graf rezidui.']);
    end

    if maCST
        if L > Ts
            sys_odhad = tf(Kss, [tau 1], 'IODelay', L);
        else
            sys_odhad = tf(Kss, [tau 1]);
        end
    end

    figure('Name', 'Prolozeni modelem', 'Color', 'w');
    subplot(2, 1, 1);
    plot(tk, yn * du + y_pred + y0, 'LineWidth', 1.2); hold on;
    plot(tk, Kss * s * du + y_pred + y0, 'LineWidth', 1.5);
    grid on; ylabel('teplota [°C]');
    legend({'mereni', 'model'}, 'Location', 'best');
    title(sprintf('G(s) = %.3f e^{-%.1f s} / (%.1f s + 1)', Kss, L, tau));
    subplot(2, 1, 2);
    plot(tk, (yn - Kss * s) * du, 'LineWidth', 1);
    grid on; xlabel('cas od skoku [s]'); ylabel('rezidua [°C]');
end

%% 9) Pracovni bod
%  Zesileni K rika, o kolik °C stoupne ustalena teplota na kazde procento
%  topneho vykonu. Z toho se spocita, kolik vykonu je potreba na danou
%  teplotu - a jestli se pri nem soustava vejde pod hlidani 95 °C
%  (ThresholdTimer v Heater.TcPOU).
if ~isempty(sys_odhad) || exist('Kss', 'var')
    fprintf('\n--- Pracovni bod ---\n');
    fprintf('klidova teplota pri nulovem vykonu : %.1f °C\n', y0);
    for cil = [50 60 70 80]
        fprintf('  ustalenych %d °C potrebuje vykon %.0f %%\n', cil, (cil - y0) / Kss);
    end
    fprintf('pri trvalych 100 %% by se teplota ustalila na %.0f °C\n', y0 + 100 * Kss);
end

%% 10) Navrh PI regulatoru
%  FB_CTRL_PID pocita ve tvaru
%        u = Kp * ( e + 1/Tn * integral(e) + Tv * de/dt )
%  zatimco MATLAB vraci paralelni tvar Kp + Ki/s + Kd*s. Prepocet:
%        Tn = Kp / Ki        Tv = Kd / Kp
%
%  Lambda (IMC) ladeni pro PI na model K*exp(-L*s)/(tau*s+1):
%        Kp = tau / (K * (lambda + L))        Tn = tau
%  lambda je pozadovana casova konstanta uzavrene smycky; cim mensi, tim
%  rychlejsi a kmitavejsi odezva. Bezpecna volba je tau/2 az tau/3.
%
%  D slozka zustava vypnuta (Tv = 0) - cidlo teploty je zasumene a derivace
%  by sum pustila primo na akcni velicinu.
if exist('Kss', 'var') && Kss ~= 0
    fprintf('\n--- Navrh PI, parametry primo pro FB_CTRL_PID ---\n');
    fprintf('%10s %8s %8s %6s %10s %11s\n', ...
            'lambda [s]', 'Kp', 'Tn [s]', 'Tv [s]', 'prekmit', 'ustaleni');
    for del = [1.5 2 3]
        lam  = tau / del;
        Kp_l = tau / (Kss * (lam + L));
        if maCST && ~isempty(sys_odhad)
            si = stepinfo(feedback(pid(Kp_l, Kp_l / tau) * sys_odhad, 1));
            fprintf('%10.0f %8.2f %8.0f %6d %8.0f %% %9.0f s\n', ...
                    lam, Kp_l, round(tau), 0, si.Overshoot, si.SettlingTime);
        else
            fprintf('%10.0f %8.2f %8.0f %6d\n', lam, Kp_l, round(tau), 0);
        end
    end

    if maCST && ~isempty(sys_odhad)
        C = pidtune(sys_odhad, 'PI');
        fprintf('pidtune(sys_odhad, ''PI''):  Kp = %.2f   Tn = %.0f s\n', ...
                C.Kp, C.Kp / C.Ki);
        Tcl = feedback(C * sys_odhad, 1);
        inf_ = stepinfo(Tcl);
        fprintf('  uzavrena smycka: prekmit %.0f %%, doba ustaleni %.0f s\n', ...
                inf_.Overshoot, inf_.SettlingTime);
        figure('Name', 'Odezva uzavrene smycky', 'Color', 'w');
        step(Tcl, 0 : Ts : 8 * tau); grid on;
        title('Odezva navrzene smycky na skok zadane teploty');
    end

    fprintf('\nZ tabulky vybrany radek lambda = tau/3 vypada v Heater.TcPOU takto:\n');
    lam = tau / 3;
    fprintf('   pidParameters.fKp := %.1f;\n', tau / (Kss * (lam + L)));
    fprintf('   pidParameters.tTn := T#%dS;\n', round(tau));
    fprintf('   pidParameters.tTv := T#0S;\n');
end

%% 11) Co dal
fprintf('\nPripraveno:\n');
fprintf('  sysdata     matice [vstup vystup] pro okno System Identification\n');
if maIdent
    fprintf('  data        objekt iddata pro prikaz tfest\n');
end
if ~isempty(sys_odhad)
    fprintf('  sys_odhad   prenos soustavy\n');
end

fprintf('\nKap. 11.1.2 - identifikace pres GUI:\n');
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
    fprintf('  POZOR: System Identification Toolbox NENI nainstalovany, takze\n');
    fprintf('  systemIdentification ani tfest nefunguji. Bud ho doinstaluj\n');
    fprintf('  (Home -> Add-Ons -> Get Add-Ons), nebo pouzij model ze sekce 8 -\n');
    fprintf('  ten je spocitany primo z charakteristiky a toolbox nepotrebuje.\n');
end

fprintf('\nKap. 11.1.3 - overeni navrhu: smycka v Simulinku\n');
fprintf('  (model + PID Controller ve forme Ideal + Saturation 0..100).\n');

%% --- pomocne funkce -----------------------------------------------------
function [tau, e] = hledej_tau(tk, yn, L)
%HLEDEJ_TAU  Zlatym rezem najde casovou konstantu s nejmensi chybou prolozeni.
lo = 1e-2;
hi = 20 * tk(end);
for k = 1:60
    m1 = lo + (hi - lo) / 3;
    m2 = hi - (hi - lo) / 3;
    if chyba(tk, yn, m1, L) < chyba(tk, yn, m2, L)
        hi = m2;
    else
        lo = m1;
    end
end
tau = (lo + hi) / 2;
e   = chyba(tk, yn, tau, L);
end

function [e, g] = chyba(tk, yn, tau, L)
%CHYBA  Zbytkova chyba prolozeni pro dane tau a L. Zesileni g se pri pevnem
%       tvaru odezvy dopocita vzorcem, nemusi se hledat.
s = zeros(size(tk));
m = tk >= L;
s(m) = 1 - exp(-(tk(m) - L) / tau);
d = s' * s;
if d < eps
    g = 0;
else
    g = (s' * yn) / d;
end
e = norm(yn - g * s);
end
