# Sistema de vigilancia epidemiológica

Base de datos relacional en MySQL 8 para analizar casos notificados de enfermedades respiratorias (COVID-19 e influenza) con los datos abiertos reales de la Dirección General de Epidemiología: incidencia, letalidad y brotes por municipio y semana. Incluye un ETL con validación y una serie semanal lista para ajustar modelos tipo SIR.

Proyecto final de *Administración y manejo de bases de datos* (UMSNH).

## Inicio rápido

Requisitos: Docker y Docker Compose.

```bash
git clone https://github.com/Angel-Ramos-Rm/vigilancia-epidemiologica.git
cd vigilancia-epidemiologica
cp .env.example .env
docker compose up -d
```

Consola SQL:

```bash
make shell
```

Recargar todo desde cero (borra los datos):

```bash
make reset
```

## Cargar datos reales de la DGE

1. Descarga un archivo de cierre en [Bases históricas de la DGE](https://www.gob.mx/salud/documentos/datos-abiertos-bases-historicas-direccion-general-de-epidemiologia), descomprímelo en `datos/raw/`.
2. Carga solo Michoacán (clave `16`):

```bash
make venv
make etl-michoacan CSV=datos/raw/COVID19MEXICO2020.csv
```

Para todo el país: `.venv/bin/python etl/cargar_covid.py <archivo.csv> --entidad todos`.

El ETL imprime cuántas filas cargó, rechazó y duplicó, con el motivo. Volver a ejecutar el mismo archivo no duplica datos.

## Ajuste del modelo SIR

```bash
pip install numpy scipy matplotlib pymysql
python analisis/ajuste_sir.py --desde 202010 --hasta 202045
```

Ajusta β, la fracción de infecciones confirmadas (ρ) y los infecciosos iniciales sobre una ventana de semanas ISO, con γ y la población fijos. Imprime R₀, ρ y la bondad de ajuste, y guarda la gráfica en `analisis/ajuste_sir.png`. Elige ventanas que incluyan el pico de una ola, y revisa la sensibilidad a `--gamma` y `--s0` (D-30): R² no detecta un supuesto equivocado. Si la ventana arranca después de otra ola, baja `--s0` (por ejemplo 0.8).

## Estructura

```
sql/        scripts numerados; se ejecutan en orden al crear el contenedor
etl/        cargar_covid.py (extracción y staging) + transformar.sql (limpieza y carga)
datos/      catálogos oficiales en CSV y generador de sql/02_catalogos.sql
analisis/   ajuste del modelo SIR
consultas/  consultas documentadas y demos de transacciones (se ejecutan a mano)
tests/      pruebas de integridad
docs/       decisiones de diseño, diagrama ER, informe
```

## Documentación

- [Decisiones de diseño](docs/decisiones.md): qué se hizo, por qué y qué problemas aparecieron
- [Diagrama ER](docs/diagrama_er.md)

## Avance

- [x] Entorno Docker
- [x] Esquema v2 sobre datos reales y catálogos oficiales de la DGE
- [x] ETL con staging, validación, rechazos y transacción (probado con datos de muestra)
- [x] Vistas: enfermedad confirmada y serie semanal para SIR
- [x] Pruebas de integridad
- [x] Primera carga con archivos reales (Michoacán: 2020 y 2023-2024, 108,388 casos)
- [ ] Cargar 2021 y 2022 (segunda ola, Delta y Ómicron)
- [ ] Población (CONAPO) para calcular tasas
- [ ] Índices y optimización (`EXPLAIN` antes y después)
- [ ] Triggers, procedimientos y transacciones de aplicación
- [ ] Roles y permisos
- [ ] 15+ consultas documentadas
- [ ] Generador de datos sintéticos (modo demo, sin descargar nada)
- [x] Script de ajuste SIR (`analisis/ajuste_sir.py`), validado con una serie sintética
- [ ] Ajuste SIR sobre los datos reales
- [ ] Informe final

## Solución de problemas

**`permission denied while trying to connect to the docker API`**: tu usuario no está en el grupo `docker`.

```bash
sudo usermod -aG docker $USER && newgrp docker
```

**El contenedor se reinicia sin parar** (`docker logs vigilancia_mysql` dice *Database is uninitialized and password option is not specified*): falta el archivo `.env`.

```bash
cp .env.example .env && docker compose down -v && docker compose up -d
```

**`ERROR 1045: Access denied` justo después de `docker compose up`**: MySQL sigue inicializando (carga los catálogos). Espera a que esto imprima `listo`:

```bash
for i in $(seq 1 90); do docker exec vigilancia_mysql mysql -uangel -pangel123 vigilancia -e "SELECT 1 FROM etl_carga LIMIT 1" >/dev/null 2>&1 && echo listo && break; sleep 2; done
```

**Cambié algo en `sql/` y no pasa nada**: MySQL solo ejecuta `sql/` cuando el volumen está vacío. `make reset` recrea todo (borra los datos de la base).
