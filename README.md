# Sistema de Vigilancia Epidemiológica y Modelado SIR (Michoacán)

Sistema de base de datos relacional en **MySQL 8.0** (desplegado sobre Docker) para la ingesta, validación, auditoría y consulta de los datos abiertos de enfermedades respiratorias (COVID-19 e influenza) de la Dirección General de Epidemiología (DGE), integrado con un módulo numérico en Python para el ajuste de modelos compartimentales **SIR**.

## Alcance del proyecto

* **Cobertura geográfica y temporal:** Registros de residentes en Michoacán (`entidad_res = 16`) correspondientes a los cierres oficiales de **2020** (`COVID19MEXICO2020.csv`) y **2023–2024** (`COVID19MEXICO.csv`), con un total de **108,388 personas estudiadas** y **44,173 casos confirmados de COVID-19**.
* **Modelado matemático:** Estimación de la tasa de transmisión ($\beta$), fracción de detección ($\rho$), infecciosos iniciales ($I_0$) y número reproductivo efectivo ($R_0$) por ventanas epidémicas sobre la vista semanal `v_serie_semanal` ($N = 4,748,846$, Censo INEGI 2020).
* **Extensibilidad:** La tabla `poblacion_municipio` queda definida en el esquema físico (`sql/01_schema.sql`) con integridad referencial completa para incorporar proyecciones demográficas y calcular tasas ajustadas por cada 100,000 habitantes en etapas posteriores.

## Estructura del repositorio

```text
vigilancia-epidemiologica/
├── analisis/
│   ├── ajuste_sir.py                  # Ajuste numérico del modelo SIR sobre v_serie_semanal
│   ├── requirements.txt               # Dependencias de modelado (numpy, scipy, matplotlib, pymysql)
│   ├── resultados_sir.md              # Tabla de sensibilidad de R0 y lectura epidemiológica (2020)
│   └── sir_2020_*.png                 # Gráficas de ajuste y sensibilidad por ola
├── consultas/
│   └── consultas.sql                  # 18 consultas analíticas (CTEs, ventanas, JOINs, subconsultas)
├── datos/
│   ├── catalogos/                     # Catálogos oficiales DGE en CSV (entidades, municipios, pruebas)
│   └── generar_catalogos_sql.py       # Generador de sql/02_catalogos.sql por lotes
├── docs/
│   ├── consultas_resultados.md        # Tiempos de ejecución, salidas e interpretaciones (Q01-Q18)
│   ├── decisiones.md                  # Bitácora de 30 decisiones de diseño y supuestos (D-01 a D-30)
│   ├── diagrama_er.md                 # Modelo entidad-relación documentado
│   ├── informe_vigilancia_epidemiologica.pdf # Documento teórico y metodológico 
│   └── optimizacion.md
├── etl/
│   ├── cargar_covid.py                # Extractor en streaming e invocador transaccional del ETL
│   ├── requirements.txt               # Dependencias del ETL (pymysql)
│   └── transformar.sql                # Validación, deduplicación y carga masiva desde stg_covid
├── sql/
│   ├── 01_schema.sql                  # 20 tablas en 3FN, restricciones CHECK/UNIQUE/FK y particiones
│   ├── 02_catalogos.sql               # 32 estados, 2,465 municipios y catálogos clínicos oficiales
│   ├── 03_vistas.sql                  # Vistas v_caso_enfermedad, v_caso_covid y v_serie_semanal
│   ├── 04_indices.sql                 # Índices secundarios evaluados con EXPLAIN
│   ├── 05_procedimientos_triggers.sql # Validación de fechas futuras, bitácora JSON y SPs atómicos
│   └── 06_roles.sql                   # Roles (admin, etl, capturista, analista) y privilegios
├── tests/
│   └── pruebas_integridad.sql         # Batería de pruebas negativas y de cascada con ROLLBACK
├── .env.example                       # Plantilla de variables de entorno para Docker y Python
├── docker-compose.yml                 # Servicio MySQL 8.0 enlazado a 127.0.0.1:3306
├── Makefile                           # Automatización de tareas para sistemas Unix
└── README.md
```

## Requisitos previos

* **Docker** y **Docker Compose** (v2 o superior).
* **Python 3.10+** con soporte para entornos virtuales (`venv`).
* **Archivos abiertos de la DGE** ubicados en `datos/` (`COVID19MEXICO2020.csv` y `COVID19MEXICO.csv`) si se desea reproducir la ingesta completa desde cero.

## Ejecución en Linux y macOS (zsh / bash)

En sistemas Unix el proyecto dispone de un `Makefile` que encapsula los comandos de Docker, rutas con separador `/` y el entorno virtual `.venv`.

### 1. Configuración e inicialización de la base de datos

```zsh
# Crear archivo de credenciales y levantar el contenedor MySQL 8.0
make setup
make up

# Crear entorno virtual e instalar dependencias de ETL y análisis
make venv
.venv/bin/pip install -r analisis/requirements.txt
```

Al levantarse por primera vez con el volumen vacío, MySQL ejecuta automáticamente los scripts en `sql/`. Si necesitas reaplicar manualmente los scripts SQL en orden alfabético:

```zsh
make schema
```

### 2. Regeneración de catálogos e ingesta ETL

```zsh
# (Opcional) Regenerar sql/02_catalogos.sql a partir de datos/catalogos/*.csv
make catalogos

# Cargar datos de Michoacán (entidad 16) de forma transaccional e idempotente
make etl-michoacan CSV=datos/COVID19MEXICO2020.csv
make etl-michoacan CSV=datos/COVID19MEXICO.csv
```

### 3. Utilidades de administración en Unix

```zsh
make shell   # Abrir consola interactiva mysql> dentro del contenedor
make down    # Detener el contenedor conservando los datos
make reset   # Eliminar volumen de datos y reconstruir la base desde cero
```

## Ejecución en Windows (PowerShell)

En Windows no se requiere `make`. Todos los scripts de Python utilizan `pathlib.Path` y resuelven rutas automáticamente, pero en **PowerShell** debe tenerse en cuenta que los entornos virtuales se activan desde `.venv\Scripts\` y que el operador de redirección `<` está reservado (se sustituye por `Get-Content ... | docker exec -i ...`).

### 1. Configuración e inicialización de la base de datos

```powershell
# Copiar variables de entorno (editar contraseñas si se desea)
if (-not (Test-Path .env)) { Copy-Item .env.example .env }

# Levantar el contenedor MySQL 8.0 en segundo plano
docker compose up -d

# Crear y activar entorno virtual de Python
python -m venv .venv
.\.venv\Scripts\Activate.ps1

# Instalar dependencias de ETL y análisis
pip install -r etl\requirements.txt -r analisis\requirements.txt
```

Para aplicar o reaplicar manualmente un script SQL desde PowerShell (cargando las variables de `.env`):

```powershell
Get-Content .env | ForEach-Object {
    if ($_ -match '^([^#][^=]+)=(.*)$') {
        [Environment]::SetEnvironmentVariable($matches[1].Trim(), $matches[2].Trim(), 'Process')
    }
}

Get-Content sql\05_procedimientos_triggers.sql -Raw | docker exec -i vigilancia_mysql mysql -u"$env:MYSQL_USER" -p"$env:MYSQL_PASSWORD" "$env:MYSQL_DATABASE"
```

### 2. Regeneración de catálogos e ingesta ETL

```powershell
# (Opcional) Regenerar sql\02_catalogos.sql
python datos\generar_catalogos_sql.py

# Cargar datos de Michoacán (entidad 16)
python etl\cargar_covid.py datos\COVID19MEXICO2020.csv --entidad 16
python etl\cargar_covid.py datos\COVID19MEXICO.csv --entidad 16
```

### 3. Utilidades de administración en Windows

```powershell
# Abrir consola interactiva mysql>
docker exec -it vigilancia_mysql mysql -u"$env:MYSQL_USER" -p"$env:MYSQL_PASSWORD" "$env:MYSQL_DATABASE"

# Detener contenedor conservando datos / reiniciar desde cero destruyendo volumen
docker compose down
docker compose down -v; docker compose up -d
```

## Pruebas de integridad y modelado SIR

Los siguientes comandos funcionan tanto en **Linux/macOS** (usando `/`) como en **Windows** (usando `\`) una vez activado el entorno virtual `.venv`.

### Pruebas automatizadas de restricciones

Ejecuta inserciones inválidas dentro de una transacción con `ROLLBACK` final para verificar códigos de error `CHECK` (`3819`), `UNIQUE` (`1062`), llaves foráneas (`1452`, `1451`) y borrado en cascada (`ON DELETE CASCADE`) sin alterar los registros reales:

```zsh
# Linux / macOS
source .env && docker exec -i vigilancia_mysql mysql -u"$MYSQL_USER" -p"$MYSQL_PASSWORD" --force "$MYSQL_DATABASE" < tests/pruebas_integridad.sql
```

```powershell
# Windows (PowerShell)
Get-Content tests\pruebas_integridad.sql -Raw | docker exec -i vigilancia_mysql mysql -u"$env:MYSQL_USER" -p"$env:MYSQL_PASSWORD" --force "$env:MYSQL_DATABASE"
```

### Ajuste del modelo compartimental SIR

```bash
# Ajuste base sobre la primera ola de 2020 (semanas ISO 202011 a 202026)
python analisis/ajuste_sir.py --desde 202011 --hasta 202026 --gamma 1.0 --salida analisis/sir_2020_A.png

# Análisis de sensibilidad sobre la segunda ola de 2020 asumiendo 85% de susceptibles iniciales
python analisis/ajuste_sir.py --desde 202027 --hasta 202046 --gamma 1.0 --s0 0.85 --salida analisis/sir_2020_B_s0.85.png
```

## Estado del proyecto

* [x] Entorno Docker (`MySQL 8.0` en `127.0.0.1:3306` con `utf8mb4`)
* [x] Esquema relacional en 3FN (`sql/01_schema.sql`), diagrama E-R (`docs/diagrama_er.md`) y catálogos oficiales (`sql/02_catalogos.sql`)
* [x] Pipeline ETL transaccional e idempotente con *staging* y bitácora de rechazos (`etl/`)
* [x] Vistas analíticas de enfermedad confirmada y serie semanal ISO (`sql/03_vistas.sql`)
* [x] Pruebas de integridad referencial y de dominio (`tests/pruebas_integridad.sql`)
* [x] Carga de datos reales de Michoacán: cohortes 2020 y 2023–2024 (108,388 registros)
* [x] Índices secundarios y medición de rendimiento con `EXPLAIN` (`sql/04_indices.sql`, `docs/optimizacion.md`)
* [x] Triggers de validación temporal y auditoría JSON, y procedimientos transaccionales (`sql/05_procedimientos_triggers.sql`)
* [x] Roles y privilegios por perfil de usuario (`sql/06_roles.sql`)
* [x] 18 consultas analíticas documentadas e interpretadas (`consultas/consultas.sql`, `docs/consultas_resultados.md`)
* [x] Script de ajuste numérico SIR (`analisis/ajuste_sir.py`) y análisis de sensibilidad sobre datos reales (`analisis/resultados_sir.md`)
* [x] Informe técnico final
