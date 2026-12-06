-- =====================================================================
-- 04_indices.sql  |  Indices secundarios (D-11, D-32)
-- Cada indice se mide con consultas/optimizar.py, que compara con y sin el indice
-- (alternando VISIBLE / INVISIBLE) y escribe docs/optimizacion.md.
-- Los comentarios que preceden a cada CREATE INDEX los usa ese script como justificacion.
-- =====================================================================

-- Confirmados por fecha de sintomas (series semanales, deteccion de brotes: Q06, Q07). Con la clasificacion en la primera columna y la fecha en la segunda, MySQL lee solo las filas confirmadas ya ordenadas por fecha.
CREATE INDEX idx_caso_clas_fecha ON caso (clasificacion_covid_id, fecha_sintomas);

-- Defunciones entre los confirmados (letalidad y mediana de dias a la defuncion: Q04, Q05, Q11, y las subconsultas de promedio estatal). Permite contar o recorrer solo las defunciones sin leer toda la tabla.
CREATE INDEX idx_caso_clas_def ON caso (clasificacion_covid_id, fecha_defuncion);
