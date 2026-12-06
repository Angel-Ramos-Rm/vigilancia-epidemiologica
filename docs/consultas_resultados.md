# Resultados de las consultas

## Q01. Confirmados, defunciones y letalidad por año

**Pregunta:** ¿Cómo cambió la gravedad de la enfermedad entre 2020 y 2024?

**Por qué importa:** Es la fotografía más básica de la vigilancia; sirve de referencia para todas las demás consultas.

**Técnicas:** Vista, GROUP BY sobre una expresión (YEAR), agregación condicional con SUM(condición), ORDER BY.

```
SELECT YEAR(fecha_sintomas) AS anio,
       COUNT(*) AS confirmados,
       SUM(fecha_defuncion IS NOT NULL) AS defunciones,
       ROUND(100 * SUM(fecha_defuncion IS NOT NULL) / COUNT(*), 2) AS letalidad_pct
FROM v_caso_covid
GROUP BY YEAR(fecha_sintomas)
ORDER BY anio;

```

**Resultado:**

| anio | confirmados | defunciones | letalidad_pct | 
| ----- | ----- | ----- | ----- | 
| 2020 | 35725 | 3463 | 9.69 | 
| 2023 | 8229 | 98 | 1.19 | 
| 2024 | 219 | 7 | 3.20 | 

**Tiempo:** 233 ms

**Interpretación:** Se observa una caída drástica en la gravedad de la enfermedad entre 2020 (letalidad del 9.69%) y 2023 (1.19%), lo cual refleja el impacto positivo de la vacunación masiva, la inmunidad adquirida y el desarrollo de variantes menos letales. El ligero repunte porcentual en 2024 (3.20%) no indica un virus más agresivo, sino un cambio en el criterio de vigilancia epidemiológica: al disminuir las pruebas rutinarias, los pocos casos captados (219) corresponden principalmente a pacientes que acudieron a atención médica por presentar cuadros más severos. *(Nota: La ausencia de 2021 y 2022 responde a los cortes específicos de los archivos fuente cargados).*

## Q02. Los 10 municipios con más confirmados y su peso en el total

**Pregunta:** ¿Qué tan concentrada está la enfermedad en pocos municipios?

**Por qué importa:** Un conteo bruto no dice si 10 municipios explican el 50% o el 90% de los casos; el porcentaje acumulado sí.

**Técnicas:** 3 JOIN, GROUP BY, funciones de ventana sobre agregados (SUM(COUNT(\*)) OVER), LIMIT.

```sql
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

```

**Resultado:**

| municipio | confirmados | pct_del_total | pct_acumulado | 
| ----- | ----- | ----- | ----- | 
| MORELIA | 13859 | 31.37 | 31.37 | 
| LÁZARO CÁRDENAS | 5625 | 12.73 | 44.11 | 
| URUAPAN | 3641 | 8.24 | 52.35 | 
| ZAMORA | 1697 | 3.84 | 56.19 | 
| LA PIEDAD | 1462 | 3.31 | 59.50 | 
| PÁTZCUARO | 1401 | 3.17 | 62.67 | 
| ZITÁCUARO | 1389 | 3.14 | 65.82 | 
| APATZINGÁN | 1199 | 2.71 | 68.53 | 
| TARÍMBARO | 876 | 1.98 | 70.52 | 
| HUETAMO | 846 | 1.92 | 72.43 | 

**Tiempo:** 689 ms

**Interpretación:** La epidemia presenta una fuerte concentración urbana y en polos económicos. Tan solo los tres municipios principales (Morelia, Lázaro Cárdenas y Uruapan) concentran más de la mitad de todos los contagios del estado (52.35%), destacando la capital con casi un tercio del total (31.37%). En conjunto, los primeros 10 municipios (de los 113 que conforman Michoacán) acumulan el 72.43% de los casos confirmados, evidenciando que la densidad poblacional, la movilidad comercial/portuaria y la mayor capacidad de diagnóstico determinan el volumen de registros.

## Q03. Letalidad por grupo de edad y sexo

**Pregunta:** ¿Quiénes mueren más, y cuánto pesa la edad frente al sexo?

**Por qué importa:** La edad es el principal factor de riesgo; la tabla permite cuantificarlo y ver si el sexo agrega algo.

**Técnicas:** JOIN no equivalente (BETWEEN contra la tabla grupo_edad), GROUP BY de dos columnas.

```sql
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

```

**Resultado:**

| grupo_edad | sexo | confirmados | defunciones | letalidad_pct | 
| ----- | ----- | ----- | ----- | ----- | 
| 0-4 | F | 88 | 1 | 1.14 | 
| 0-4 | M | 141 | 3 | 2.13 | 
| 5-14 | F | 315 | 0 | 0.00 | 
| 5-14 | M | 293 | 0 | 0.00 | 
| 15-24 | F | 2151 | 5 | 0.23 | 
| 15-24 | M | 1780 | 5 | 0.28 | 
| 25-44 | F | 9945 | 111 | 1.12 | 
| 25-44 | M | 8975 | 185 | 2.06 | 
| 45-64 | F | 7678 | 511 | 6.66 | 
| 45-64 | M | 6842 | 887 | 12.96 | 
| 65+ | F | 2698 | 665 | 24.65 | 
| 65+ | M | 3267 | 1195 | 36.58 | 

**Tiempo:** 684 ms

**Interpretación:** La edad es el predictor más determinante de mortalidad, mostrando un crecimiento exponencial a partir de los 45 años: mientras en niños de 5 a 14 años la letalidad es nula (0%), en mayores de 65 años alcanza el 24.65% en mujeres y el 36.58% en hombres. Por su parte, el sexo masculino actúa como un multiplicador de riesgo consistente: a partir de los 25 años, los hombres presentan prácticamente el doble de letalidad que las mujeres en el mismo rango etario (por ejemplo, 12.96% frente a 6.66% en el grupo de 45-64 años), a pesar de que las mujeres registran más contagios en edades productivas.

## Q04. Letalidad según comorbilidad

**Pregunta:** ¿Qué comorbilidades se asocian con más defunciones, y cuánto de las defunciones totales explican?

**Por qué importa:** Orienta qué pacientes vigilar de cerca. Se calcula sobre confirmados con la comorbilidad registrada.

**Técnicas:** Tabla N:M (caso_comorbilidad), 3 JOIN, subconsulta escalar en el SELECT, ORDER BY sobre alias.

```sql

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

```

**Resultado:**

| comorbilidad | confirmados_con_comorbilidad | defunciones | letalidad_pct | pct_de_las_defunciones | 
| ----- | ----- | ----- | ----- | ----- | 
| RENAL CRONICA | 685 | 252 | 36.79 | 7.06 | 
| EPOC | 846 | 272 | 32.15 | 7.62 | 
| CARDIOVASCULAR | 875 | 215 | 24.57 | 6.03 | 
| DIABETES | 6019 | 1373 | 22.81 | 38.48 | 
| HIPERTENSION | 8250 | 1734 | 21.02 | 48.60 | 
| OTRAS | 785 | 132 | 16.82 | 3.70 | 
| INMUNOSUPRESION | 414 | 63 | 15.22 | 1.77 | 
| OBESIDAD | 6986 | 948 | 13.57 | 26.57 | 
| TABAQUISMO | 3103 | 395 | 12.73 | 11.07 | 
| ASMA | 1219 | 97 | 7.96 | 2.72 | 

**Tiempo:** 537 ms

**Interpretación:** Los datos distinguen claramente entre *riesgo individual* y *carga poblacional*. A nivel individual, las condiciones más agresivas son la enfermedad renal crónica (36.79% de letalidad) y la EPOC (32.15%), donde más de un tercio de los contagiados fallece; sin embargo, al ser menos frecuentes, representan alrededor del 7% de las muertes totales cada una. En contraste, las enfermedades crónicas de alta prevalencia en México —hipertensión, diabetes y obesidad— tienen letalidades moderadas-altas (21.02%, 22.81% y 13.57%, respectivamente), pero explican el mayor volumen de mortalidad: casi la mitad de todos los fallecidos padecía hipertensión (48.60%) y más de un tercio tenía diabetes (38.48%). *(Nota: Los porcentajes de defunciones suman más de 100% porque un mismo paciente puede presentar múltiples comorbilidades simultáneas).*

## Q05. Letalidad con y sin diabetes registrada

**Pregunta:** ¿Cuántas veces más letal es la enfermedad en pacientes con diabetes?

**Por qué importa:** Compara dos grupos del mismo universo. Ojo: "sin diabetes registrada" incluye a quienes no se les preguntó (D-22).

**Técnicas:** Subconsulta correlacionada con EXISTS dentro de un CASE, GROUP BY sobre alias.

```sql
SELECT CASE WHEN EXISTS (SELECT 1 FROM caso_comorbilidad cc
                         WHERE cc.caso_id = c.id AND cc.comorbilidad_id = 1)
            THEN 'con diabetes' ELSE 'sin diabetes registrada' END AS grupo,
       COUNT(*) AS confirmados,
       SUM(c.fecha_defuncion IS NOT NULL) AS defunciones,
       ROUND(100 * SUM(c.fecha_defuncion IS NOT NULL) / COUNT(*), 2) AS letalidad_pct
FROM v_caso_covid c
GROUP BY grupo
ORDER BY grupo;

```

**Resultado:**

| grupo | confirmados | defunciones | letalidad_pct | 
| ----- | ----- | ----- | ----- | 
| con diabetes | 6019 | 1373 | 22.81 | 
| sin diabetes registrada | 38154 | 2195 | 5.75 | 

**Tiempo:** 480 ms

**Interpretación:** Un paciente confirmado con diabetes registrada presenta una letalidad casi **4 veces mayor** (razón de 3.97) que aquellos sin registro de esta enfermedad (22.81% frente a 5.75%). Aunque representan apenas el 13.6% del total de casos confirmados, los pacientes diabéticos concentran el 38.5% de todas las defunciones del conjunto de datos, confirmando que esta condición es uno de los principales detonantes de desenlaces fatales.

## Q06. Casos semanales con promedio móvil de 4 semanas

**Pregunta:** ¿Cuál es la tendencia real una vez que se suaviza el ruido de cada semana?

**Por qué importa:** Las cifras semanales brincan por fines de semana y retrasos de captura; el promedio móvil muestra la tendencia.

**Técnicas:** CTE, GROUP BY semana ISO, función de ventana AVG con marco ROWS BETWEEN 3 PRECEDING AND CURRENT ROW.

```sql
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

```

**Resultado:**

| semana_epi | inicio | casos | promedio_movil_4s | 
| ----- | ----- | ----- | ----- | 
| 202011 | 2020-03-09 | 9 | 9.0 | 
| 202012 | 2020-03-16 | 12 | 10.5 | 
| 202013 | 2020-03-23 | 18 | 13.0 | 
| 202014 | 2020-03-30 | 30 | 17.3 | 
| 202015 | 2020-04-06 | 68 | 32.0 | 
| 202016 | 2020-04-13 | 114 | 57.5 | 
| 202017 | 2020-04-20 | 185 | 99.3 | 
| 202018 | 2020-04-27 | 225 | 148.0 | 
| 202019 | 2020-05-04 | 376 | 225.0 | 
| 202020 | 2020-05-11 | 496 | 320.5 | 
| 202021 | 2020-05-18 | 584 | 420.3 | 
| 202022 | 2020-05-25 | 815 | 567.8 | 
| 202023 | 2020-06-01 | 1056 | 737.8 | 
| 202024 | 2020-06-08 | 1092 | 886.8 | 
| 202025 | 2020-06-15 | 1056 | 1004.8 | 

*(113 filas; se muestran las primeras 15)*

**Tiempo:** 153 ms

**Interpretación:** La serie suavizada permite visualizar con claridad el arranque exponencial de la primera ola en Michoacán durante la primavera de 2020. Tras un inicio lento en marzo (semanas 11 a 14, por debajo de 30 casos), la transmisión comunitaria se acelera sostenidamente en abril y mayo, pasando de un promedio móvil de 32.0 casos semanales en la semana 15 a superar la barrera de los 1,000 casos semanales sostenidos hacia mediados de junio (semana 25), eliminando las distorsiones de captura semanal.

## Q07. Semanas de posible brote (crecimiento de 25% o más)

**Pregunta:** ¿En qué semanas los casos crecieron de golpe respecto a la anterior?

**Por qué importa:** Es la regla de alerta temprana más simple. Se exige un mínimo de 50 casos previos para no alarmar por números chicos.

**Técnicas:** Dos CTE encadenadas, función de ventana LAG, filtro sobre una expresión.

```sql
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

```

**Resultado:**

| semana_epi | inicio | casos | casos_previa | crecimiento_pct | 
| ----- | ----- | ----- | ----- | ----- | 
| 202016 | 2020-04-13 | 114 | 68 | 67.6 | 
| 202017 | 2020-04-20 | 185 | 114 | 62.3 | 
| 202019 | 2020-05-04 | 376 | 225 | 67.1 | 
| 202020 | 2020-05-11 | 496 | 376 | 31.9 | 
| 202022 | 2020-05-25 | 815 | 584 | 39.6 | 
| 202023 | 2020-06-01 | 1056 | 815 | 29.6 | 
| 202301 | 2023-01-02 | 580 | 88 | 559.1 | 
| 202335 | 2023-08-28 | 129 | 83 | 55.4 | 

**Tiempo:** 153 ms

**Interpretación:** La regla de alerta identifica con precisión los momentos de expansión epidémica: seis semanas clave entre abril y junio de 2020 con incrementos sostenidos de entre el 30% y el 68% semanal, que marcaron el ascenso hacia la primera meseta. También detecta un repunte estacional a finales de agosto de 2023 (+55.4%). Cabe destacar que el salto del 559.1% en la semana `202301` corresponde a un **artefacto de corte de datos** (el salto cronológico entre el cierre del archivo 2020 y el inicio del archivo 2023), lo cual demuestra la importancia de contextualizar las alertas automáticas frente a la estructura de los datos.

## Q08. Los 3 municipios con más casos en cada mes de 2020

**Pregunta:** ¿Cómo se movió el foco geográfico de la epidemia durante el primer año?

**Por qué importa:** Muestra si el liderazgo cambia de municipio y cuándo; un total anual lo esconde.

**Técnicas:** Dos CTE, filtro de rango de fechas, RANK() con PARTITION BY, filtro sobre el ranking.

```sql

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

```

**Resultado:**

| mes | posicion | municipio | casos | 
| ----- | ----- | ----- | ----- | 
| 2020-03 | 1 | MORELIA | 21 | 
| 2020-03 | 2 | LÁZARO CÁRDENAS | 5 | 
| 2020-03 | 2 | URUAPAN | 5 | 
| 2020-04 | 1 | LÁZARO CÁRDENAS | 240 | 
| 2020-04 | 2 | MORELIA | 41 | 
| 2020-04 | 3 | URUAPAN | 18 | 
| 2020-05 | 1 | LÁZARO CÁRDENAS | 1143 | 
| 2020-05 | 2 | MORELIA | 231 | 
| 2020-05 | 3 | APATZINGÁN | 204 | 
| 2020-06 | 1 | LÁZARO CÁRDENAS | 890 | 
| 2020-06 | 2 | MORELIA | 662 | 
| 2020-06 | 3 | URUAPAN | 514 | 
| 2020-07 | 1 | MORELIA | 987 | 
| 2020-07 | 2 | LÁZARO CÁRDENAS | 662 | 
| 2020-07 | 3 | URUAPAN | 423 | 

*(30 filas; se muestran las primeras 15)*

**Tiempo:** 412 ms

**Interpretación:** El análisis mensual revela una dinámica geográfica en dos etapas que el acumulado anual oculta: aunque Morelia registró los primeros casos importados en marzo, el epicentro inicial de la transmisión comunitaria masiva en Michoacán ocurrió en la costa. Entre abril y junio de 2020, **Lázaro Cárdenas** lideró ampliamente los contagios estatales (alcanzando 1,143 casos en mayo, casi cinco veces más que Morelia). Posteriormente, en julio, el foco epidémico se desplazó hacia el centro del estado, donde Morelia retomó el primer lugar y Uruapan se consolidó en el tercer puesto.

## Q09. Gravedad según tipo de paciente

**Pregunta:** ¿Qué proporción de hospitalizados desarrolla neumonía, entra a UCI o se intuba?

**Por qué importa:** Dimensiona la carga hospitalaria. Los nulos (97/98/99 de la DGE) no suman, así que son cotas inferiores.

**Técnicas:** LEFT JOIN, COALESCE, SUM sobre columnas booleanas con NULL.

```sql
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

```

**Resultado:**

| tipo_paciente | confirmados | con_neumonia | intubados | en_uci | defunciones | 
| ----- | ----- | ----- | ----- | ----- | ----- | 
| AMBULATORIO | 36515 | 976 | NULL | NULL | 80 | 
| HOSPITALIZADO | 7658 | 5653 | 912 | 545 | 3488 | 

**Tiempo:** 362 ms

**Interpretación:** El 82.7% de los casos confirmados se manejó de forma ambulatoria con una letalidad mínima (0.22%, apenas 80 defunciones). En cambio, el 17.3% restante (7,658 pacientes) requirió hospitalización y concentró el **97.8% de todas las muertes** del estado (letalidad intrahospitalaria del 45.55%). Dentro de los hospitalizados, el 73.8% desarrolló neumonía, al menos el 11.9% requirió intubación endotraqueal y el 7.1% ingresó a UCI. El hecho de que las defunciones hospitalarias (3,488) superen ampliamente a los pacientes intubados (912) o en UCI (545) sugiere tanto subregistro en estas variables como una saturación de camas críticas durante los picos epidémicos.

## Q10. Días entre síntomas e ingreso, por año y tipo de paciente

**Pregunta:** ¿Cuánto tardan los pacientes en buscar atención, y llegan más tarde los que terminan hospitalizados?

**Por qué importa:** Un retraso largo suele asociarse a peor pronóstico y es un indicador de acceso a servicios.

**Técnicas:** DATEDIFF, AVG, MAX, JOIN a catálogo, GROUP BY de dos columnas.

```sql
SELECT YEAR(c.fecha_sintomas) AS anio,
       tp.nombre AS tipo_paciente,
       COUNT(*) AS confirmados,
       ROUND(AVG(DATEDIFF(c.fecha_ingreso, c.fecha_sintomas)), 1) AS dias_promedio,
       MAX(DATEDIFF(c.fecha_ingreso, c.fecha_sintomas)) AS dias_maximo
FROM v_caso_covid c
JOIN tipo_paciente tp ON tp.id = c.tipo_paciente_id
GROUP BY YEAR(c.fecha_sintomas), tp.id, tp.nombre
ORDER BY anio, tp.id;

```

**Resultado:**

| anio | tipo_paciente | confirmados | dias_promedio | dias_maximo | 
| ----- | ----- | ----- | ----- | ----- | 
| 2020 | AMBULATORIO | 28657 | 4.8 | 35 | 
| 2020 | HOSPITALIZADO | 7068 | 5.7 | 37 | 
| 2023 | AMBULATORIO | 7701 | 1.9 | 15 | 
| 2023 | HOSPITALIZADO | 528 | 2.7 | 14 | 
| 2024 | AMBULATORIO | 157 | 1.2 | 11 | 
| 2024 | HOSPITALIZADO | 62 | 2.4 | 10 | 

**Tiempo:** 279 ms

**Interpretación:** Se identifican dos patrones consistentes: primero, en todos los años analizados, **los pacientes que terminan hospitalizados tardan aproximadamente un día más** en acudir a recibir atención médica que los ambulatorios (5.7 frente a 4.8 días en 2020; 2.7 frente a 1.9 en 2023), lo que refleja que muchos esperaron en casa hasta desarrollar signos de alarma respiratoria. Segundo, el tiempo promedio de búsqueda de atención se redujo drásticamente a menos de la mitad entre 2020 y 2023-2024, impulsado por la disponibilidad de pruebas rápidas, menor temor al entorno hospitalario y una mayor cultura de detección temprana.

## Q11. Mediana de días entre síntomas y defunción, por año

**Pregunta:** ¿Cuánto tiempo transcurre típicamente entre el inicio de síntomas y la muerte?

**Por qué importa:** La mediana resiste a los casos extremos que distorsionan el promedio. MySQL no tiene función de mediana: se construye.

**Técnicas:** CTE, ROW_NUMBER y COUNT como funciones de ventana, selección de las filas centrales.

```sql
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

```

**Resultado:**

| anio | defunciones | mediana_dias | 
| ----- | ----- | ----- | 
| 2020 | 3463 | 12.0 | 
| 2023 | 98 | 9.0 | 
| 2024 | 7 | 7.0 | 

**Tiempo:** 115 ms

**Interpretación:** En 2020, el curso clínico típico de un caso fatal duraba casi dos semanas (mediana de 12.0 días desde el inicio de síntomas), reflejando el patrón clásico de deterioro inflamatorio hacia la segunda semana y el soporte vital prolongado en hospitalización. En 2023 y 2024 la mediana se acorta a 9.0 y 7.0 días respectivamente; esto no implica que el virus mate más rápido, sino que al haber caído drásticamente la mortalidad general, los pocos fallecimientos registrados ocurren en pacientes con comorbilidades extremadamente frágiles o que acudieron en etapas muy avanzadas de descompensación.

## Q12. Positividad mensual

**Pregunta:** ¿Qué porcentaje de las personas estudiadas resultó confirmada, mes a mes?

**Por qué importa:** Un aumento de casos con positividad estable refleja más pruebas; con positividad creciente, más transmisión.

**Técnicas:** GROUP BY sobre expresión, SUM(condición con IN), división segura, sin vista (usa toda la tabla caso).

```sql
SELECT DATE_FORMAT(fecha_sintomas, '%Y-%m') AS mes,
       COUNT(*) AS estudiados,
       SUM(clasificacion_covid_id IN (1, 2, 3)) AS confirmados,
       ROUND(100 * SUM(clasificacion_covid_id IN (1, 2, 3)) / COUNT(*), 1) AS positividad_pct
FROM caso
GROUP BY DATE_FORMAT(fecha_sintomas, '%Y-%m')
ORDER BY mes;

```

**Resultado:**

| mes | estudiados | confirmados | positividad_pct | 
| ----- | ----- | ----- | ----- | 
| 2020-01 | 244 | 0 | 0.0 | 
| 2020-02 | 232 | 0 | 0.0 | 
| 2020-03 | 907 | 43 | 4.7 | 
| 2020-04 | 2171 | 486 | 22.4 | 
| 2020-05 | 6154 | 2403 | 39.0 | 
| 2020-06 | 11134 | 4192 | 37.7 | 
| 2020-07 | 11409 | 4451 | 39.0 | 
| 2020-08 | 12528 | 6062 | 48.4 | 
| 2020-09 | 10463 | 4936 | 47.2 | 
| 2020-10 | 8580 | 3803 | 44.3 | 
| 2020-11 | 8419 | 3680 | 43.7 | 
| 2020-12 | 10524 | 5669 | 53.9 | 
| 2023-01 | 5737 | 2557 | 44.6 | 
| 2023-02 | 4370 | 1863 | 42.6 | 
| 2023-03 | 4125 | 1816 | 44.0 | 

*(28 filas; se muestran las primeras 15)*

**Tiempo:** 312 ms

**Interpretación:** La tasa de positividad demuestra que el incremento de casos en 2020 obedeció a una transmisión comunitaria real y desbordada, y no simplemente a una mayor aplicación de pruebas. Entre marzo y mayo, la positividad escaló del 4.7% al 39.0%, manteniéndose persistentemente alta durante todo el año y alcanzando un máximo del 53.9% en diciembre de 2020 (más de 1 de cada 2 personas estudiadas daba positivo). Asimismo, el nivel sostenido superior al 40% confirma que el muestreo estuvo fuertemente focalizado en pacientes sintomáticos (vigilancia centinela/hospitalaria), dejando fuera una proporción importante de contagios leves o asintomáticos.

## Q13. Letalidad por institución que atendió

**Pregunta:** ¿Hay diferencias de letalidad entre instituciones (IMSS, ISSSTE, SSA, privado...)?

**Por qué importa:** Orienta dónde se concentran los casos graves; no mide calidad de atención, porque cada institución recibe pacientes distintos.

**Técnicas:** LEFT JOIN, HAVING para descartar grupos pequeños, COALESCE.

```sql
SELECT COALESCE(s.nombre, 'NO ESPECIFICADO') AS institucion,
       COUNT(*) AS confirmados,
       SUM(c.fecha_defuncion IS NOT NULL) AS defunciones,
       ROUND(100 * SUM(c.fecha_defuncion IS NOT NULL) / COUNT(*), 2) AS letalidad_pct
FROM v_caso_covid c
LEFT JOIN sector s ON s.id = c.sector_id
GROUP BY s.id, s.nombre
HAVING COUNT(*) >= 50
ORDER BY confirmados DESC;

```

**Resultado:**

| institucion | confirmados | defunciones | letalidad_pct | 
| ----- | ----- | ----- | ----- | 
| SSA | 25148 | 1255 | 4.99 | 
| IMSS | 13115 | 1586 | 12.09 | 
| ISSSTE | 3219 | 477 | 14.82 | 
| PRIVADA | 1202 | 108 | 8.99 | 
| IMSS-BIENESTAR | 846 | 75 | 8.87 | 
| SEMAR | 374 | 45 | 12.03 | 
| MUNICIPAL | 150 | 0 | 0.00 | 
| SEDENA | 99 | 19 | 19.19 | 

**Tiempo:** 323 ms

**Interpretación:** La Secretaría de Salud estatal (SSA) absorbió el mayor volumen de diagnósticos (56.9% de los casos), pero registra una letalidad baja (4.99%) porque operó los módulos masivos de pruebas ambulatorias para población abierta. En cambio, las instituciones de seguridad social concentran la mayor carga de mortalidad: el IMSS registró el mayor número absoluto de defunciones (1,586, con 12.09% de letalidad), mientras que el ISSSTE (14.82%) y SEDENA (19.19%) presentan las tasas más elevadas, explicadas por el perfil demográfico de su derechohabiencia (mayor proporción de adultos mayores, jubilados y pacientes con enfermedades crónicas) y el envío directo a hospitalización de casos graves.

## Q14. Municipios de Michoacán sin ningún confirmado en 2020

**Pregunta:** ¿Qué municipios no aparecen en la vigilancia del primer año?

**Por qué importa:** Un municipio sin casos suele indicar falta de pruebas o de notificación, no ausencia de enfermedad.

**Técnicas:** NOT EXISTS (subconsulta correlacionada), JOIN dentro de la subconsulta.

```sql
SELECT m.clave, m.nombre
FROM municipio m
WHERE m.estado_id = 16
  AND NOT EXISTS (SELECT 1
                  FROM paciente p
                  JOIN v_caso_covid c ON c.paciente_id = p.id
                  WHERE p.municipio_id = m.id
                    AND c.fecha_sintomas >= '2020-01-01' AND c.fecha_sintomas < '2021-01-01')
ORDER BY m.nombre;

```

**Resultado:**

| clave | nombre | 
| ----- | ----- | 

**Tiempo:** 321 ms

**Interpretación:** La consulta devuelve **0 filas**, lo que confirma que la dispersión del virus en Michoacán fue total durante el primer año de la pandemia: los **113 municipios** del estado registraron al menos un caso confirmado de COVID-19 en 2020. Esto valida tanto la amplia penetración geográfica de la epidemia como la cobertura básica de la red de notificación epidemiológica estatal incluso en las localidades más apartadas.

## Q15. Letalidad según condición indígena

**Pregunta:** ¿Hay diferencias de letalidad entre población indígena y no indígena?

**Por qué importa:** Es una pregunta de equidad. Muchos registros no especifican la condición, así que se muestran por separado.

**Técnicas:** CASE sobre columna booleana con NULL, JOIN, GROUP BY sobre alias.

```sql
SELECT CASE p.es_indigena WHEN 1 THEN 'indígena' WHEN 0 THEN 'no indígena' ELSE 'no especificado' END AS grupo,
       COUNT(*) AS confirmados,
       SUM(c.fecha_defuncion IS NOT NULL) AS defunciones,
       ROUND(100 * SUM(c.fecha_defuncion IS NOT NULL) / COUNT(*), 2) AS letalidad_pct
FROM v_caso_covid c
JOIN paciente p ON p.id = c.paciente_id
GROUP BY grupo
ORDER BY confirmados DESC;

```

**Resultado:**

| grupo | confirmados | defunciones | letalidad_pct | 
| ----- | ----- | ----- | ----- | 
| no indígena | 42363 | 3404 | 8.04 | 
| no especificado | 1129 | 65 | 5.76 | 
| indígena | 681 | 99 | 14.54 | 

**Tiempo:** 342 ms

**Interpretación:** Se evidencia una marcada brecha de equidad en salud: la población indígena presenta una letalidad del **14.54%**, lo que equivale a un riesgo de morir **1.8 veces mayor** que el de la población no indígena (8.04%). Aunque el grupo indígena representa apenas el 1.54% de los casos confirmados (lo cual también sugiere subdiagnóstico y menor acceso a pruebas oportunas en comunidades originarias), quienes acceden al sistema de vigilancia llegan con cuadros significativamente más graves o enfrentan mayores barreras geográficas y socioeconómicas para recibir atención hospitalaria oportuna.

## Q16. Casos acumulados en 2020 de los 3 municipios con más casos

**Pregunta:** ¿Cómo creció la epidemia en cada uno de los municipios principales?

**Por qué importa:** La curva acumulada permite comparar ritmos de crecimiento entre municipios de tamaños distintos.

**Técnicas:** Tres CTE, JOIN contra una CTE con LIMIT, función de ventana SUM acumulada con PARTITION BY.

```sql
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

```

**Resultado:**

| municipio | semana_epi | casos | acumulado | 
| ----- | ----- | ----- | ----- | 
| LÁZARO CÁRDENAS | 202012 | 4 | 4 | 
| LÁZARO CÁRDENAS | 202014 | 11 | 15 | 
| LÁZARO CÁRDENAS | 202015 | 33 | 48 | 
| LÁZARO CÁRDENAS | 202016 | 50 | 98 | 
| LÁZARO CÁRDENAS | 202017 | 94 | 192 | 
| LÁZARO CÁRDENAS | 202018 | 125 | 317 | 
| LÁZARO CÁRDENAS | 202019 | 220 | 537 | 
| LÁZARO CÁRDENAS | 202020 | 282 | 819 | 
| LÁZARO CÁRDENAS | 202021 | 275 | 1094 | 
| LÁZARO CÁRDENAS | 202022 | 294 | 1388 | 
| LÁZARO CÁRDENAS | 202023 | 250 | 1638 | 
| LÁZARO CÁRDENAS | 202024 | 209 | 1847 | 
| LÁZARO CÁRDENAS | 202025 | 233 | 2080 | 
| LÁZARO CÁRDENAS | 202026 | 158 | 2238 | 
| LÁZARO CÁRDENAS | 202027 | 179 | 2417 | 

*(127 filas; se muestran las primeras 15)*

**Tiempo:** 933 ms

**Interpretación:** La curva semanal y acumulada de Lázaro Cárdenas ilustra la velocidad explosiva de un brote en una ciudad portuaria e industrial compacta: tras registrar sus primeros 4 casos en la semana 12, el municipio tardó apenas ocho semanas en superar los 1,000 casos acumulados (semana 21) y catorce semanas en rebasar los 2,400 (semana 27). El pico semanal se alcanzó muy temprano, entre las semanas 20 y 22 (con casi 300 contagios semanales), mostrando una pendiente mucho más empinada en el primer semestre de 2020 que la observada inicialmente en Morelia o Uruapan.

## Q17. Bitácora de cargas del ETL

**Pregunta:** ¿Qué se cargó, qué se rechazó y cuándo?

**Por qué importa:** Es la evidencia de calidad de los datos: toda fila descartada queda contada y con motivo (D-24).

**Técnicas:** Consulta de auditoría, división segura con NULLIF.

```sql
SELECT cg.id AS carga, cg.archivo, cg.estado, cg.inicio,
       cg.filas_leidas, cg.filas_en_filtro, cg.filas_cargadas,
       cg.filas_rechazadas, cg.filas_duplicadas,
       ROUND(100 * cg.filas_cargadas / NULLIF(cg.filas_en_filtro, 0), 2) AS pct_cargado
FROM etl_carga cg
ORDER BY cg.id;

```

**Resultado:**

| carga | archivo | estado | inicio | filas_leidas | filas_en_filtro | filas_cargadas | filas_rechazadas | filas_duplicadas | pct_cargado | 
| ----- | ----- | ----- | ----- | ----- | ----- | ----- | ----- | ----- | ----- | 
| 1 | COVID19MEXICO.csv | ok | 2026-12-04 20:23:28 | 1299091 | 25623 | 25623 | 0 | 0 | 100.00 | 
| 2 | COVID19MEXICO2020.csv | ok | 2026-12-04 20:28:47 | 3868396 | 82765 | 82765 | 0 | 0 | 100.00 | 

**Tiempo:** 14 ms

**Interpretación:** La auditoría confirma la integridad y trazabilidad completa del proceso ETL. De un universo nacional de **5,167,487 registros leídos** entre ambos archivos de la Dirección General de Epidemiología, el filtro geográfico para Michoacán aisló exactamente **108,388 registros estudiados** (25,623 del corte reciente y 82,765 del histórico 2020). El 100.00% de las filas filtradas se cargó exitosamente (`estado = ok`), con **cero rechazos por errores de esquema o integridad referencial y cero duplicados**, garantizando que todas las métricas analíticas posteriores operan sobre una base de datos limpia y consistente.

## Q18. Municipios con letalidad por encima del promedio estatal

**Pregunta:** ¿Qué municipios tienen una letalidad superior a la del conjunto?

**Por qué importa:** Señala dónde conviene revisar el acceso a atención. Se exigen 100 confirmados para evitar porcentajes inestables.

**Técnicas:** GROUP BY, HAVING con dos condiciones, subconsulta escalar dentro del HAVING.

```sql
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

```

**Resultado:**

| municipio | confirmados | defunciones | letalidad_pct | 
| ----- | ----- | ----- | ----- | 
| SALVADOR ESCALANTE | 113 | 26 | 23.01 | 
| TACÁMBARO | 377 | 64 | 16.98 | 
| PARACHO | 294 | 46 | 15.65 | 
| MÚGICA | 477 | 71 | 14.88 | 
| LA HUACANA | 212 | 31 | 14.62 | 
| BUENAVISTA | 125 | 17 | 13.60 | 
| CUITZEO | 194 | 26 | 13.40 | 
| LOS REYES | 267 | 35 | 13.11 | 
| TUXPAN | 121 | 15 | 12.40 | 
| ZINAPÉCUARO | 284 | 34 | 11.97 | 
| NUMARÁN | 111 | 13 | 11.71 | 
| ZACAPU | 657 | 76 | 11.57 | 
| TUZANTLA | 171 | 19 | 11.11 | 
| YURÉCUARO | 182 | 20 | 10.99 | 
| PURUÁNDIRO | 414 | 44 | 10.63 | 

*(26 filas; se muestran las primeras 15)*

**Tiempo:** 643 ms

**Interpretación:** Mientras grandes urbes como Morelia (donde se concentra la mayor oferta de pruebas ambulatorias) mantienen tasas de letalidad moderadas que reducen el promedio estatal (\~8.08%), **26 municipios** con al menos 100 casos superan dicho umbral, destacando localidades semiurbanas y rurales de la Meseta Purépecha, Tierra Caliente y el Bajío como **Salvador Escalante (23.01%)**, **Tacámbaro (16.98%)**, **Paracho (15.65%)** y **Múgica (14.88%)**. Esta elevada letalidad aparente responde a dos factores combinados: una menor disponibilidad de pruebas diagnósticas para casos leves (lo que reduce el denominador de confirmados) y mayores tiempos de traslado hacia hospitales de segundo o tercer nivel en las cabeceras regionales.
