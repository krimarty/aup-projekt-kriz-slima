%% NAVRH_REGULATORU  Navrh PI regulatoru ohrevu a obrazky do dokumentace
%
%  Kapitola 11.1.3 skript MPC-AUP, postup nastroje PID Tuner:
%    1. soustava se linearizuje primo ze Simulink modelu (Simulink Control
%       Design, stejne jako to dela tlacitko Tune v bloku PID Controller)
%    2. pidtune hleda PI regulator pro zvolenou rychlost odezvy (posuvnik
%       Response time = sirka pasma) a tlumeni (Transient Behavior = fazova
%       bezpecnost) - prochazi se cela mrizka moznosti
%    3. kazdy navrh se odsimuluje vcetne omezeni akcniho zasahu 0..100 %
%       a anti-windupu na skoku 24,7 -> 70 °C (varka v BatchSequencer)
%    4. vybere se nejrychlejsi navrh bez prekmitu s dostatecnou rezervou
%    5. vybrany navrh se overi v Simulinku proti puvodnim parametrum
%
%  Vystup: obrazky v podslozce obrazky/ a tabulka v Command Window.
%  Potrebuje: Control System Toolbox, Simulink, Simulink Control Design.

%% 1) Identifikace - graf prolozeni namerenych dat (nacti_data.m)
%  nacti_data.m zacina prikazem clear, proto bezi jako prvni
run(fullfile(fileparts(mfilename('fullpath')), 'nacti_data.m'));   % Kss, tau, L, y0
here = fileparts(mfilename('fullpath'));
if isempty(here), here = pwd; end
obr = fullfile(here, 'obrazky');
if ~isfolder(obr), mkdir(obr); end
ulozit = @(f, n) exportgraphics(f, fullfile(obr, n), 'Resolution', 150);

T0 = 24.7; Tset = 70; t_sk = 10; t_end = 600;
sum_cidla = 0.296;                       % °C, smerodatna odchylka cidla

f = findobj('Type', 'figure', 'Name', 'Prolozeni modelem');
if ~isempty(f)
    ulozit(f(1), 'obr1_identifikace.png');
end
K = Kss;                                 %#ok<NODEF> z nacti_data.m
close all;
fprintf('\nModel soustavy: K = %.3f °C/%%, tau = %.1f s, L = %.1f s\n', K, tau, L);

%% 2) Simulink model a linearizace soustavy (Simulink Control Design)
mdl = 'regulace_ohrevu';
if ~isfile(fullfile(here, [mdl '.slx']))
    run(fullfile(here, 'simulink_regulator.m'));
    close all;
end
load_system(fullfile(here, [mdl '.slx']));
print(['-s' mdl], '-dpng', '-r150', fullfile(obr, 'obr2_model_simulink.png'));

io(1) = linio([mdl '/Saturation_novy'], 1, 'input');
io(2) = linio([mdl '/SumT0_novy'], 1, 'openoutput');
% UseExactDelayModel: bez nej se blok Transport Delay linearizuje jako 1
% a navrh by o dopravnim zpozdeni nevedel (vysel by prilis agresivni)
G = linearize(mdl, io, linearizeOptions('UseExactDelayModel', 'on'));
fprintf('Linearizovana soustava ze Simulinku: zesileni %.3f, zpozdeni %.1f s\n', ...
        dcgain(G), max([G.InputDelay; G.OutputDelay; G.InternalDelay(:)]));

%% 3) Mrizka navrhu PID Tuneru (Response time x Transient Behavior)
wcs = logspace(log10(0.005), log10(0.15), 25);   % rad/s
pms = [60 65 70 75 80];                          % stupne
R = [];
for pm = pms
    for wc = wcs
        C = pidtune(G, 'PI', wc, pidtuneOptions('PhaseMargin', pm));
        if C.Kp <= 0 || C.Ki <= 0, continue; end   % pidtune pro dane zadani nenasel PI
        Kp = C.Kp; Tn = C.Kp / C.Ki;
        [~, y, u] = simuluj(Kp, Tn, K, tau, L, T0, Tset, t_sk, t_end);
        [prek, ust] = vyhodnot(y, T0, Tset, t_sk);
        gm = margin(C * G);
        R = [R; wc pm Kp Tn prek ust gm max(u) Kp * sum_cidla]; %#ok<AGROW>
    end
end
% kriteria pro skok 24,7 -> 70 °C: bez prekmitu z pasma (+-1 °C je
% podminka faze Heating), rezerva v zesileni aspon 4 (model plati pro
% jednu hladinu), sum na vykonu pod 2 %
ok = R(:,5) * (Tset - T0) / 100 < 1 & R(:,7) >= 4 & isfinite(R(:,7)) & ...
     R(:,9) < 2 & isfinite(R(:,6));
Rok = R(ok, :);
[~, i] = min(Rok(:,6));
vyber = Rok(i, :);                       % nejlepsi navrh samotneho PID Tuneru

fprintf('\n--- PID Tuner: nejlepsi navrh pro kazdou fazovou bezpecnost (skok na 70 °C) ---\n');
fprintf('%8s %4s %6s %6s %8s %9s %6s %6s %7s\n', 'wc', 'PM', 'Kp', 'Tn', ...
        'prekmit', 'ustaleni', 'GM', 'max u', 'sum->u');
for pm = pms
    r = Rok(Rok(:,2) == pm, :);
    if isempty(r), continue; end
    [~, j] = min(r(:,6));
    fprintf('%8.4f %4d %6.2f %6.0f %7.1f%% %8.0f s %6.1f %5.0f%% %6.1f%%\n', r(j, :));
end

%% 3b) Doladeni: odolnost vuci ruznym situacim v provozu
%  PID Tuner ladi na jeden skok. Regulator ale musi zvladnout studeny start
%  na ruzne teploty i zmenu zadane hodnoty za provozu - a pri kazde situaci
%  je saturace akcniho zasahu jinak dlouha. Kandidati (navrhy PID Tuneru
%  a jemna mrizka kolem nich, jako rucni posun posuvniku) se proto
%  overi na trech situacich a vybere se nejrychlejsi, ktery v zadne
%  nepreleze o vic nez 0,7 °C (zbytek do 1 °C je rezerva na sum cidla).
situace = [T0 70; T0 60; 60 70];         % [vychozi teplota, zadana]
kand = [R(:,3) R(:,4)];
[KK, TT] = meshgrid(1.5:0.25:6, 20:5:90);
kand = [kand; KK(:) TT(:); 1.8 90];      % + soucasne parametry pro srovnani
S = [];
for k = 1:size(kand, 1)
    Kp = kand(k,1); Tn = kand(k,2);
    pk = zeros(1, 3); ts = zeros(1, 3);
    for j = 1:3
        [tt, yy] = simuluj(Kp, Tn, K, tau, L, T0, situace(j,2), t_sk, t_end, situace(j,1));
        pk(j) = max(0, max(yy) - situace(j,2));
        m = find(abs(yy - situace(j,2)) > 1, 1, 'last');
        if isempty(m) || m == numel(yy), ts(j) = Inf; else, ts(j) = tt(m+1) - t_sk; end
    end
    gm = margin(pid(Kp, Kp/Tn) * G);
    S = [S; Kp Tn pk ts gm Kp * sum_cidla]; %#ok<AGROW>
end
ok = max(S(:,3:5), [], 2) <= 0.7 & S(:,9) >= 4 & isfinite(S(:,9)) & S(:,10) < 2 & ...
     all(isfinite(S(:,6:8)), 2);
Sok = S(ok, :);
[~, i] = min(max(Sok(:,6:8), [], 2));
Kp_n = round(Sok(i,1), 2); Tn_n = round(Sok(i,2));
fprintf('\n--- Overeni na trech situacich (prekmit [°C] / doba do pasma +-1 °C [s]) ---\n');
fprintf('%-26s %14s %14s %14s %6s\n', '', '24,7 -> 70', '24,7 -> 60', '60 -> 70', 'GM');
radek = @(n, r) fprintf('%-26s %6.2f / %4.0f  %6.2f / %4.0f  %6.2f / %4.0f %6.1f\n', ...
                        n, r(3), r(6), r(4), r(7), r(5), r(8), r(9));
radek(sprintf('PID Tuner Kp=%.2f Tn=%.0f', vyber(3), vyber(4)), ...
      S(abs(S(:,1)-vyber(3)) < 1e-9 & abs(S(:,2)-vyber(4)) < 1e-9, :));
radek(sprintf('VYBRANO Kp=%.2f Tn=%d', Kp_n, Tn_n), Sok(i,:));
radek('soucasny Kp=1.80 Tn=90', S(abs(S(:,1)-1.8) < 1e-9 & S(:,2) == 90, :));
fprintf('\nVYBRANO: Kp = %.2f, Tn = %d s\n', Kp_n, Tn_n);

%% 4) Obrazek: vliv posuvniku Response time (pri vybrane fazove bezpecnosti)
f = figure('Color', 'w', 'Position', [100 100 900 420]);
cmap = parula(6); k = 0; leg = {};
for wc = vyber(1) * [0.25 0.5 1 2 4]
    k = k + 1;
    C = pidtune(G, 'PI', wc, pidtuneOptions('PhaseMargin', vyber(2)));
    [t, y] = simuluj(C.Kp, C.Kp / C.Ki, K, tau, L, T0, Tset, t_sk, t_end);
    plot(t, y, 'Color', cmap(k, :), 'LineWidth', 1.2 + (abs(wc - vyber(1)) < 1e-9)); hold on;
    leg{end+1} = sprintf('\\omega_c = %.3f rad/s: Kp = %.2f, Tn = %.0f s', ...
                         wc, C.Kp, C.Kp / C.Ki); %#ok<SAGROW>
end
yline(Tset + 1, ':'); yline(Tset - 1, ':');
grid on; xlabel('cas [s]'); ylabel('teplota [°C]'); xlim([0 400]);
legend(leg, 'Location', 'southeast');
title(sprintf('PID Tuner: rychlost odezvy (fazova bezpecnost %d°), se saturaci 0..100 %%', vyber(2)));
ulozit(f, 'obr3_ladeni_rychlost.png');

%% 5) Obrazek: frekvencni charakteristika otevrene smycky s rezervami
f = figure('Color', 'w', 'Position', [100 100 800 600]);
margin(pid(Kp_n, Kp_n / Tn_n) * G, {1e-3, 1}); grid on;   % nad 1 rad/s jen zpozdeni tahne fazi dolu
title(sprintf('Otevrena smycka, PI Kp = %.2f, Tn = %d s', Kp_n, Tn_n));
ulozit(f, 'obr4_bode_rezervy.png');

%% 6) Overeni v Simulinku: vybrany vs. soucasny (lambda) vs. puvodni
sady = {sprintf('navrh Kp=%.2f Tn=%d s', Kp_n, Tn_n), Kp_n, Tn_n; ...
        'soucasny Kp=1.8 Tn=90 s', 1.8, 90; ...
        'puvodni Kp=10 Tn=20 s', 10, 20};
f = figure('Color', 'w', 'Position', [100 100 900 650]);
barvy = [0.00 0.45 0.74; 0.47 0.67 0.19; 0.85 0.33 0.10];
fprintf('\n--- Overeni v Simulinku (saturace 0..100 %%, anti-windup clamping) ---\n');
fprintf('%-34s %8s %9s %7s %7s\n', '', 'prekmit', 'ustaleni', 'max u', 'GM');
for k = 1:size(sady, 1)
    set_param([mdl '/PID_novy'], 'P', num2str(sady{k,2}, 8), 'I', num2str(1/sady{k,3}, 10));
    out = sim(mdl);
    y = out.get('y_novy'); u = out.get('u_novy');
    [prek, ust] = vyhodnot(y.Data(:), T0, Tset, t_sk, y.Time);
    gm = margin(pid(sady{k,2}, sady{k,2}/sady{k,3}) * G);
    fprintf('%-34s %7.1f%% %8.0f s %6.0f%% %7.1f\n', sady{k,1}, prek, ust, max(u.Data), gm);
    subplot(2, 1, 1); plot(y.Time, y.Data, 'Color', barvy(k,:), 'LineWidth', 1.5); hold on;
    subplot(2, 1, 2); plot(u.Time, u.Data, 'Color', barvy(k,:), 'LineWidth', 1.5); hold on;
end
subplot(2, 1, 1); yline(Tset + 1, ':'); yline(Tset - 1, ':');
grid on; ylabel('teplota [°C]'); xlim([0 400]); legend(sady(:,1), 'Location', 'southeast');
title('Overeni v Simulinku: skok zadane teploty 24,7 -> 70 °C');
subplot(2, 1, 2); grid on; xlabel('cas [s]'); ylabel('topny vykon [%]'); xlim([0 400]); ylim([-5 105]);
ulozit(f, 'obr5_overeni_simulink.png');

% model zustane ulozeny s vybranym navrhem
set_param([mdl '/PID_novy'], 'P', num2str(Kp_n, 8), 'I', num2str(1/Tn_n, 10));
save_system(mdl); close_system(mdl, 0);

fprintf('\nDo Heater.TcPOU:\n   pidParameters.fKp := %.2f;\n   pidParameters.tTn := T#%dS;\n', Kp_n, Tn_n);
fprintf('Obrazky: %s\n', obr);

%% --- pomocne funkce -----------------------------------------------------
function [t, y, u] = simuluj(Kp, Tn, K, tau, L, T0, Tset, t_sk, t_end, w0)
%SIMULUJ  Smycka PI (forma Ideal, clamping) + saturace + soustava 1. radu se zpozdenim.
%  Skok zadane hodnoty z w0 na Tset v case t_sk; smycka zacina v ustalenem
%  stavu na w0 (vychozi w0 = T0 je studeny start bez topeni).
if nargin < 10, w0 = T0; end
dt = 0.05; t = (0:dt:t_end)'; n = numel(t);
nd = round(L / dt);
u0 = (w0 - T0) / K;                      % ustaleny vykon na vychozi teplote
ubuf = u0 * ones(nd + 1, 1);
x = w0 - T0; I = u0 / Kp * Tn; y = w0 * ones(n, 1); u = zeros(n, 1);
for k = 1:n - 1
    w = w0 + (Tset - w0) * (t(k) >= t_sk);
    e = w - y(k);
    v = Kp * (e + I / Tn);
    uk = min(max(v, 0), 100);
    if ~((v > 100 && e > 0) || (v < 0 && e < 0))   % clamping: integrator stoji v saturaci
        I = I + e * dt;
    end
    u(k) = uk;
    ubuf = [uk; ubuf(1:end-1)];
    x = x + dt / tau * (K * ubuf(end) - x);
    y(k + 1) = T0 + x;
end
u(n) = u(n - 1);
end

function [prek, ust] = vyhodnot(y, T0, Tset, t_sk, t)
%VYHODNOT  Prekmit [% skoku] a doba ustaleni do pasma +-1 °C [s od skoku].
if nargin < 5, t = (0:numel(y) - 1)' * 0.05; end
prek = max(0, (max(y) - Tset) / (Tset - T0) * 100);
m = find(abs(y - Tset) > 1, 1, 'last');
if isempty(m) || m == numel(y), ust = Inf; else, ust = t(m + 1) - t_sk; end
end
