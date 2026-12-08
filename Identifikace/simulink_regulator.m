%% SIMULINK_REGULATOR  Navrh a overeni PI regulatoru ohrevu v Simulinku
%
%  Kapitola 11.1.3 skript MPC-AUP. Skript postavi model regulacni smycky
%  presne podle skript a odsimuluje ho:
%
%     zadana teplota -> PID Controller (forma Ideal, PI, Limit output,
%     anti-windup Clamping) -> Saturation 0..100 % -> identifikovana
%     soustava K*exp(-L*s)/(tau*s+1) -> skutecna teplota (zpetna vazba)
%
%  Model se uklada do regulace_ohrevu.slx (vytvori se znovu pri kazdem
%  spusteni). Ve stejnem modelu je pro srovnani i smycka s puvodnimi
%  parametry z Heater.TcPOU (Kp = 10, Tn = 20 s) - do zpravy patri
%  srovnani "pred a po".
%
%  Soustava je model z identifikace (nacti_data.m, POSTUP.md kap. 9):
%     K = 1,515 °C/%, tau = 90,4 s, L = 3,2 s, klidova teplota 24,7 °C
%  Pokud v workspace existuje sys_odhad z nacti_data.m, pouzije se ten.
%
%  Pozn. k ladeni: tlacitko Tune v bloku PID Controller vyzaduje Simulink
%  Control Design. Bez nej slouzi model k overeni navrhu (lambda/IMC,
%  viz nacti_data.m) se saturaci akcniho zasahu - co je cilem kap. 11.1.3.

clc; close all;
here = fileparts(mfilename('fullpath'));
if isempty(here), here = pwd; end

%% 1) Soustava
K   = 1.515;     % °C na % vykonu
tau = 90.4;      % s
L   = 3.2;       % s
T0  = 24.7;      % °C - klidova teplota pri nulovem vykonu
if evalin('base', 'exist(''sys_odhad'', ''var'')')
    s = evalin('base', 'sys_odhad');
    if ~isempty(s)
        [num, den] = tfdata(s, 'v');
        K   = num(end) / den(end);
        tau = den(1) / den(end);
        L   = s.IODelay;
        fprintf('Pouzit model sys_odhad z workspace.\n');
    end
end

%% 2) Parametry regulatoru
%  Forma Ideal: u = P * (1 + I/s) * e   ->   P = fKp, I = 1/tTn
%  (FB_CTRL_PID v TwinCATu pocita ve stejnem tvaru)
Kp_novy = 1.8;   Tn_novy = 90;    % Heater.TcPOU po identifikaci (lambda = tau/3)
Kp_stary = 10;   Tn_stary = 20;   % puvodni odhad od oka

Tset  = 70;      % °C - zadana teplota varky (BatchSequencer.ReqTemp)
t_sk  = 10;      % s  - cas skoku zadane hodnoty
t_end = 600;     % s  - delka simulace
umin  = 0;  umax = 100;           % omezeni akcniho zasahu [%]

%% 3) Stavba modelu
mdl = 'regulace_ohrevu';
if bdIsLoaded(mdl), close_system(mdl, 0); end
soubor = fullfile(here, [mdl '.slx']);
if isfile(soubor), delete(soubor); end
new_system(mdl);
set_param(mdl, 'StopTime', num2str(t_end), 'Solver', 'ode45', ...
          'MaxStep', '0.1');

add_block('simulink/Sources/Step', [mdl '/Zadana teplota'], ...
    'Time', num2str(t_sk), 'Before', num2str(T0), 'After', num2str(Tset), ...
    'Position', [30 150 70 190]);

smycka(mdl, 'novy', Kp_novy, Tn_novy, 100, K, tau, L, T0, umin, umax);
smycka(mdl, 'stary', Kp_stary, Tn_stary, 330, K, tau, L, T0, umin, umax);

add_line(mdl, 'Zadana teplota/1', 'Sum_novy/1', 'autorouting', 'on');
add_line(mdl, 'Zadana teplota/1', 'Sum_stary/1', 'autorouting', 'on');

add_block('simulink/Sinks/To Workspace', [mdl '/w'], ...
    'VariableName', 'w_sim', 'SaveFormat', 'Timeseries', ...
    'Position', [130 40 200 70]);
add_line(mdl, 'Zadana teplota/1', 'w/1', 'autorouting', 'on');

save_system(mdl, soubor);
fprintf('Model ulozen: %s\n', soubor);

%% 4) Simulace
out = sim(mdl);
w  = out.get('w_sim');
yN = out.get('y_novy');  uN = out.get('u_novy');
yS = out.get('y_stary'); uS = out.get('u_stary');

%% 5) Vyhodnoceni
fprintf('\n--- Odezva na skok zadane teploty %.1f -> %.1f °C ---\n', T0, Tset);
fprintf('%-28s %8s %8s %10s %12s %10s\n', 'parametry', 'Kp', 'Tn [s]', ...
        'prekmit', 'ustaleni', 'max u');
vyhodnot('novy (identifikace)', Kp_novy, Tn_novy, yN, uN, T0, Tset, t_sk);
vyhodnot('puvodni (odhad)',     Kp_stary, Tn_stary, yS, uS, T0, Tset, t_sk);

%% 5b) Robustnost: bezpecnost v zesileni a prenos sumu cidla na vykon
%  Rychlost neni jedine kriterium. Bezpecnost v zesileni (GM) rika, kolikrat
%  se muze zesileni soustavy zvetsit, nez smycka zacne kmitat (model neni
%  presny, pri jine hladine se zmeni K i tau). Sum cidla (0,296 °C) se pres
%  Kp prenasi primo na topny vykon.
G  = tf(K, [tau 1], 'IODelay', L);
wc = fzero(@(w) -atan(w*tau) - w*L + pi, 0.5);
fprintf('\nKriticke zesileni soustavy Ku = %.1f (perioda kmitu %.1f s)\n', ...
        sqrt(1 + (wc*tau)^2) / K, 2*pi/wc);
fprintf('%-28s %8s %14s\n', 'parametry', 'GM', 'sum -> vykon');
for r = {{'novy (identifikace)', Kp_novy, Tn_novy}, {'puvodni (odhad)', Kp_stary, Tn_stary}}
    c = r{1};
    gm = margin(pid(c{2}, c{2}/c{3}) * G);
    fprintf('%-28s %8.1f %12.1f %%\n', c{1}, gm, c{2} * 0.296);
end
fprintf(['\nPozn.: pri velkem skoku zadane hodnoty je akcni zasah v saturaci,\n' ...
         'proto vetsi Kp s Tn = tau odezvu neurychli - rozhoduje integracni slozka.\n' ...
         'Volbu parametru potvrdi az overovaci mereni na simulatoru (POSTUP.md kap. 8).\n']);

%% 6) Graf pro technickou zpravu
f = figure('Name', 'Overeni regulatoru v Simulinku', 'Color', 'w', ...
           'Position', [100 100 900 650]);
cS = [0.85 0.33 0.10];   % puvodni - stejna barva v obou grafech
cN = [0.00 0.45 0.74];   % novy
subplot(2, 1, 1);
plot(w.Time, w.Data, 'k--', 'LineWidth', 1); hold on;
plot(yS.Time, yS.Data, 'Color', cS, 'LineWidth', 1.3);
plot(yN.Time, yN.Data, 'Color', cN, 'LineWidth', 1.8);
yline(Tset + 1, ':', 'Color', [.5 .5 .5]); yline(Tset - 1, ':', 'Color', [.5 .5 .5]);
grid on; ylabel('teplota [°C]');
legend({'zadana', sprintf('puvodni Kp=%g, Tn=%g s', Kp_stary, Tn_stary), ...
        sprintf('novy Kp=%g, Tn=%g s', Kp_novy, Tn_novy), '\pm1 °C'}, ...
        'Location', 'southeast');
title(sprintf('Regulace ohrevu: G(s) = %.3f e^{-%.1fs} / (%.1fs + 1)', K, L, tau));
subplot(2, 1, 2);
plot(uS.Time, uS.Data, 'Color', cS, 'LineWidth', 1.3); hold on;
plot(uN.Time, uN.Data, 'Color', cN, 'LineWidth', 1.8);
grid on; xlabel('cas [s]'); ylabel('topny vykon [%]'); ylim([-5 105]);
legend({'puvodni', 'novy'}, 'Location', 'northeast');
title('Akcni zasah (omezeny na 0..100 %)');
obrazek = fullfile(here, 'simulink_overeni.png');
exportgraphics(f, obrazek, 'Resolution', 150);
fprintf('\nGraf ulozen: %s\n', obrazek);
fprintf('Model otevres prikazem:  open_system(''%s'')\n', soubor);

%% --- pomocne funkce -----------------------------------------------------
function smycka(mdl, tag, Kp, Tn, y0, K, tau, L, T0, umin, umax)
%SMYCKA  Jedna regulacni smycka: Sum -> PID -> Saturation -> soustava.
b = @(n) [mdl '/' n '_' tag];
p = @(x, y, w, h) [x y x+w y+h];

add_block('simulink/Math Operations/Sum', b('Sum'), ...
    'Inputs', '|+-', 'IconShape', 'round', 'Position', p(120, y0+45, 25, 25));

add_block('simulink/Continuous/PID Controller', b('PID'), ...
    'Controller', 'PI', 'Form', 'Ideal', ...
    'P', num2str(Kp), 'I', num2str(1/Tn, 10), ...
    'LimitOutput', 'on', ...
    'UpperSaturationLimit', num2str(umax), ...
    'LowerSaturationLimit', num2str(umin), ...
    'AntiWindupMode', 'clamping', ...
    'Position', p(190, y0+35, 80, 45));

add_block('simulink/Discontinuities/Saturation', b('Saturation'), ...
    'UpperLimit', num2str(umax), 'LowerLimit', num2str(umin), ...
    'Position', p(310, y0+40, 40, 35));

add_block('simulink/Continuous/Transfer Fcn', b('Soustava'), ...
    'Numerator', sprintf('[%g]', K), 'Denominator', sprintf('[%g 1]', tau), ...
    'Position', p(390, y0+37, 90, 40));

add_block('simulink/Continuous/Transport Delay', b('Zpozdeni'), ...
    'DelayTime', num2str(L), 'Position', p(510, y0+40, 50, 35));

add_block('simulink/Sources/Constant', b('T0'), ...
    'Value', num2str(T0), 'Position', p(520, y0+100, 40, 25));
add_block('simulink/Math Operations/Sum', b('SumT0'), ...
    'Inputs', '++', 'IconShape', 'round', 'Position', p(600, y0+45, 25, 25));

add_block('simulink/Sinks/Scope', b('Scope'), 'Position', p(700, y0+40, 35, 35));
add_block('simulink/Sinks/To Workspace', b('y'), ...
    'VariableName', ['y_' tag], 'SaveFormat', 'Timeseries', ...
    'Position', p(700, y0+100, 70, 30));
add_block('simulink/Sinks/To Workspace', b('u'), ...
    'VariableName', ['u_' tag], 'SaveFormat', 'Timeseries', ...
    'Position', p(360, y0+110, 70, 30));

n = @(x) [x '_' tag];
add_line(mdl, [n('Sum') '/1'],        [n('PID') '/1'],        'autorouting', 'on');
add_line(mdl, [n('PID') '/1'],        [n('Saturation') '/1'], 'autorouting', 'on');
add_line(mdl, [n('Saturation') '/1'], [n('Soustava') '/1'],   'autorouting', 'on');
add_line(mdl, [n('Saturation') '/1'], [n('u') '/1'],          'autorouting', 'on');
add_line(mdl, [n('Soustava') '/1'],   [n('Zpozdeni') '/1'],   'autorouting', 'on');
add_line(mdl, [n('Zpozdeni') '/1'],   [n('SumT0') '/1'],      'autorouting', 'on');
add_line(mdl, [n('T0') '/1'],         [n('SumT0') '/2'],      'autorouting', 'on');
add_line(mdl, [n('SumT0') '/1'],      [n('Scope') '/1'],      'autorouting', 'on');
add_line(mdl, [n('SumT0') '/1'],      [n('y') '/1'],          'autorouting', 'on');
add_line(mdl, [n('SumT0') '/1'],      [n('Sum') '/2'],        'autorouting', 'on');
end

function vyhodnot(nazev, Kp, Tn, y, u, T0, Tset, t_sk)
%VYHODNOT  Prekmit a doba ustaleni do pasma +-1 °C (podminka faze Heating).
t = y.Time; v = y.Data(:);
dy = Tset - T0;
prekmit = max(0, (max(v) - Tset) / dy * 100);
mimo = find(abs(v - Tset) > 1, 1, 'last');
if isempty(mimo) || mimo == numel(v)
    ust = NaN;
else
    ust = t(mimo + 1) - t_sk;
end
fprintf('%-28s %8.2f %8.0f %8.1f %% %10.0f s %8.0f %%\n', ...
        nazev, Kp, Tn, prekmit, ust, max(u.Data));
end
