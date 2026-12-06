.RECIPEPREFIX = >
-include .env
export

MYSQL_EXEC = docker exec -i vigilancia_mysql mysql -u$(MYSQL_USER) -p$(MYSQL_PASSWORD) $(MYSQL_DATABASE)

.PHONY: setup up down reset shell schema

setup:        ## crea .env a partir del ejemplo
> cp -n .env.example .env

up:           ## enciende MySQL (carga sql/ solo la primera vez)
> docker compose up -d

down:         ## apaga (conserva datos)
> docker compose down

reset:        ## borra TODO y recarga sql/ desde cero
> docker compose down -v && docker compose up -d

shell:        ## consola SQL
> docker exec -it vigilancia_mysql mysql -u$(MYSQL_USER) -p$(MYSQL_PASSWORD) $(MYSQL_DATABASE)

schema:       ## re-ejecuta todos los .sql en orden sobre un contenedor ya creado
> for f in sql/*.sql; do echo ">> $$f"; $(MYSQL_EXEC) < $$f || exit 1; done

.PHONY: venv catalogos etl-michoacan

venv:         ## entorno de Python para el ETL
> python3 -m venv .venv && .venv/bin/pip install -q -r etl/requirements.txt

catalogos:    ## regenera sql/02_catalogos.sql desde datos/catalogos/*.csv
> python3 datos/generar_catalogos_sql.py

etl-michoacan: ## carga un CSV de la DGE solo de Michoacan: make etl-michoacan CSV=datos/raw/COVID19MEXICO.csv
> .venv/bin/python etl/cargar_covid.py $(CSV) --entidad 16

.PHONY: consultas optimizar

consultas:    ## ejecuta las 18 consultas y escribe docs/consultas_resultados.md
> .venv/bin/python consultas/ejecutar.py

optimizar:    ## mide con y sin indices y escribe docs/optimizacion.md
> .venv/bin/python consultas/optimizar.py
