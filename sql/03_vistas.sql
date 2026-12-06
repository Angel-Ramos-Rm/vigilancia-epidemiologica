-- =====================================================================
-- 03_vistas.sql  |  Vistas de analisis
-- =====================================================================

-- Enfermedad confirmada por caso, derivada de las clasificaciones (D-26).
-- COVID-19: clasificacion 1, 2 o 3.  Influenza: clasificacion 3.
CREATE OR REPLACE VIEW v_caso_enfermedad AS
SELECT c.id AS caso_id, e.id AS enfermedad_id, c.paciente_id,
       c.fecha_sintomas, c.fecha_ingreso, c.fecha_defuncion, c.edad_anios
FROM caso c
JOIN enfermedad e ON e.cie10 = 'U07.1'
WHERE c.clasificacion_covid_id IN (1, 2, 3)
UNION ALL
SELECT c.id, e.id, c.paciente_id, c.fecha_sintomas, c.fecha_ingreso, c.fecha_defuncion, c.edad_anios
FROM caso c
JOIN enfermedad e ON e.cie10 = 'J10'
WHERE c.clasificacion_flu_id = 3;

-- Serie semanal lista para ajustar modelos tipo SIR (analisis/ajuste_sir.py).
-- Semana ISO sobre la fecha de inicio de sintomas.
CREATE OR REPLACE VIEW v_serie_semanal AS
SELECT s.enfermedad_id,
       s.municipio_id,
       s.semana_epi,
       s.inicio_semana,
       s.casos_nuevos,
       s.defunciones,
       SUM(s.casos_nuevos) OVER (
           PARTITION BY s.enfermedad_id, s.municipio_id
           ORDER BY s.semana_epi
       ) AS casos_acumulados
FROM (
    SELECT ce.enfermedad_id,
           p.municipio_id,
           YEARWEEK(ce.fecha_sintomas, 3)        AS semana_epi,
           MIN(ce.fecha_sintomas)                AS inicio_semana,
           COUNT(*)                              AS casos_nuevos,
           SUM(ce.fecha_defuncion IS NOT NULL)   AS defunciones
    FROM v_caso_enfermedad ce
    JOIN paciente p ON p.id = ce.paciente_id
    GROUP BY ce.enfermedad_id, p.municipio_id, YEARWEEK(ce.fecha_sintomas, 3)
) s;

-- Casos con COVID-19 confirmado (clasificacion 1, 2 o 3). Vista simple (sin UNION), por eso
-- MySQL la fusiona con la consulta y puede usar los indices de caso (D-31).
CREATE OR REPLACE VIEW v_caso_covid AS
SELECT * FROM caso WHERE clasificacion_covid_id IN (1, 2, 3);
