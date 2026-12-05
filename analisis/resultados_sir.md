# Resultados del ajuste SIR (Michoacán, 2020)

Casos confirmados de COVID-19 por semana de inicio de síntomas (vista `v_serie_semanal`), N = 4,748,846 (INEGI, Censo 2020). Modelo y supuestos: D-30 en `docs/decisiones.md`.

| Ola | Ventana (semanas ISO) | γ (por semana) | S₀ | R₀ efectivo | R² |
|-----|-----------------------|----------------|----|-------------|----|
| A | 202011-202026 (09/03-22/06) | 0.7 | 1.0 | 1.68 | 0.986 |
| A | 202011-202026 | 1.0 | 1.0 | 1.48 | 0.987 |
| A | 202011-202026 | 1.4 | 1.0 | 1.34 | 0.987 |
| B | 202027-202046 (29/06-09/11) | 1.0 | 1.0 | 1.12 | 0.793 |
| B | 202027-202046 | 1.0 | 0.85 | 1.32 | 0.793 |
| B | 202027-202046 | 1.0 | 0.7 | 1.60 | 0.793 |

## Lectura
- R₀ efectivo: 1.3 a 1.7 en la ola A (según γ) y 1.1 a 1.6 en la B (según S₀). El rango proviene de supuestos: el R² no cambia al variarlos.
- La ola B ajusta peor (R² 0.79): sube de forma irregular y luego se aplana, y el SIR solo produce un pico simétrico.
- ρ (fracción confirmada) no se interpreta: la ventana A termina dos semanas después del pico y no lo identifica.

## Limitaciones
- Los confirmados dependen de la política de pruebas; la letalidad cruda de 2020 (9.7%) sugiere sesgo hacia casos graves.
- β constante y población cerrada; 2020 tiene al menos tres fases de crecimiento.

Gráficas: `sir_2020_A.png`, `sir_2020_A_g*.png`, `sir_2020_B_s*.png`.
