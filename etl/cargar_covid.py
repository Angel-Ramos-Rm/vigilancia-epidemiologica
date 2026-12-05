#!/usr/bin/env python3
"""ETL de los datos abiertos de la DGE (COVID-19 / virus respiratorios) hacia MySQL.

Fases:
  1. Extraer: lee el CSV por bloques, normaliza el encabezado y filtra por entidad de residencia.
  2. Cargar a staging (stg_covid): copia cruda, todo texto.
  3. Transformar y cargar (etl/transformar.sql): valida, rechaza, deduplica y llena el modelo.
Todo despues de crear el registro en etl_carga ocurre en UNA transaccion: si algo falla, ROLLBACK.

Uso:
  python3 etl/cargar_covid.py datos/raw/COVID19MEXICO.csv                # solo Michoacan (16)
  python3 etl/cargar_covid.py datos/raw/COVID19MEXICO2020.csv --entidad todos
Conexion: variables MYSQL_HOST, MYSQL_PORT, MYSQL_USER, MYSQL_PASSWORD, MYSQL_DATABASE
(se leen de .env si existe).
"""
import argparse
import csv
import os
import sys
import unicodedata
from pathlib import Path

import pymysql

RAIZ = Path(__file__).resolve().parent.parent

# Columnas de staging (en minusculas), en el orden en que se insertan.
COLUMNAS = [
    "id_registro", "origen", "sector", "entidad_um", "sexo", "entidad_nac", "entidad_res",
    "municipio_res", "tipo_paciente", "fecha_ingreso", "fecha_sintomas", "fecha_def",
    "intubado", "neumonia", "edad", "nacionalidad", "embarazo", "habla_lengua_indig", "indigena",
    "diabetes", "epoc", "asma", "inmusupr", "hipertension", "otra_com", "cardiovascular",
    "obesidad", "renal_cronica", "tabaquismo", "otro_caso", "resultado_lab", "resultado_pcr",
    "resultado_pcr_coinfeccion", "resultado_antigeno", "clasificacion_final_covid",
    "clasificacion_final_flu", "migrante", "uci",
]
# Nombres que cambiaron en el paquete del 8 de julio de 2024 (ver D-25).
RENOMBRES = {"clasificacion_final": "clasificacion_final_covid"}
# Columnas que existen en los archivos pero que el modelo no guarda (ver D-20).
IGNORADAS = {"fecha_actualizacion", "toma_muestra_lab", "toma_muestra_antigeno",
             "pais_nacionalidad", "pais_origen"}
OBLIGATORIAS = {"id_registro", "fecha_ingreso", "fecha_sintomas", "edad", "entidad_res"}


def normalizar(nombre):
    """'CLASIFICACION FINAL' / 'CLASIFICACIÓN_FINAL' -> 'clasificacion_final'."""
    s = unicodedata.normalize("NFKD", nombre.strip().lstrip("\ufeff"))
    s = "".join(c for c in s if not unicodedata.combining(c))
    return s.lower().replace(" ", "_")


def leer_env():
    ruta = RAIZ / ".env"
    if ruta.exists():
        for linea in ruta.read_text(encoding="utf-8").splitlines():
            linea = linea.strip()
            if linea and not linea.startswith("#") and "=" in linea:
                k, v = linea.split("=", 1)
                os.environ.setdefault(k.strip(), v.strip())


def conectar():
    leer_env()
    return pymysql.connect(
        host=os.getenv("MYSQL_HOST", "127.0.0.1"),
        port=int(os.getenv("MYSQL_PORT", "3306")),
        user=os.getenv("MYSQL_USER", "angel"),
        password=os.getenv("MYSQL_PASSWORD", ""),
        database=os.getenv("MYSQL_DATABASE", "vigilancia"),
        unix_socket=os.getenv("MYSQL_SOCKET") or None,
        charset="utf8mb4", autocommit=False,
    )


def sentencias(sql):
    """Separa el .sql en sentencias (punto y coma al final de linea; ignora comentarios)."""
    limpio = "\n".join(l for l in sql.splitlines() if not l.strip().startswith("--"))
    return [s.strip() for s in limpio.split(";\n") + [""] if s.strip().rstrip(";")]


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("archivo", type=Path)
    ap.add_argument("--entidad", default="16", help="clave de entidad de residencia (01-32) o 'todos'")
    ap.add_argument("--lote", type=int, default=5000)
    ap.add_argument("--conservar-staging", action="store_true")
    args = ap.parse_args()

    entidad = None if args.entidad.lower() == "todos" else args.entidad.zfill(2)

    # --- encabezado ---------------------------------------------------------------
    f = open(args.archivo, encoding="utf-8-sig", newline="")
    lector = csv.reader(f)
    encabezado = [RENOMBRES.get(normalizar(c), normalizar(c)) for c in next(lector)]
    desconocidas = [c for c in encabezado if c not in COLUMNAS and c not in IGNORADAS]
    if desconocidas:
        print(f"AVISO: columnas no reconocidas (se ignoran): {desconocidas}")
    faltan = OBLIGATORIAS - set(encabezado)
    if faltan:
        sys.exit(f"ERROR: faltan columnas obligatorias en el CSV: {sorted(faltan)}")
    posicion = {c: encabezado.index(c) for c in COLUMNAS if c in encabezado}
    i_ent = posicion["entidad_res"]

    conn = conectar()
    cur = conn.cursor()
    cur.execute("INSERT INTO etl_carga (archivo, entidad_filtro) VALUES (%s, %s)", (args.archivo.name, entidad))
    carga = cur.lastrowid
    conn.commit()
    print(f"Carga #{carga}: {args.archivo.name} | entidad: {entidad or 'todas'}")

    try:
        # En modo estricto, STR_TO_DATE con una fecha imposible aborta la sentencia entera en
        # lugar de devolver NULL. Aqui queremos NULL para poder rechazar solo esa fila (D-27).
        cur.execute("SET SESSION sql_mode = REPLACE(REPLACE(@@sql_mode,'STRICT_TRANS_TABLES',''),'STRICT_ALL_TABLES','')")

        # --- extraer + cargar a staging ------------------------------------------
        sql_ins = (f"INSERT INTO stg_covid (carga_id, {', '.join(COLUMNAS)}) "
                   f"VALUES ({', '.join(['%s'] * (len(COLUMNAS) + 1))})")
        leidas = en_filtro = 0
        lote = []
        for fila in lector:
            if not fila:
                continue
            leidas += 1
            valor_ent = fila[i_ent].strip() if i_ent < len(fila) else ""
            if entidad and valor_ent != entidad:
                continue
            en_filtro += 1
            reg = [carga]
            for c in COLUMNAS:
                j = posicion.get(c)
                v = fila[j].strip() if j is not None and j < len(fila) else ""
                reg.append(v if v != "" else None)
            lote.append(reg)
            if len(lote) >= args.lote:
                cur.executemany(sql_ins, lote)
                lote = []
            if leidas % 500000 == 0:
                print(f"  ... {leidas:,} filas leidas, {en_filtro:,} en el filtro")
        if lote:
            cur.executemany(sql_ins, lote)
        f.close()
        print(f"Extraccion: {leidas:,} filas leidas, {en_filtro:,} en el filtro")

        # --- transformar y cargar -------------------------------------------------
        cur.execute("SET @carga = %s", (carga,))
        for s in sentencias((RAIZ / "etl" / "transformar.sql").read_text(encoding="utf-8")):
            cur.execute(s)

        cur.execute("SELECT estado_fila, COUNT(*) FROM stg_covid WHERE carga_id = %s GROUP BY estado_fila", (carga,))
        res = dict(cur.fetchall())
        cargadas, rechazadas, duplicadas = (int(res.get(k, 0)) for k in ("cargada", "rechazada", "duplicada"))
        cur.execute("""UPDATE etl_carga SET fin = NOW(), estado = 'ok', filas_leidas = %s, filas_en_filtro = %s,
                       filas_cargadas = %s, filas_rechazadas = %s, filas_duplicadas = %s WHERE id = %s""",
                    (leidas, en_filtro, cargadas, rechazadas, duplicadas, carga))
        if not args.conservar_staging:
            cur.execute("DELETE FROM stg_covid WHERE carga_id = %s", (carga,))
        conn.commit()

        print(f"\nResultado de la carga #{carga}")
        print(f"  cargadas:   {cargadas:,}")
        print(f"  rechazadas: {rechazadas:,}")
        print(f"  duplicadas: {duplicadas:,}")
        cur.execute("SELECT motivo, COUNT(*) FROM etl_rechazo WHERE carga_id = %s GROUP BY motivo ORDER BY 2 DESC", (carga,))
        for motivo, n in cur.fetchall():
            print(f"    - {motivo}: {n:,}")

    except Exception as e:
        conn.rollback()
        cur.execute("UPDATE etl_carga SET fin = NOW(), estado = 'error', mensaje = %s WHERE id = %s", (str(e)[:2000], carga))
        conn.commit()
        print(f"ERROR: {e}\nSe hizo ROLLBACK; la carga #{carga} quedo marcada como 'error'.", file=sys.stderr)
        sys.exit(1)
    finally:
        conn.close()


if __name__ == "__main__":
    main()
