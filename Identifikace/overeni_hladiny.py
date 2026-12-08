"""Overeni PI regulatoru ohrevu pro ruzne hladiny vody.

Tepelny model je prepsany z metody Tank.Run() simulatoru maup.NET
(konstanty z konstruktoru a z Run(), krok 0,1 s):

  plast:  C_T * dTt/dt = P - bTV*(Tt - Tv)              C_T = 300 kg * 465 J/kgK
  voda:   (m0 + m)*c * dTv/dt = bTV*(Tt - Tv) - bVO*(Tv - To)
          P = 15 MW * vykon/100, bTV = 50 kW/K, bVO = 100 kW/K,
          m0 = 300 kg, m = 1000 kg/m * hladina, c = 4180 J/kgK, To = 25 C

Z toho: zesileni K = 15 MW / (100 * bVO) = 1,5 C/% nezavisi na hladine,
casova konstanta tau = (m0 + m)*c / bVO = 12,5 + 41,8*h [s] s hladinou roste,
plast pridava zpozdeni kolem 3 s. Identifikace (K = 1,515, tau = 90,4 s,
L = 3,2 s) odpovida hladine asi 1,86 m.

Regulator jako FB_CTRL_PID: forma Ideal, vystup 0..100 %, integrator stoji
v saturaci (clamping). Spusteni: python overeni_hladiny.py
"""

MT, CT, C, M0, BTV, BVO, TO, PMAX = 300.0, 465.0, 4180.0, 300.0, 50000.0, 100000.0, 25.0, 15e6


def odezva(kp, tn, h, w0, w1, t_end=500.0, dt=0.1, t_sk=10.0):
    """Skok zadane hodnoty w0 -> w1 z ustaleneho stavu; vraci (prekmit C, doba do pasma +-1 C)."""
    m = 1000.0 * h
    p0 = BVO * (w0 - TO)
    tv, tt = w0, w0 + p0 / BTV
    integ = (p0 / PMAX * 100.0) / kp * tn
    t, prubeh = 0.0, []
    while t < t_end:
        w = w1 if t >= t_sk else w0
        e = w - tv
        v = kp * (e + integ / tn)
        u = min(max(v, 0.0), 100.0)
        if not ((v > 100.0 and e > 0) or (v < 0.0 and e < 0)):
            integ += e * dt
        p = PMAX * u / 100.0
        tt, tv = (tt + dt / (MT * CT) * (p - BTV * (tt - tv)),
                  tv + dt / (M0 + m) * (BTV / C * (tt - tv) - BVO / C * (tv - TO)))
        prubeh.append((t, tv))
        t += dt
    po = [(tt_, v) for tt_, v in prubeh if tt_ >= t_sk]
    prekmit = max(0.0, max(v for _, v in po) - w1)
    mimo = [tt_ for tt_, v in po if abs(v - w1) > 1.0]
    return prekmit, (mimo[-1] - t_sk) if mimo else 0.0


if __name__ == '__main__':
    situace = [(25.0, 70.0), (25.0, 60.0), (60.0, 70.0)]
    for kp, tn in ((3.5, 50.0), (1.8, 90.0), (10.0, 20.0)):
        print(f'\nKp = {kp}, Tn = {tn:.0f} s   (prekmit / doba do pasma +-1 C)')
        print(f'{"hladina":>8} {"tau":>6} ' + ''.join(f'{f"{a:.0f} -> {b:.0f} C":>18}' for a, b in situace))
        for h in (0.3, 0.5, 1.0, 1.5, 1.86, 2.0):
            r = [odezva(kp, tn, h, a, b) for a, b in situace]
            tau = (M0 + 1000.0 * h) * C / BVO
            print(f'{h:6.2f} m {tau:5.0f} s ' + ''.join(f'{p:9.2f} C {t:4.0f} s' for p, t in r))
