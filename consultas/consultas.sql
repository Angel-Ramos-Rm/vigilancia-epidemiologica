-- consultas/consultas.sql  |  18 consultas sobre los datos de vigilancia
-- docs/consultas_resultados.md con el SQL, el resultado real y el tiempo.

-- Q01
-- titulo: Confirmados, defunciones y letalidad por año
-- pregunta: ¿Cómo cambió la gravedad de la enfermedad entre 2020 y 2024?
-- porque: Es la fotografía más básica de la vigilancia; sirve de referencia para todas las demás consultas.
-- tecnicas: Vista, GROUP BY sobre una expresión (YEAR), agregación condicional con SUM(condición), ORDER BY.
SELECT YEAR(fecha_sintomas) AS anio,
       COUNT(*) AS confirmados,
       SUM(fecha_defuncion IS NOT NULL) AS defunciones,
       ROUND(100 * SUM(fecha_defuncion IS NOT NULL) / COUNT(*), 2) AS letalidad_pct
FROM v_caso_covid
GROUP BY YEAR(fecha_sintomas)
ORDER BY anio;

-- Q02
-- titulo: Los 10 municipios con más confirmados y su peso en el total
-- pregunta: ¿Qué tan concentrada está la enfermedad en pocos municipios?
-- porque:: Un conteo bruto no dice si 10 municipios explican el 50% o el 90% de los casos; el porcentaje acumulado sí.
-- tecnicas: 3 JOIN, GROUP BY, funciones de ventana sobre agregados (SUM(COUNT(*)) OVER), LIMIT.
SELECT m.nombre AS municipio,
       COUNT(*) AS confirmados,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_del_total,
       ROUND(100 * SUM(COUNT(*)) OVER (ORDER BY COUNT(*) DESC, m.id) / SUM(COUNT(*)) OVER (), 2) AS pct_acumulado
FROM v_caso_covid c
JOIN paciente p  ON p.id = c.paciente_id
JOIN municipio m ON m.id = p.municipio_id
GROUP BY m.id, m.nombre
ORDER BY confirmados DESC
LIMIT 10;

-- Q03
-- titulo: Letalidad por grupo de edad y sexo
-- pregunta: ¿Quiénes mueren más, y cuánto pesa la edad frente al sexo?
-- porque La edad es el principal factor de riesgo; la tabla permite cuantificarlo y ver si el sexo agrega algo.
-- tecnicas: JOIN no equivalente (BETWEEN contra la tabla grupo_edad), GROUP BY de dos columnas.
SELECT g.etiqueta AS grupo_edad,
       p.sexo,
       COUNT(*) AS confirmados,
       SUM(c.fecha_defuncion IS NOT NULL) AS defunciones,
       ROUND(100 * SUM(c.fecha_defuncion IS NOT NULL) / COUNT(*), 2) AS letalidad_pct
FROM v_caso_covid c
JOIN paciente p   ON p.id = c.paciente_id
JOIN grupo_edad g ON c.edad_anios BETWEEN g.edad_min AND g.edad_max
GROUP BY g.id, g.etiqueta, p.sexo
ORDER BY g.id, p.sexo;

-- Q04
-- titulo Letalidad según comorbilidad
-- pregunta ¿Qué comorbilidades se asocian con más defunciones, y cuánto de las defunciones totales explican?
-- porque Orienta qué pacientes vigilar de cerca. Se calcula sobre confirmados con la comorbilidad registrada.
-- tecnicas Tabla N:M (caso_comorbilidad), 3 JOIN, subconsulta escalar en el SELECT, ORDER BY sobre alias.
SELECT k.nombre AS comorbilidad,
       COUNT(*) AS confirmados_con_comorbilidad,
       SUM(c.fecha_defuncion IS NOT NULL) AS defunciones,
       ROUND(100 * SUM(c.fecha_defuncion IS NOT NULL) / COUNT(*), 2) AS letalidad_pct,
       ROUND(100 * SUM(c.fecha_defuncion IS NOT NULL)
             / (SELECT COUNT(*) FROM v_caso_covid WHERE fecha_defuncion IS NOT NULL), 2) AS pct_de_las_defunciones
FROM v_caso_covid c
JOIN caso_comorbilidad cc ON cc.caso_id = c.id
JOIN comorbilidad k       ON k.id = cc.comorbilidad_id
GROUP BY k.id, k.nombre
ORDER BY letalidad_pct DESC;

-- Q05
-- titulo Letalidad con y sin diabetes registrada
-- pregunta ¿Cuántas veces más letal es la enfermedad en pacientes con diabetes?
-- porque Compara dos grupos del mismo universo. Ojo: "sin diabetes registrada" incluye a quienes no se les preguntó (D-22).
-- tecnicas Subconsulta correlacionada con EXISTS dentro de un CASE, GROUP BY sobre alias.
SELECT CASE WHEN EXISTS (SELECT 1 FROM caso_comorbilidad cc
                         WHERE cc.caso_id = c.id AND cc.comorbilidad_id = 1)
            THEN 'con diabetes' ELSE 'sin diabetes registrada' END AS grupo,
       COUNT(*) AS confirmados,
       SUM(c.fecha_defuncion IS NOT NULL) AS defunciones,
       ROUND(100 * SUM(c.fecha_defuncion IS NOT NULL) / COUNT(*), 2) AS letalidad_pct
FROM v_caso_covid c
GROUP BY grupo
ORDER BY grupo;

-- Q06
-- titulo Casos semanales con promedio móvil de 4 semanas
-- pregunta ¿Cuál es la tendencia real una vez que se suaviza el ruido de cada semana?
-- porque Las cifras semanales brincan por fines de semana y retrasos de captura; el promedio móvil muestra la tendencia.
-- tecnicas CTE, GROUP BY semana ISO, función de ventana AVG con marco ROWS BETWEEN 3 PRECEDING AND CURRENT ROW.
WITH semanal AS (
    SELECT YEARWEEK(fecha_sintomas, 3) AS semana_epi,
           MIN(fecha_sintomas)         AS inicio,
           COUNT(*)                    AS casos
    FROM v_caso_covid
    GROUP BY YEARWEEK(fecha_sintomas, 3)
)
SELECT semana_epi, inicio, casos,
       ROUND(AVG(casos) OVER (ORDER BY semana_epi ROWS BETWEEN 3 PRECEDING AND CURRENT ROW), 1) AS promedio_movil_4s
FROM semanal
ORDER BY semana_epi;

-- Q07
-- titulo Semanas de posible brote (crecimiento de 25% o más)
-- pregunta ¿En qué semanas los casos crecieron de golpe respecto a la anterior?
-- porque Es la regla de alerta temprana más simple. Se exige un mínimo de 50 casos previos para no alarmar por números chicos.
-- tecnicas Dos CTE encadenadas, función de ventana LAG, filtro sobre una expresión.
WITH semanal AS (
    SELECT YEARWEEK(fecha_sintomas, 3) AS semana_epi,
           MIN(fecha_sintomas)         AS inicio,
           COUNT(*)                    AS casos
    FROM v_caso_covid
    GROUP BY YEARWEEK(fecha_sintomas, 3)
),
con_previa AS (
    SELECT semana_epi, inicio, casos,
           LAG(casos) OVER (ORDER BY semana_epi) AS casos_previa
    FROM semanal
)
SELECT semana_epi, inicio, casos, casos_previa,
       ROUND(100 * (casos - casos_previa) / casos_previa, 1) AS crecimiento_pct
FROM con_previa
WHERE casos_previa >= 50 AND casos >= 1.25 * casos_previa
ORDER BY semana_epi;

-- Q08
-- titulo Los 3 municipios con más casos en cada mes de 2020
-- pregunta ¿Cómo se movió el foco geográfico de la epidemia durante el primer año?
-- porque Muestra si el liderazgo cambia de municipio y cuándo; un total anual lo esconde.
-- tecnicas Dos CTE, filtro de rango de fechas, RANK() con PARTITION BY, filtro sobre el ranking.
WITH mensual AS (
    SELECT DATE_FORMAT(c.fecha_sintomas, '%Y-%m') AS mes, m.nombre AS municipio, COUNT(*) AS casos
    FROM v_caso_covid c
    JOIN paciente p  ON p.id = c.paciente_id
    JOIN municipio m ON m.id = p.municipio_id
    WHERE c.fecha_sintomas >= '2020-01-01' AND c.fecha_sintomas < '2021-01-01'
    GROUP BY mes, m.id, m.nombre
),
ranking AS (
    SELECT mes, municipio, casos,
           RANK() OVER (PARTITION BY mes ORDER BY casos DESC) AS posicion
    FROM mensual
)
SELECT mes, posicion, municipio, casos
FROM ranking
WHERE posicion <= 3
ORDER BY mes, posicion;

-- Q09
-- titulo Gravedad según tipo de paciente
-- pregunta ¿Qué proporción de hospitalizados desarrolla neumonía, entra a UCI o se intuba?
-- porque Dimensiona la carga hospitalaria. Los nulos (97/98/99 de la DGE) no suman, así que son cotas inferiores.
-- tecnicas LEFT JOIN, COALESCE, SUM sobre columnas booleanas con NULL.
SELECT COALESCE(tp.nombre, 'NO ESPECIFICADO') AS tipo_paciente,
       COUNT(*) AS confirmados,
       SUM(c.neumonia) AS con_neumonia,
       SUM(c.intubado) AS intubados,
       SUM(c.uci) AS en_uci,
       SUM(c.fecha_defuncion IS NOT NULL) AS defunciones
FROM v_caso_covid c
LEFT JOIN tipo_paciente tp ON tp.id = c.tipo_paciente_id
GROUP BY tp.id, tp.nombre
ORDER BY confirmados DESC;

-- Q10
-- titulo Días entre síntomas e ingreso, por año y tipo de paciente
-- pregunta ¿Cuánto tardan los pacientes en buscar atención, y llegan más tarde los que terminan hospitalizados?
-- porque Un retraso largo suele asociarse a peor pronóstico y es un indicador de acceso a servicios.
-- tecnicas DATEDIFF, AVG, MAX, JOIN a catálogo, GROUP BY de dos columnas.
SELECT YEAR(c.fecha_sintomas) AS anio,
       tp.nombre AS tipo_paciente,
       COUNT(*) AS confirmados,
       ROUND(AVG(DATEDIFF(c.fecha_ingreso, c.fecha_sintomas)), 1) AS dias_promedio,
       MAX(DATEDIFF(c.fecha_ingreso, c.fecha_sintomas)) AS dias_maximo
FROM v_caso_covid c
JOIN tipo_paciente tp ON tp.id = c.tipo_paciente_id
GROUP BY YEAR(c.fecha_sintomas), tp.id, tp.nombre
ORDER BY anio, tp.id;

-- Q11
-- titulo Mediana de días entre síntomas y defunción, por año
-- pregunta ¿Cuánto tiempo transcurre típicamente entre el inicio de síntomas y la muerte?
-- porque La mediana resiste a los casos extremos que distorsionan el promedio. MySQL no tiene función de mediana: se construye.
-- tecnicas CTE, ROW_NUMBER y COUNT como funciones de ventana, selección de las filas centrales.
WITH muertes AS (
    SELECT YEAR(fecha_sintomas) AS anio,
           DATEDIFF(fecha_defuncion, fecha_sintomas) AS dias,
           ROW_NUMBER() OVER (PARTITION BY YEAR(fecha_sintomas)
                              ORDER BY DATEDIFF(fecha_defuncion, fecha_sintomas)) AS rn,
           COUNT(*) OVER (PARTITION BY YEAR(fecha_sintomas)) AS n
    FROM v_caso_covid
    WHERE fecha_defuncion IS NOT NULL
)
SELECT anio, MAX(n) AS defunciones, ROUND(AVG(dias), 1) AS mediana_dias
FROM muertes
WHERE rn IN (FLOOR((n + 1) / 2), CEIL((n + 1) / 2))
GROUP BY anio
ORDER BY anio;

-- Q12
-- titulo Positividad mensual
-- pregunta ¿Qué porcentaje de las personas estudiadas resultó confirmada, mes a mes?
-- porque Un aumento de casos con positividad estable refleja más pruebas; con positividad creciente, más transmisión.
-- tecnicas GROUP BY sobre expresión, SUM(condición con IN), división segura, sin vista (usa toda la tabla caso).
SELECT DATE_FORMAT(fecha_sintomas, '%Y-%m') AS mes,
       COUNT(*) AS estudiados,
       SUM(clasificacion_covid_id IN (1, 2, 3)) AS confirmados,
       ROUND(100 * SUM(clasificacion_covid_id IN (1, 2, 3)) / COUNT(*), 1) AS positividad_pct
FROM caso
GROUP BY DATE_FORMAT(fecha_sintomas, '%Y-%m')
ORDER BY mes;

-- Q13
-- titulo Letalidad por institución que atendió
-- pregunta ¿Hay diferencias de letalidad entre instituciones (IMSS, ISSSTE, SSA, privado...)?
-- porque Orienta dónde se concentran los casos graves; no mide calidad de atención, porque cada institución recibe pacientes distintos.
-- tecnicas LEFT JOIN, HAVING para descartar grupos pequeños, COALESCE.
SELECT COALESCE(s.nombre, 'NO ESPECIFICADO') AS institucion,
       COUNT(*) AS confirmados,
       SUM(c.fecha_defuncion IS NOT NULL) AS defunciones,
       ROUND(100 * SUM(c.fecha_defuncion IS NOT NULL) / COUNT(*), 2) AS letalidad_pct
FROM v_caso_covid c
LEFT JOIN sector s ON s.id = c.sector_id
GROUP BY s.id, s.nombre
HAVING COUNT(*) >= 50
ORDER BY confirmados DESC;

-- Q14
-- titulo Municipios de Michoacán sin ningún confirmado en 2020
-- pregunta ¿Qué municipios no aparecen en la vigilancia del primer año?
-- porque Un municipio sin casos suele indicar falta de pruebas o de notificación, no ausencia de enfermedad.
-- tecnicas NOT EXISTS (subconsulta correlacionada), JOIN dentro de la subconsulta.
SELECT m.clave, m.nombre
FROM municipio m
WHERE m.estado_id = 16
  AND NOT EXISTS (SELECT 1
                  FROM paciente p
                  JOIN v_caso_covid c ON c.paciente_id = p.id
                  WHERE p.municipio_id = m.id
                    AND c.fecha_sintomas >= '2020-01-01' AND c.fecha_sintomas < '2021-01-01')
ORDER BY m.nombre;

-- Q15
-- titulo Letalidad según condición indígena
-- pregunta ¿Hay diferencias de letalidad entre población indígena y no indígena?
-- porque Es una pregunta de equidad. Muchos registros no especifican la condición, así que se muestran por separado.
-- tecnicas CASE sobre columna booleana con NULL, JOIN, GROUP BY sobre alias.
SELECT CASE p.es_indigena WHEN 1 THEN 'indígena' WHEN 0 THEN 'no indígena' ELSE 'no especificado' END AS grupo,
       COUNT(*) AS confirmados,
       SUM(c.fecha_defuncion IS NOT NULL) AS defunciones,
       ROUND(100 * SUM(c.fecha_defuncion IS NOT NULL) / COUNT(*), 2) AS letalidad_pct
FROM v_caso_covid c
JOIN paciente p ON p.id = c.paciente_id
GROUP BY grupo
ORDER BY confirmados DESC;

-- Q16
-- titulo Casos acumulados en 2020 de los 3 municipios con más casos
-- pregunta ¿Cómo creció la epidemia en cada uno de los municipios principales?
-- porque La curva acumulada permite comparar ritmos de crecimiento entre municipios de tamaños distintos.
-- tecnicas Tres CTE, JOIN contra una CTE con LIMIT, función de ventana SUM acumulada con PARTITION BY.
WITH top3 AS (
    SELECT p.municipio_id
    FROM v_caso_covid c
    JOIN paciente p ON p.id = c.paciente_id
    GROUP BY p.municipio_id
    ORDER BY COUNT(*) DESC
    LIMIT 3
),
semanal AS (
    SELECT p.municipio_id, YEARWEEK(c.fecha_sintomas, 3) AS semana_epi, COUNT(*) AS casos
    FROM v_caso_covid c
    JOIN paciente p ON p.id = c.paciente_id
    JOIN top3 t     ON t.municipio_id = p.municipio_id
    WHERE c.fecha_sintomas >= '2020-01-01' AND c.fecha_sintomas < '2021-01-01'
    GROUP BY p.municipio_id, YEARWEEK(c.fecha_sintomas, 3)
)
SELECT m.nombre AS municipio, s.semana_epi, s.casos,
       SUM(s.casos) OVER (PARTITION BY s.municipio_id ORDER BY s.semana_epi) AS acumulado
FROM semanal s
JOIN municipio m ON m.id = s.municipio_id
ORDER BY m.nombre, s.semana_epi;

-- Q17
-- titulo Bitácora de cargas del ETL
-- pregunta ¿Qué se cargó, qué se rechazó y cuándo?
-- porque Es la evidencia de calidad de los datos: toda fila descartada queda contada y con motivo (D-24).
-- tecnicas Consulta de auditoría, división segura con NULLIF.
SELECT cg.id AS carga, cg.archivo, cg.estado, cg.inicio,
       cg.filas_leidas, cg.filas_en_filtro, cg.filas_cargadas,
       cg.filas_rechazadas, cg.filas_duplicadas,
       ROUND(100 * cg.filas_cargadas / NULLIF(cg.filas_en_filtro, 0), 2) AS pct_cargado
FROM etl_carga cg
ORDER BY cg.id;

-- Q18
-- titulo Municipios con letalidad por encima del promedio estatal
-- pregunta ¿Qué municipios tienen una letalidad superior a la del conjunto?
-- porque Señala dónde conviene revisar el acceso a atención. Se exigen 100 confirmados para evitar porcentajes inestables.
-- tecnicas GROUP BY, HAVING con dos condiciones, subconsulta escalar dentro del HAVING.
SELECT m.nombre AS municipio,
       COUNT(*) AS confirmados,
       SUM(c.fecha_defuncion IS NOT NULL) AS defunciones,
       ROUND(100 * SUM(c.fecha_defuncion IS NOT NULL) / COUNT(*), 2) AS letalidad_pct
FROM v_caso_covid c
JOIN paciente p  ON p.id = c.paciente_id
JOIN municipio m ON m.id = p.municipio_id
GROUP BY m.id, m.nombre
HAVING COUNT(*) >= 100
   AND SUM(c.fecha_defuncion IS NOT NULL) / COUNT(*) >
       (SELECT SUM(fecha_defuncion IS NOT NULL) / COUNT(*) FROM v_caso_covid)
ORDER BY letalidad_pct DESC;
