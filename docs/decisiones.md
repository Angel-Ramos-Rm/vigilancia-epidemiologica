# Registro de decisiones de diseño

Cada entrada responde: **qué problema había, qué alternativas se consideraron, qué se decidió y por qué**. Cuando surgió un problema real durante la implementación, se documenta con el mensaje de error y la solución.

| ID | Decisión |
|----|----------|
| D-01 | Motor: MySQL 8.0 en Docker |
| D-02 | Scripts SQL numerados |
| D-03 | Nombres en minúsculas, singular, snake_case |
| D-04 | Paciente anonimizado |
| D-05 | Geografía en dos niveles (estado, municipio) |
| D-06 | Población en tabla propia |
| D-07 | Catálogos separados |
| D-08 | ENUM para dominios cerrados y propios |
| D-09 | CHECK para coherencia de fechas y rangos |
| D-10 | Acciones de llaves foráneas |
| D-11 | Índices secundarios fuera del esquema base |
| D-12 | Particionamiento solo en la bitácora |
| D-13 | Codificación utf8mb4 |
| D-14 | Credenciales en `.env` |
| D-15 | Puerto ligado a 127.0.0.1 |
| D-16 | Datos reales de la DGE, en modo híbrido |
| D-17 | Un registro de la DGE es un caso notificado; `paciente` aparte |
| D-18 | Claves oficiales de la DGE como PK de catálogos |
| D-19 | Códigos "desconocido" pasan a NULL |
| D-20 | Tablas del diseño inicial que se eliminan |
| D-21 | `fecha_defuncion` en lugar de `estatus` |
| D-22 | Comorbilidades N:M, solo las positivas |
| D-23 | Un solo resultado de laboratorio para todos los años |
| D-24 | ETL en fases, transaccional e idempotente |
| D-25 | El ETL lee el encabezado |
| D-26 | Enfermedad confirmada derivada por vista |
| D-27 | Modo SQL estricto y `STR_TO_DATE` |
| D-28 | Varios NULL en `id_registro_origen` |
| D-29 | Healthcheck por TCP, no por socket |
| D-30 | Ajuste SIR sobre una ventana de la serie semanal |
| D-31 | Vista simple `v_caso_covid` para las consultas |
| D-32 | Índices medidos, no supuestos |
| D-33 | Datos sintéticos etiquetados y borrables |

---

### D-01: Motor MySQL 8.0 en Docker
- **Problema:** elegir motor para un proyecto que se evalúa con `START TRANSACTION`, optimización, vistas y particionamiento, y que además se publica en GitHub.
- **Alternativas:** SQLite (usado en prácticas anteriores), PostgreSQL, MySQL.
- **Decisión:** MySQL 8.0 ejecutado con Docker Compose.
- **Por qué:** la rúbrica usa la sintaxis de MySQL (`START TRANSACTION`), la versión 8 aporta funciones de ventana, CTE, `CHECK` reales, `EXPLAIN ANALYZE` y particionamiento. SQLite no tiene particionamiento ni roles. Docker hace que cualquiera reproduzca el entorno con `docker compose up -d`, sin instalar nada en su sistema.

### D-02: Scripts SQL numerados (`01_`, `02_`, ...)
- **Problema:** las tablas dependen unas de otras; ejecutar en desorden falla.
- **Decisión:** prefijo numérico en `sql/`: `01_schema`, `02_catalogos`, `03_vistas`; después irán `04_indices`, `05_procedimientos_triggers` y `06_roles`.
- **Por qué:** el contenedor de MySQL ejecuta en orden alfabético los archivos de `docker-entrypoint-initdb.d`; el número hace explícito y estable ese orden.
- **Detalle:** esa carga ocurre solo cuando el volumen está vacío. Para recargar: `make reset`.
- **Qué va fuera de `sql/`:** el ETL (`etl/`), los datos (`datos/`) y las consultas y demos de transacciones (`consultas/`), porque se ejecutan a mano. Todo `.sql` dentro de `sql/` se ejecuta automáticamente al crear la base.
### D-03: Minúsculas, singular, snake_case
- **Problema:** en Linux MySQL distingue mayúsculas en nombres de tabla (`lower_case_table_names=0`); en Windows y macOS no. Un script que funciona en una máquina puede fallar en otra.
- **Decisión:** todo en minúsculas y singular (`caso`, `paciente`).
- **Por qué:** portabilidad entre sistemas operativos y consultas más legibles.

### D-04: Paciente anonimizado
- **Problema:** los datos de salud son sensibles.
- **Decisión:** `paciente` no guarda nombre, CURP ni domicilio; solo sexo, municipio de residencia, entidad de nacimiento y condiciones demográficas (indígena, migrante, extranjero). Los datos de la DGE ya vienen anonimizados. La edad vive en `caso` (D-17).
- **Por qué:** minimiza el riesgo de reidentificación y basta para todos los análisis (edad, sexo, lugar). Además permite publicar el repositorio sin comprometer datos personales.
### D-05: Geografía en dos niveles
- **Decisión:** `estado` → `municipio`, con clave INEGI y `UNIQUE (estado_id, clave)`.
- **Por qué:** evita repetir el nombre del estado en cada municipio (3NF). La clave de municipio solo es única dentro de su estado, por eso la restricción es compuesta.

### D-06: Población en tabla propia
- **Problema:** calcular tasas por 100,000 habitantes necesita un denominador, y la población cambia cada año y difiere por edad y sexo.
- **Alternativas:** columna `poblacion` en `municipio`.
- **Decisión:** `poblacion_municipio (municipio_id, anio, grupo_edad_id, sexo)`.
- **Por qué:** una columna única quedaría desactualizada y no permitiría tasas por grupo de edad o sexo. La clave primaria compuesta evita duplicados.

### D-07: Catálogos separados
- **Decisión:** `enfermedad`, `grupo_edad`, `comorbilidad`, `origen`, `sector`, `tipo_paciente`, `resultado_pcr`, `resultado_antigeno`, `clasificacion_covid` y `clasificacion_flu` son tablas de catálogo.
- **Por qué:** 3NF. Cada nombre se guarda una sola vez, se corrige en un solo lugar y se pueden imponer `UNIQUE` (por ejemplo, sobre el código CIE-10).
### D-08: ENUM para dominios cerrados que controlamos nosotros
- **Alternativas:** tabla catálogo para cada dominio.
- **Decisión:** `ENUM` para `enfermedad.tipo`, `bitacora_auditoria.accion` y los estados internos del ETL (`etl_carga.estado`, `stg_covid.estado_fila`). Los dominios que publica la DGE son tablas de catálogo (D-18).
- **Por qué:** son pocos valores que define el propio proyecto; evita un JOIN y se valida solo. Los de la DGE pueden crecer (cambiaron en julio de 2024) y traen su propia clave. **Costo asumido:** agregar un valor a un `ENUM` requiere `ALTER TABLE`.
### D-09: CHECK para coherencia de fechas y rangos
- **Decisión:** en `caso`: `fecha_ingreso >= fecha_sintomas`, `fecha_defuncion >= fecha_sintomas` y `edad_anios <= 120`. Además `sexo IN ('M','F')`, superficie de municipio > 0 y id de estado entre 1 y 32.
- **Por qué:** la base rechaza datos imposibles sin depender de la aplicación. El ETL aplica las mismas reglas para decidir qué filas rechazar y registra el motivo (D-24).
- **Problema encontrado:** quise validar que ninguna fecha sea futura con `CHECK (fecha <= CURDATE())`. MySQL responde:
  `ERROR 3814: An expression of a check constraint 'c' contains disallowed function: curdate.`
  Las funciones no deterministas están prohibidas en `CHECK`.
- **Solución:** esa validación se hará con un `TRIGGER BEFORE INSERT/UPDATE` en `05_procedimientos_triggers.sql`.
### D-10: Acciones de llaves foráneas
- **Decisión:** `ON DELETE RESTRICT` hacia catálogos y de `caso` a `paciente`; `ON DELETE CASCADE` en `caso_comorbilidad` (desde `caso`) y en `poblacion_municipio` (desde `municipio`); `ON DELETE SET NULL` en `caso.carga_id`. `ON UPDATE CASCADE` en todas.
- **Por qué:** el historial epidemiológico no debe perderse por borrar un paciente o un catálogo por accidente (`RESTRICT`). Una comorbilidad no tiene sentido sin su caso (`CASCADE`). Si se borra el registro de una carga del ETL, los casos se conservan (`SET NULL`).
- **Verificación:** `tests/pruebas_integridad.sql` comprueba que borrar un paciente con casos falla con el error 1451 y que borrar un caso elimina sus comorbilidades.
### D-11: Índices secundarios fuera del esquema base
- **Decisión:** `01_schema.sql` solo tiene índices de PK, UNIQUE y FK; los demás irán en `04_indices.sql`.
- **Por qué:** la rúbrica pide mostrar el efecto de la optimización. Separarlos permite ejecutar `EXPLAIN` antes y después de crearlos y documentar la mejora.
### D-12: Particionamiento solo en la bitácora
- **Problema:** se planeaba particionar tablas grandes por año. Al probarlo en MySQL 8.0 aparecieron dos restricciones:
  - `ERROR 1506: Foreign keys are not yet supported in conjunction with partitioning`
  - `ERROR 1503: A PRIMARY KEY must include all columns in the table's partitioning function`
- **Alternativas:** particionar `caso` renunciando a sus FK y validando con triggers; o particionar solo una tabla sin FK.
- **Decisión:** se particiona únicamente `bitacora_auditoria` (sin FK, crece sin parar y se consulta por fecha). Su PK es `(id, fecha_evento)` para incluir la columna de partición. `caso` conserva sus llaves foráneas.
- **Por qué:** la integridad referencial pesa más que particionar una tabla que, con el volumen de este proyecto, no lo necesita. La bitácora es el caso natural: no necesita FK.
### D-13: utf8mb4
- **Decisión:** `utf8mb4` con colación `utf8mb4_0900_ai_ci`, fijada en el comando del servidor.
- **Por qué:** soporta acentos y ñ sin pérdida, y la colación insensible a acentos y mayúsculas facilita búsquedas por nombre de municipio.

### D-14: Credenciales en `.env`
- **Decisión:** `docker-compose.yml` lee variables de `.env`; el repositorio incluye `.env.example` y `.gitignore` excluye `.env`.
- **Por qué:** buena práctica al publicar en GitHub: las credenciales reales nunca se versionan. Los valores del ejemplo son solo para desarrollo local.

### D-15: Puerto ligado a 127.0.0.1
- **Decisión:** `127.0.0.1:3306:3306` en lugar de `3306:3306`.
- **Por qué:** con el segundo formato Docker expone la base a toda la red local. Con el primero solo es accesible desde la propia máquina.


---

# Versión 2: diseño sobre datos reales de la DGE

### D-16: Datos reales de la DGE, en modo híbrido
- **Problema:** datos inventados no demuestran que el diseño aguanta datos sucios, y no permiten ajustar un SIR a una ola real.
- **Decisión:** la carga principal es la base abierta de la Dirección General de Epidemiología (*Influenza, COVID-19 y otros virus respiratorios*, SISVER), empezando solo con Michoacán (entidad `16`). El generador sintético queda como modo demo liviano.
- **Por qué:** los archivos de cierre de 2020 (3,868,396 registros) y de abril de 2024 (1,299,091) tienen las mismas 40 columnas, así que un solo ETL sirve para ambos. Filtrar por entidad mantiene el desarrollo rápido; el mismo script carga todo el país con `--entidad todos`.
- **Límite declarado:** son casos *notificados*, y `ORIGEN = USMER` indica vigilancia centinela. No se interpretan como incidencia real.

### D-17: Un registro de la DGE es un caso notificado; `paciente` queda aparte
- **Problema:** el archivo no identifica personas: no hay forma de saber si dos registros son del mismo paciente. Además trae la **edad al momento del caso**, no la fecha de nacimiento.
- **Decisión:** `paciente` guarda lo que depende de la persona (sexo, residencia, lugar de nacimiento, condición indígena y migrante) y `caso` lo que depende del episodio, incluida `edad_anios`. Se elimina `fecha_nacimiento`.
- **Por qué:** con estos datos la relación es 1:1, pero el modelo permite 1:N (reinfecciones) si algún día existe identidad. La edad cambia con el tiempo, así que pertenece al caso (3NF).

### D-18: Claves oficiales de la DGE como llave primaria de los catálogos
- **Alternativas:** `AUTO_INCREMENT` con la clave oficial en otra columna.
- **Decisión:** `origen`, `sector`, `tipo_paciente`, `resultado_pcr`, `resultado_antigeno`, `clasificacion_*` usan la clave de la DGE como PK; `estado.id` es la clave INEGI numérica.
- **Por qué:** son catálogos oficiales y estables; el ETL traduce códigos con un simple `LEFT JOIN` sin tablas intermedias.

### D-19: Códigos "desconocido" pasan a NULL
- **Problema:** el archivo usa `97` (no aplica), `98` (se ignora) y `99` (no especificado) dentro de campos sí/no y catálogos.
- **Decisión:** en sí/no, sexo, origen, sector y tipo de paciente, 97/98/99 se guardan como `NULL`. Los códigos 97/98/99 **no se cargan** en esos catálogos, de modo que el `LEFT JOIN` los convierte en `NULL` solos. Excepción: en `resultado_pcr` y `resultado_antigeno` se conservan 997/998/999 y 97, porque "sin muestra" y "pendiente" son información.
- **Costo asumido:** se pierde la distinción entre "no aplica" y "se ignora".
- **Consecuencia en el esquema:** `paciente.sexo` y `municipio_id` admiten `NULL`. Una versión anterior tenía `CHECK sexo IN ('M','F')` con `NOT NULL`, que habría rechazado `sexo = 99`.

### D-20: Tablas del diseño inicial que se eliminan
- **Decisión:** se quitan `unidad_salud`, `tipo_unidad`, `prueba_laboratorio`, `hospitalizacion`, `vacuna` y `aplicacion_vacuna`.
- **Por qué:** el archivo no trae la CLUES de la unidad (solo sector y entidad), ni fechas de egreso, ni vacunación. Fabricar esas filas sería inventar datos. El resultado de PCR y antígeno es uno por caso, así que vive en `caso`; tipo de paciente, UCI e intubación son atributos del caso.
- **Reintroducción posible:** la vacunación se puede agregar con otra fuente (o sintética) sin tocar el resto.
- **Columnas del CSV que no se guardan:** `FECHA_ACTUALIZACION` (metadato del archivo), `TOMA_MUESTRA_*` (derivable: sin muestra = código 97 en el resultado) y `PAIS_NACIONALIDAD` / `PAIS_ORIGEN` (texto libre, poco valor analítico).

### D-21: `fecha_defuncion` en lugar de `estatus` y `fecha_resolucion`
- **Problema:** el archivo registra defunciones, pero no recuperaciones.
- **Decisión:** `caso.fecha_defuncion` (NULL si no hay). Los `CHECK` pasan a: ingreso >= síntomas, defunción >= síntomas, edad <= 120.
- **Por qué:** declarar "recuperado" a todo el que no murió sería afirmar algo que los datos no dicen.

### D-22: Comorbilidades como relación N:M, solo las positivas
- **Problema:** el CSV tiene 10 columnas sí/no (un grupo repetido, que viola 1FN).
- **Decisión:** catálogo `comorbilidad` más `caso_comorbilidad (caso_id, comorbilidad_id)`, con filas solo para los `1 = SÍ`.
- **Por qué:** agregar una comorbilidad no exige `ALTER TABLE`, y la tabla es mucho más chica porque casi todos los valores son "no". **Costo asumido:** ausencia significa "no" o "se ignora".

### D-23: Un solo resultado de laboratorio (`resultado_pcr`) para todos los años
- **Problema:** el paquete del 8 de julio de 2024 eliminó `RESULTADO_LAB` y lo reemplazó por `RESULTADO_PCR` y `RESULTADO_PCR_COINFECCION`.
- **Decisión:** los archivos viejos se traducen a los códigos de `resultado_pcr`: 1 → 34 (SARS-CoV-2), 2 → 5 (negativo), 3 → 999 (pendiente), 4 → 6 (muestra no adecuada), 97 → 997 (sin muestra).
- **Aproximación declarada:** "no positivo a SARS-CoV-2" se equipara a "negativo", porque los archivos viejos solo buscaban ese virus.

### D-24: ETL en fases, transaccional e idempotente
- **Decisión:** (1) Python lee el CSV por bloques y filtra; (2) copia cruda a `stg_covid` (todo texto); (3) `etl/transformar.sql` valida, rechaza, deduplica y llena el modelo. Todo ocurre en **una transacción**: si algo falla, `ROLLBACK` y la carga queda marcada `error` en `etl_carga`.
- **Por qué:** la copia cruda separa leer de limpiar; la transacción evita cargas a medias; `etl_carga` y `etl_rechazo` dejan evidencia de qué se cargó y qué se descartó y por qué; `caso.carga_id` da trazabilidad por fila. Re-ejecutar el mismo archivo no duplica nada porque `id_registro_origen` es `UNIQUE`.
- **Validaciones (con motivo registrado):** fechas inválidas, ingreso anterior a síntomas, defunción anterior a síntomas, edad fuera de 0-120, `id_registro` vacío o repetido.
- **Probado** con un CSV de muestra con todos esos casos límite: 11 filas leídas, 10 en el filtro, 4 cargadas, 5 rechazadas, 1 duplicada; al re-ejecutar, 0 casos nuevos.

### D-25: El ETL lee el encabezado, no asume posiciones
- **Problema:** además de `RESULTADO_LAB`, `CLASIFICACION_FINAL` pasó a `CLASIFICACION_FINAL_COVID` y apareció `CLASIFICACION_FINAL_FLU`.
- **Decisión:** el encabezado se normaliza (sin acentos, minúsculas) y se mapea por nombre; las columnas que faltan quedan en `NULL`. Si falta una columna obligatoria, el ETL se detiene.
- **Verificado** con un archivo en formato de julio de 2024.

### D-26: La enfermedad confirmada se deriva con una vista
- **Problema:** cada registro trae una clasificación COVID y otra de influenza, así que un caso puede estar confirmado para una, ninguna o ambas.
- **Decisión:** `v_caso_enfermedad` deriva la enfermedad (COVID-19: clasificación 1, 2 o 3; influenza: clasificación 3). No se guarda como tabla.
- **Por qué:** guardarla duplicaría un dato calculable y podría quedar inconsistente.

### D-27: Modo SQL estricto y `STR_TO_DATE`
- **Problema encontrado:** con fechas imposibles como `2020-02-31`, MySQL en modo estricto aborta toda la sentencia: `ERROR 1411: Incorrect datetime value: '2020-02-31' for function str_to_date`. Una sola fila mala tumbaba la carga completa.
- **Solución:** la sesión del ETL quita `STRICT_TRANS_TABLES` solo mientras corre. `STR_TO_DATE` devuelve `NULL`, esas filas se marcan `rechazada` con su motivo y el resto sigue. La base conserva el modo estricto para cualquier otro usuario.

### D-28: Varios `NULL` en `id_registro_origen`
- **Duda:** `UNIQUE (id_registro_origen)` ¿impediría insertar datos sintéticos, que no tienen ese ID?
- **Verificado:** MySQL permite múltiples `NULL` en una columna `UNIQUE`, así que los casos sintéticos conviven con los reales.

### D-29: Healthcheck por TCP, no por socket
- **Problema encontrado:** al crear el contenedor desde cero, el healthcheck marcó `healthy` y el comando siguiente falló con `ERROR 1045: Access denied for user 'angel'`. La imagen de MySQL arranca primero un servidor temporal, sin red, que crea el usuario y ejecuta los `.sql` de `sql/`; en el log pasaron unos 8 segundos entre la creación de la base y `ready for connections`. Con `-h localhost`, `mysqladmin ping` se conecta por socket y le responde "vivo" a ese servidor temporal, incluso con contraseña incorrecta (código de salida 0).
- **Solución:** `-h 127.0.0.1` fuerza TCP, y el servidor temporal no tiene red (`--skip-networking`), así que el ping falla (código 1) hasta que arranca el servidor definitivo.
- **Verificado:** ping por socket con contraseña incorrecta → 0; ping por TCP contra un servidor sin red → 1.
- **Lección:** para saber si el esquema ya está cargado, es más fiable una consulta real (`SELECT 1 FROM etl_carga`) que el estado del healthcheck.

### D-30: Ajuste SIR sobre una ventana de la serie semanal
- **Problema:** el SIR clásico supone población cerrada, β constante y observación completa. La serie real tiene varias olas, intervenciones y subregistro: en 2020 la letalidad cruda entre confirmados fue 9.7% en Michoacán, señal de que se confirmaban sobre todo casos graves.
- **Decisión:** ajustar una *ventana* de semanas (una ola) con β, ρ (fracción de infecciones que llega a confirmarse) e I₀ libres, y γ y N fijos. γ = 1 por semana por defecto (periodo infeccioso de 7 días, supuesto configurable con `--gamma`); N = 4,748,846 (INEGI, Censo 2020, Michoacán). Se ajusta sobre la raíz cuadrada de los conteos (estabiliza la varianza de datos de conteo), con cuatro arranques distintos.
- **Por qué:** con solo incidencia, β, γ y ρ no se identifican a la vez; fijar γ es lo habitual y ρ absorbe el subregistro. Por eso el R₀ resultante es un R₀ *efectivo condicionado a γ*, no un valor biológico.
- **Validación con datos sintéticos** (serie simulada con R₀ = 1.50, γ = 1.0, ρ = 0.015, I₀ = 20; 40 semanas, 41,351 casos): con γ correcto, el ajuste recuperó R₀ = 1.50, ρ = 0.0150 e I₀ = 21.
- **Hallazgos de la validación:**
  1. **R² no detecta un γ equivocado.** Con γ supuesto de 0.7, 1.4 y 2.0, R² se mantiene en 0.999 o más, pero R₀ se mueve a 1.73, 1.35 y 1.24. Por eso el informe debe dar R₀ como un rango para γ plausibles, no como un solo número.
  2. **Una ventana solo de crecimiento no identifica ρ.** Con 12 semanas de crecimiento se recupera R₀ (1.47), pero ρ sale 0.038 en lugar de 0.015. Hace falta que la ventana incluya el pico y el descenso.
- **Problema encontrado:** con algunos valores de γ, `least_squares` fallaba con `ValueError: Residuals are not finite in the initial point`. Al integrar, la diferencia de S entre semanas salía −1e-12 por error numérico y la raíz cuadrada devolvía NaN.
- **Solución:** recortar la incidencia del modelo a 0 antes de la raíz y descartar los puntos de arranque inviables.
- **Segundo problema, con datos reales (ola B de 2020, semanas 27 a 46):** el ajuste terminaba con `El ajuste no pudo arrancar con ningun punto inicial`.
- **Causa:** la ventana arranca a mitad de una ola (825 casos por semana). El valor inicial de I₀ (casos ÷ ρ₀ ÷ γ ≈ 55,000) quedaba por encima de su cota superior (1% de N ≈ 47,488), así que el arranque caía fuera de los límites y `least_squares` lanzaba `ValueError`. La corrección anterior capturaba esa excepción y mostraba un mensaje genérico, lo que ocultaba la causa.
- **Solución:** cota de I₀ subida a 20% de N, arranque recortado dentro de las cotas, y el mensaje de error ahora conserva la causa. Se agrega el parámetro fijo `--s0` (fracción susceptible al inicio de la ventana), porque una ola que empieza después de otra no parte de una población totalmente susceptible.
- **Validación:** serie sintética con ventana que arranca después del pico (semana 202030; S₀ real = 0.82, R₀ real = 1.50). Con S₀ = 1.0 salió R₀ = 1.30; con S₀ = 0.82, R₀ = 1.59. **R² fue 1.000 en ambos casos**, igual que con γ: la bondad de ajuste no distingue entre supuestos, así que S₀ también se reporta como rango.

### D-31: Vista simple `v_caso_covid` para las consultas
- **Problema:** `v_caso_enfermedad` (D-26) combina COVID e influenza con `UNION ALL`, y MySQL no puede fusionar una vista con `UNION` en la consulta: la materializa antes de filtrar. Las consultas sobre COVID no aprovecharían los índices de `caso`.
- **Decisión:** vista aparte `v_caso_covid` (`SELECT * FROM caso WHERE clasificacion_covid_id IN (1, 2, 3)`), que MySQL sí fusiona. `v_caso_enfermedad` se conserva para análisis multi-enfermedad.
- **Verificación:** los planes de Q06 y Q07 muestran `range idx_caso_clas_fecha` sobre la vista: la vista se fusionó y el índice se usó.

### D-32: Índices medidos, no supuestos
- **Problema:** agregar índices por intuición puede no ayudar, o incluso empeorar consultas. La rúbrica pide mostrar el efecto de la optimización.
- **Método:** `consultas/optimizar.py` mide cada consulta sin y con los índices de `sql/04_indices.sql`, alternándolos entre `INVISIBLE` y `VISIBLE` (MySQL 8) para no borrar nada. Mediana de 5 ejecuciones tras un calentamiento, más el plan de `EXPLAIN` y si la consulta usa realmente un índice nuevo. Resultado real en `docs/optimizacion.md`.
- **Decisión:** dos índices compuestos sobre `caso`: `(clasificacion_covid_id, fecha_sintomas)` y `(clasificacion_covid_id, fecha_defuncion)`.
- **Medido con datos sintéticos de 110 mil casos** (en un entorno distinto al tuyo; los tiempos reales salen de `docs/optimizacion.md`):
  - `(clasificacion_covid_id, fecha_sintomas)`: series semanales Q06 y Q07, de ~33 ms a ~17.5 ms (1.9x); el plan pasa de `ALL` a `range`.
  - `(clasificacion_covid_id, fecha_defuncion)`: Q11 de ~25 ms a ~4.5 ms (5.5x); Q04, Q05 y Q18 mejoran entre 5% y 15%.
- **Evaluados y descartados:**
  - Un índice solo sobre `fecha_sintomas`: no mejoró ninguna consulta.
  - Un índice cubriente `(clasificacion_covid_id, fecha_sintomas, paciente_id, fecha_defuncion, fecha_ingreso, tipo_paciente_id)`: aceleró Q01 unas 2.5 veces, pero **empeoró Q14 de ~4 ms a ~69 ms**. En el plan en árbol de Q14 con ese índice aparece un anti-join con bucles anidados por `fk_caso_paciente`; no determiné por qué el optimizador cambió de plan. Por eso se descartó.
- **Hallazgos de la medición:**
  1. **Un índice puede empeorar otra consulta** (Q14): hay que medir todas, no solo las que se quería acelerar.
  2. **Q02 tiene un plan inestable, independiente de los índices nuevos.** Tras `ANALYZE TABLE`, el optimizador eligió `ref fk_caso_paciente` (~290 ms) en 7 de 8 repeticiones y `ALL` (~115 ms) en una. Con una muestra de estadísticas 10 veces mayor, el plan lento se volvió estable en las 8. La pista `JOIN_ORDER(c, p, m)` no lo estabilizó. Causa no determinada. Por eso `optimizar.py` informa si la consulta usa un índice nuevo: una diferencia de tiempo sin eso no se atribuye al índice.
  3. **No se puede borrar el índice nuevo para volver al "antes".** Como empieza por `clasificacion_covid_id`, MySQL reemplaza el índice implícito de la llave foránea por el nuevo, y al intentar borrarlo responde `ERROR 1553: Cannot drop index ... needed in a foreign key constraint`. Por eso la comparación se hace con `INVISIBLE`.
