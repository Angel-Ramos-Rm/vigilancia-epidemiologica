# Optimización: resultados medidos

Generado por `consultas/optimizar.py` el 2026-12-05. Datos: `caso` 108,388 filas, `paciente` 108,388 filas, `caso_comorbilidad` 66,161 filas, `municipio` 2,465 filas.

## Método

- Los índices se alternan entre `INVISIBLE` y `VISIBLE`, sin borrar nada: el antes y el después corren sobre los mismos datos.
- Cada consulta se ejecuta una vez de calentamiento y 5 veces medidas; se reporta la mediana.
- Se registra el plan de acceso a `caso` (`EXPLAIN`) y si la consulta usa un índice nuevo. **Una mejora de tiempo sin que se use el índice no se atribuye al índice**: puede ser que el optimizador cambie de plan por las estadísticas.

## Índices evaluados

- `idx_caso_clas_fecha` sobre `caso (clasificacion_covid_id, fecha_sintomas)`: Confirmados por fecha de sintomas (series semanales, deteccion de brotes: Q06, Q07). Con la clasificacion en la primera columna y la fecha en la segunda, MySQL lee solo las filas confirmadas ya ordenadas por fecha.
- `idx_caso_clas_def` sobre `caso (clasificacion_covid_id, fecha_defuncion)`: Defunciones entre los confirmados (letalidad y mediana de dias a la defuncion: Q04, Q05, Q11, y las subconsultas de promedio estatal). Permite contar o recorrer solo las defunciones sin leer toda la tabla.

## Resultados

| Consulta | Título | Sin índices (ms) | Con índices (ms) | Mejora | ¿Usa un índice nuevo? | Acceso a `caso` sin → con |
|---|---|---:|---:|---:|---|---|
| Q01 | Confirmados, defunciones y letalidad por año | 153.8 | 169.4 | 0.91x | no | ALL → ALL |
| Q02 | Los 10 municipios con más confirmados y su peso en el total | 1340.8 | 363.6 | 3.69x | no | ref `fk_caso_paciente` → ALL |
| Q03 | Letalidad por grupo de edad y sexo | 524.6 | 496.9 | 1.06x | no | ALL → ALL |
| Q04 | Letalidad según comorbilidad | 416.5 | 397.2 | 1.05x | sí | eq_ref `PRIMARY` + ALL → eq_ref `PRIMARY` + range `idx_caso_clas_def` |
| Q05 | Letalidad con y sin diabetes registrada | 468.4 | 673.9 | 0.70x | sí | ALL → range `idx_caso_clas_def` |
| Q06 | Casos semanales con promedio móvil de 4 semanas | 118.5 | 135.0 | 0.88x | sí | ALL → range `idx_caso_clas_fecha` |
| Q07 | Semanas de posible brote (crecimiento de 25% o más) | 127.0 | 92.6 | 1.37x | sí | ALL → range `idx_caso_clas_fecha` |
| Q08 | Los 3 municipios con más casos en cada mes de 2020 | 409.3 | 688.0 | 0.59x | no | ALL → ALL |
| Q09 | Gravedad según tipo de paciente | 338.5 | 349.6 | 0.97x | no | ALL → ALL |
| Q10 | Días entre síntomas e ingreso, por año y tipo de paciente | 374.5 | 263.7 | 1.42x | no | ALL → ALL |
| Q11 | Mediana de días entre síntomas y defunción, por año | 183.0 | 29.1 | 6.29x | sí | ALL → range `idx_caso_clas_def` |
| Q12 | Positividad mensual | 577.7 | 289.0 | 2.00x | sí | ALL → index `idx_caso_clas_fecha` |
| Q13 | Letalidad por institución que atendió | 347.4 | 306.6 | 1.13x | no | ALL → ALL |
| Q14 | Municipios de Michoacán sin ningún confirmado en 2020 | 260.5 | 289.5 | 0.90x | no | ref `fk_caso_paciente` → ref `fk_caso_paciente` |
| Q15 | Letalidad según condición indígena | 307.8 | 482.5 | 0.64x | no | ALL → ALL |
| Q16 | Casos acumulados en 2020 de los 3 municipios con más casos | 753.7 | 960.1 | 0.79x | no | ref `fk_caso_paciente` + ALL → ref `fk_caso_paciente` + ALL |
| Q18 | Municipios con letalidad por encima del promedio estatal | 491.8 | 493.6 | 1.00x | sí | ALL + ALL → ALL + range `idx_caso_clas_def` |


## Lectura

Regla para leer la tabla: cuenta como mejora atribuible al índice solo si la columna «¿Usa un índice nuevo?» dice **sí**. Diferencias de ±10% son ruido de medición.
