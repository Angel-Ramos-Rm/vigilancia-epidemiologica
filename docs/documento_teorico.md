# Justificación: Problemática y Contexto (*El Porqué*)

## Problemática en la Gestión de Datos Epidemiológicos Públicos

Los sistemas nacionales de vigilancia epidemiológica —en particular los registros abiertos publicados por la Dirección General de Epidemiología (DGE) de la Secretaría de Salud de México— constituyen una fuente crítica para la evaluación del riesgo sanitario, la asignación hospitalaria y la modelación demográfico-actuarial. No obstante, su distribución en archivos planos desnormalizados (`CSV` masivos de varios millones de registros) introduce severas limitaciones estructurales y metodológicas:

1. **Redundancia masiva y anomalías de actualización:** Cada episodio clínico repite atributos demográficos del paciente, catálogos geográficos, unidades médicas y banderas binarias de comorbilidad en una sola tabla plana. Esto multiplica el almacenamiento, degrada el desempeño de lectura y expone los datos a inconsistencias ante correcciones retrospectivas.
2. **Ausencia de integridad referencial y de dominio:** Los archivos planos carecen de restricciones declarativas (`PRIMARY KEY`, `FOREIGN KEY`, `CHECK`, `UNIQUE`), permitiendo códigos de catálogo inexistentes, fechas cronológicamente imposibles (por ejemplo, defunciones previas al inicio de síntomas) o duplicidad de folios de registro.
3. **Acoplamiento deficiente entre almacenamiento transaccional y modelación matemática:** Extraer series temporales consistentes para estimar parámetros epidemiológicos —como la tasa de transmisión $\beta$, la tasa de remoción $\gamma$ y el número reproductivo básico $R_0$ en modelos compartimentales SIR— requiere reglas de negocio auditables y cortes cohortales reproducibles que los archivos planos no garantizan por sí mismos.

## Contexto del Proyecto

Para resolver estas deficiencias, se diseñó e implementó un sistema integral de bases de datos relacionales sobre **MySQL 8.0.46** (desplegado en un entorno contenedorizado reproducible con Docker), orientado al análisis de cohortes epidemiológicas de residentes del estado de Michoacán (`entidad_res = 16`) correspondientes a los periodos 2020 y 2023–2024. A partir de una ingesta bruta de $5{,}167{,}487$ registros nacionales, el sistema depura, valida y consolida $108{,}388$ episodios clínicos estatales dentro de un esquema normalizado en Tercera Forma Normal (3FN).

---

# Objetivos e Impacto del Proyecto (*El Para Qué*)

## Objetivo General

Diseñar, formalizar e implementar una arquitectura de bases de datos relacionales en **Tercera Forma Normal (3FN)** con procesamiento **ETL transaccional**, optimización física mediante índices compuestos, control de acceso basado en roles (RBAC) y acoplamiento analítico hacia un modelo compartimental **SIR**, garantizando integridad absoluta, trazabilidad y reproducibilidad científica.

## Objetivos Específicos

1. **Formalizar el modelo lógico-relacional en 3FN:** Eliminar dependencias parciales y transitivas mediante la descomposición de los datos crudos en tablas maestras (`paciente`, `caso`), entidades asociativas de comorbilidades y catálogos normalizados.
2. **Garantizar la integridad de datos a nivel de motor:** Imponer restricciones declarativas (`CHECK`, `FOREIGN KEY`, `UNIQUE`) y disparadores (`TRIGGERS`) de validación y bitácora operativa (`auditoria_caso`).
3. **Implementar un pipeline ETL idempotente y transaccional:** Automatizar la extracción, filtrado estatal, limpieza de valores centinela (`97`, `98`, `99`), validación cronológica y carga atómica (`START TRANSACTION` / `COMMIT` / `ROLLBACK`).
4. **Optimizar el rendimiento de consultas analíticas:** Diseñar índices compuestos (`B+Tree`) alineados con las cláusulas `WHERE`, `JOIN` y `GROUP BY` de las consultas epidemiológicas (`Q01`–`Q18`).
5. **Vincular la base de datos con la modelación matemática (SIR):** Alimentar series temporales depuradas hacia un estimador numérico en Python para calibrar los parámetros $(\beta, \gamma, R_0)$ y cuantificar la dinámica epidémica.

## Impacto Técnico, Científico y Actuarial

* **Calidad y confiabilidad del dato:** Transforma un repositorio plano susceptible a errores en una fuente única de verdad (*Single Source of Truth*) verificada mediante pruebas automatizadas de integridad.
* **Eficiencia computacional:** Reduce drásticamente los tiempos de consulta y el volumen de escaneo en disco mediante particionamiento lógico, catálogos compactos e índices selectivos.
* **Aplicabilidad en Actuaría y Ciencia de Datos:** Proporciona insumos limpios y estratificados por edad, sexo y comorbilidades para el cálculo de tasas de letalidad, tablas de morbilidad/mortalidad y modelos estocásticos de riesgo sanitario.

---

# Fundamento Teórico y Metodología (*El Cómo*)

## Fundamento Lógico-Matemático del Modelo Relacional (3FN)

Sea $R(U)$ un esquema de relación sobre un conjunto finito de atributos $U$, y sea $\mathcal{F}$ un conjunto de dependencias funcionales $X \rightarrow Y$ con $X, Y \subseteq U$.

1. **Primera Forma Normal (1FN):** Todo atributo $A \in U$ toma valores estrictamente atómicos en su dominio $\text{Dom}(A)$, eliminando grupos repetitivos (como las múltiples columnas binarias de comorbilidades de la fuente DGE, que se normalizan en una relación muchos-a-muchos `caso_comorbilidad`).
2. **Segunda Forma Normal (2FN):** $R$ está en 1FN y todo atributo no primo $A \notin K$ depende funcionalmente de forma completa de cada llave candidata $K$ (no existe $K' \subset K$ tal que $K' \rightarrow A$).
3. **Tercera Forma Normal (3FN):** $R$ está en 2FN y ningún atributo no primo depende transitivamente de una llave candidata; formalmente, para toda dependencia funcional no trivial $X \rightarrow A$ en $\mathcal{F}^+$, se cumple que $X$ es superllave de $R$ o $A$ es un atributo primo.

En el diseño resultante:
* La entidad `paciente` encapsula los atributos intrínsecos del individuo (`id`, `sexo`, `entidad_nac_id`, etc.).
* La entidad `caso` registra cada episodio clínico (`id_registro`, `paciente_id`, `enfermedad_id`, `fecha_sintomas`, `fecha_ingreso`, `fecha_def`, `edad`, `clasificacion_covid_id`, `entidad_res_id`, `municipio_res_id`), manteniendo llaves foráneas hacia los catálogos oficiales.

## Fundamento Matemático del Modelo Compartimental SIR

A partir de las series agregadas extraídas desde MySQL (`entidad_res = 16`), se acopla un sistema dinámico determinista de ecuaciones diferenciales ordinarias (EDO) que particiona la población constante $N$ en tres compartimentos disjuntos: Susceptibles $S(t)$, Infectados activos $I(t)$ y Removidos/Recuperados $R(t)$, sujetos a la ley de conservación $S(t) + I(t) + R(t) = N$:

$$\frac{dS}{dt} = -\frac{\beta}{N} S(t) I(t), \qquad \frac{dI}{dt} = \frac{\beta}{N} S(t) I(t) - \gamma I(t), \qquad \frac{dR}{dt} = \gamma I(t)$$

* **Condiciones iniciales:** $(S(0), I(0), R(0)) = (S_0, I_0, R_0)$, donde $S_0 / N \approx 1$ representa la fracción inicial de población susceptible al inicio de la ventana epidémica.
* **Umbral epidémico y Número Reproductivo Básico ($R_0$):** Evaluando $\left.\frac{dI}{dt}\right|_{t=0} > 0$, el brote crece exponencialmente en su fase inicial si y solo si:
  $$R_e(0) = \frac{\beta}{\gamma} \cdot \frac{S_0}{N} > 1 \quad \xrightarrow{S_0 \approx N} \quad R_0 = \frac{\beta}{\gamma} > 1$$
* **Calibración paramétrica:** Los parámetros $(\hat{\beta}, \hat{\gamma})$ se estiman minimizando la suma de residuales al cuadrado entre las trayectorias numéricas integradas $I(t; \beta, \gamma)$ y las series empíricas depuradas en SQL:
  $$(\hat{\beta}, \hat{\gamma}) = \arg\min_{\beta, \gamma > 0} \sum_{t=1}^{T} \left( I_{\text{obs}}(t) - I_{\text{sim}}(t; \beta, \gamma) \right)^2$$

## Metodología Paso a Paso

La implementación completa del sistema sigue cinco fases reproducibles:

1. **Fase 1 — Infraestructura Aislada y Definición de Esquema (`sql/01_schema.sql` – `sql/02_catalogos.sql`):**
   * Despliegue de MySQL 8.0.46 mediante Docker Compose con almacenamiento persistente y parámetros de integridad estrictos (`STRICT_TRANS_TABLES`).
   * Creación de tablas normalizadas en 3FN, carga de catálogos oficiales (entidades, municipios, clasificación clínica, CIE-10) y definición de restricciones `CHECK` (rango de edad $[0, 120]$, sexo válido, orden cronológico `fecha_sintomas <= fecha_ingreso <= fecha_def`).

2. **Fase 2 — Pipeline ETL Transaccional (`etl/`):**
   * **Extracción y Staging:** Lectura por lotes de los $5{,}167{,}487$ registros crudos de la DGE hacia tablas temporales de aterrizaje.
   * **Transformación y Limpieza:** Filtrado por residencia en Michoacán (`entidad_res = 16`), homologación de fechas nulas (`9999-99-99` $\rightarrow$ `NULL`), decodificación de claves centinela (`97`, `98`, `99`) y normalización de comorbilidades.
   * **Carga Atómica:** Inserción ordenada (catálogos $\rightarrow$ `paciente` $\rightarrow$ `caso` $\rightarrow$ `caso_comorbilidad`) dentro de transacciones explícitas, consolidando $108{,}388$ episodios válidos.

3. **Fase 3 — Optimización, Automatización y Seguridad (`sql/03_vistas.sql` – `sql/06_roles.sql`):**
   * Creación de vistas analíticas pre-ensambladas para simplificar el consumo de reportes.
   * Implementación de índices compuestos sobre llaves foráneas y columnas de filtrado temporal (`fecha_sintomas`, `entidad_res_id`, `clasificacion_covid_id`), verificando planes de ejecución mediante `EXPLAIN`.
   * Programación de procedimientos almacenados y triggers de auditoría automática ante operaciones `INSERT`/`UPDATE`/`DELETE`, además de segregación de privilegios por roles (`rol_admin`, `rol_analista`, `rol_lectura`).

4. **Fase 4 — Verificación Formal de Integridad (`tests/pruebas_integridad.sql`):**
   * Ejecución de una batería de pruebas positivas y negativas dentro de una transacción revertida (`ROLLBACK`), verificando que el motor rechace explícitamente violaciones de dominio (`ERROR 3819`), duplicidad de llaves (`ERROR 1062`) e inconsistencias referenciales (`ERROR 1451` / `1452`), manteniendo cero registros huérfanos.

5. **Fase 5 — Explotación Analítica y Calibración SIR (`consultas/consultas.sql` y `analisis/`):**
   * Ejecución de 18 consultas epidemiológicas (`Q01`–`Q18`) sobre letalidad, distribución etaria, comorbilidades y curvas epidémicas semanales.
   * Extracción de series temporales hacia Python (`scipy` / `numpy`) para resolver numéricamente el sistema SIR, estimar $(\hat{\beta}, \hat{\gamma}, \hat{R}_0)$ y validar el ajuste contra los datos observados de Michoacán.
