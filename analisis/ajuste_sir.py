#!/usr/bin/env python3
"""Ajusta un modelo SIR a la serie semanal de casos confirmados (vista v_serie_semanal).

Modelo (tiempo en semanas):  dS/dt = -beta*S*I/N     dI/dt = beta*S*I/N - gamma*I
Lo observado cada semana es  rho * (nuevos infectados de esa semana),  donde rho es la fraccion
de infecciones que llegan a ser confirmadas (subregistro). Ver docs/decisiones.md, D-30.

Parametros ajustados: beta, rho, I0.   Fijos (supuestos declarados): gamma, N y S0.
Uso:
  python analisis/ajuste_sir.py --desde 202010 --hasta 202045
  python analisis/ajuste_sir.py --desde 202010 --hasta 202045 --gamma 1.4 --salida analisis/sir_2020.png
  python analisis/ajuste_sir.py --desde 202027 --hasta 202046 --s0 0.8     # ola que arranca tras otra previa
Requiere: numpy, scipy, matplotlib, pymysql.
"""
import argparse
import sys
from datetime import datetime, timedelta
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from scipy.integrate import odeint
from scipy.optimize import least_squares

RAIZ = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(RAIZ / "etl"))
from cargar_covid import conectar  # noqa: E402

# INEGI, Censo de Poblacion y Vivienda 2020, Michoacan de Ocampo.
POBLACION_MICHOACAN = 4_748_846


def lunes_iso(semana_epi):
    """202010 -> fecha del lunes de esa semana ISO."""
    anio, sem = divmod(int(semana_epi), 100)
    return datetime.strptime(f"{anio}-W{sem:02d}-1", "%G-W%V-%u")


def leer_serie(enfermedad, desde, hasta, municipio):
    sql = "SELECT semana_epi, SUM(casos_nuevos) FROM v_serie_semanal WHERE enfermedad_id = %s"
    args = [enfermedad]
    if desde:
        sql += " AND semana_epi >= %s"; args.append(desde)
    if hasta:
        sql += " AND semana_epi <= %s"; args.append(hasta)
    if municipio:
        sql += " AND municipio_id = %s"; args.append(municipio)
    sql += " GROUP BY semana_epi ORDER BY semana_epi"
    conn = conectar()
    try:
        cur = conn.cursor()
        cur.execute(sql, args)
        filas = cur.fetchall()
    finally:
        conn.close()
    if not filas:
        sys.exit("No hay casos en esa ventana. Revisa --enfermedad, --desde y --hasta.")
    por_lunes = {lunes_iso(s): float(n) for s, n in filas}
    lunes = min(por_lunes)
    fechas, casos = [], []
    while lunes <= max(por_lunes):          # rellena con 0 las semanas sin casos
        fechas.append(lunes)
        casos.append(por_lunes.get(lunes, 0.0))
        lunes += timedelta(days=7)
    return fechas, np.array(casos)


def incidencia(logp, n_sem, N, gamma, s0=1.0):
    beta, rho, i0 = np.exp(logp)
    i0 = min(i0, 0.9 * s0 * N)               # nunca mas infecciosos que susceptibles
    def f(y, _t):
        s, i = y
        nuevos = beta * s * i / N
        return [-nuevos, nuevos - gamma * i]
    y = odeint(f, [s0 * N - i0, i0], np.arange(n_sem + 1), rtol=1e-8, atol=1e-8)
    return rho * (-np.diff(y[:, 0])), y


def ajustar(casos, N, gamma, s0=1.0):
    n = len(casos)
    rho0 = float(np.clip(casos.sum() / (0.3 * N), 1e-4, 0.9))
    i00 = max(1.0, casos[0] / rho0 / gamma)
    # I0 puede ser grande si la ventana arranca a mitad de una ola y rho es pequeno (D-30)
    cotas = (np.log([0.05, 1e-4, 1.0]), np.log([8.0, 1.0, 0.2 * N]))
    margen = 1e-6

    def residuos(p):
        # clip: al integrar, la diferencia de S puede salir -1e-12 por error numerico y sqrt daria NaN
        return np.sqrt(np.clip(incidencia(p, n, N, gamma, s0)[0], 0, None)) - np.sqrt(casos)

    mejor, ultimo_error = None, None
    for factor in (1.1, 1.5, 2.0, 3.0):                 # varios arranques: evita minimos locales
        x0 = np.log([gamma * factor, rho0, i00])
        x0 = np.clip(x0, cotas[0] + margen, cotas[1] - margen)   # el arranque debe caer dentro de las cotas
        try:
            r = least_squares(residuos, x0, bounds=cotas)
        except ValueError as e:
            ultimo_error = e
            continue
        if mejor is None or r.cost < mejor.cost:
            mejor = r
    if mejor is None:
        sys.exit(f"El ajuste no pudo arrancar con ningun punto inicial. Ultimo error: {ultimo_error}")
    return mejor, cotas


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--enfermedad", type=int, default=1, help="id en la tabla enfermedad (1 = COVID-19)")
    ap.add_argument("--desde", type=int, help="semana ISO inicial, ej. 202010")
    ap.add_argument("--hasta", type=int, help="semana ISO final, ej. 202045")
    ap.add_argument("--municipio", type=int, help="id de municipio (por defecto, todo el estado cargado)")
    ap.add_argument("--poblacion", type=int, default=POBLACION_MICHOACAN)
    ap.add_argument("--gamma", type=float, default=1.0,
                    help="tasa de recuperacion por semana (1.0 = periodo infeccioso de 7 dias; supuesto)")
    ap.add_argument("--s0", type=float, default=1.0,
                    help="fraccion de la poblacion susceptible al inicio de la ventana (1.0 = nadie inmune; "
                         "baja este valor si la ventana arranca despues de una ola previa; supuesto)")
    ap.add_argument("--salida", type=Path, default=RAIZ / "analisis" / "ajuste_sir.png")
    a = ap.parse_args()

    fechas, casos = leer_serie(a.enfermedad, a.desde, a.hasta, a.municipio)
    n = len(casos)
    print(f"Serie: {n} semanas ({fechas[0]:%Y-%m-%d} a {fechas[-1]:%Y-%m-%d}), {int(casos.sum()):,} casos confirmados")
    if n < 8:
        print("AVISO: ventana de menos de 8 semanas; el ajuste sera poco confiable.")

    r, cotas = ajustar(casos, a.poblacion, a.gamma, a.s0)
    beta, rho, i0 = np.exp(r.x)
    modelo, y = incidencia(r.x, n, a.poblacion, a.gamma, a.s0)
    modelo = np.clip(modelo, 0, None)
    sse = float(np.sum((casos - modelo) ** 2))
    r2 = 1 - sse / float(np.sum((casos - casos.mean()) ** 2))
    rmse = (sse / n) ** 0.5
    ataque = (y[0, 0] - y[-1, 0]) / a.poblacion

    print("\nParametros ajustados")
    print(f"  beta  = {beta:.3f} por semana")
    print(f"  gamma = {a.gamma:.3f} por semana (FIJO, supuesto)")
    print(f"  S0    = {100 * a.s0:.0f}% de la poblacion susceptible al inicio (FIJO, supuesto)")
    print(f"  R0    = beta/gamma = {beta / a.gamma:.2f}")
    print(f"  rho   = {rho:.4f}  (se confirma ~1 de cada {1 / rho:,.0f} infecciones)")
    print(f"  I0    = {i0:,.0f} infecciosos al inicio")
    print(f"Bondad de ajuste: R2 = {r2:.3f} | RMSE = {rmse:,.1f} casos/semana")
    print(f"Pico observado: {fechas[int(np.argmax(casos))]:%Y-%m-%d} ({int(casos.max()):,}) | "
          f"pico del modelo: {fechas[int(np.argmax(modelo))]:%Y-%m-%d} ({modelo.max():,.0f})")
    print(f"Fraccion de la poblacion infectada segun el modelo en la ventana: {100 * ataque:.1f}%")
    en_cota = [nombre for nombre, v, lo, hi in zip(("beta", "rho", "I0"), r.x, *cotas)
               if min(abs(v - lo), abs(v - hi)) < 1e-3]
    if en_cota:
        print(f"AVISO: {', '.join(en_cota)} quedo en el limite permitido; el ajuste no es confiable.")

    fig, ax = plt.subplots(figsize=(10, 4.5))
    ax.bar(fechas, casos, width=6, color="#9ecae1", label="Confirmados (observado)")
    ax.plot(fechas, modelo, color="#d62728", lw=2, label=f"SIR (R0={beta / a.gamma:.2f}, R²={r2:.2f}, S0={100 * a.s0:.0f}%)")
    ax.set_ylabel("Casos nuevos por semana")
    ax.set_title("Ajuste SIR a la serie semanal de casos confirmados")
    ax.legend(); fig.autofmt_xdate(); fig.tight_layout()
    a.salida.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(a.salida, dpi=130)
    print(f"\nGrafica guardada en {a.salida}")


if __name__ == "__main__":
    main()
