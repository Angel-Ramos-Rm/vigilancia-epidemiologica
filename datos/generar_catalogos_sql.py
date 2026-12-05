#!/usr/bin/env python3
"""Convierte los catalogos oficiales de la DGE (datos/catalogos/*.csv) en sql/02_catalogos.sql.

Reglas (ver docs/decisiones.md, D-18 y D-19):
  - Solo las 32 entidades reales; se descartan 36, 97, 98 y 99.
  - Se descartan los municipios con clave 999 (no especificado).
  - Las claves 99 de origen, sector y tipo_paciente no se cargan: en los casos se guardan como NULL.
  - Los resultados de laboratorio conservan 997/998/999 porque "sin muestra" y "pendiente" son informacion.
Uso:  python3 datos/generar_catalogos_sql.py
"""
import csv
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
CAT = RAIZ / "datos" / "catalogos"
SALIDA = RAIZ / "sql" / "02_catalogos.sql"


def leer(nombre):
    with open(CAT / f"{nombre}.csv", encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def q(texto):
    """Literal SQL entre comillas simples."""
    return "'" + str(texto).replace("\\", "\\\\").replace("'", "''") + "'"


def insertar(tabla, columnas, filas, lote=400):
    if not filas:
        return ""
    cab = f"INSERT INTO {tabla} ({', '.join(columnas)}) VALUES\n"
    partes = []
    for i in range(0, len(filas), lote):
        bloque = ",\n".join("  (" + ", ".join(f) + ")" for f in filas[i:i + lote])
        partes.append(cab + bloque + ";")
    return "\n".join(partes) + "\n"


def catalogo_simple(tabla, archivo, excluir=()):
    filas = [[r["clave"], q(r["descripcion"])] for r in leer(archivo) if r["clave"] not in excluir]
    return insertar(tabla, ["id", "nombre"], filas)


def main():
    out = ["-- =====================================================================",
           "-- 02_catalogos.sql  |  GENERADO por datos/generar_catalogos_sql.py. No editar a mano.",
           "-- Fuente: catalogos oficiales de la DGE (240708_Catalogos.xlsx).",
           "-- =====================================================================",
           "SET NAMES utf8mb4;\n"]

    ents = [r for r in leer("entidades") if 1 <= int(r["clave_entidad"]) <= 32]
    out.append("-- Estados")
    out.append(insertar("estado", ["id", "clave", "nombre"],
                        [[str(int(r["clave_entidad"])), q(r["clave_entidad"]), q(r["entidad"])] for r in ents]))

    validas = {r["clave_entidad"] for r in ents}
    muns = [r for r in leer("municipios") if r["clave_entidad"] in validas and r["clave_municipio"] != "999"]
    out.append("-- Municipios")
    out.append(insertar("municipio", ["estado_id", "clave", "nombre"],
                        [[str(int(r["clave_entidad"])), q(r["clave_municipio"]), q(r["municipio"])] for r in muns]))

    out.append("-- Catalogos de la DGE")
    out.append(catalogo_simple("origen", "origen", excluir={"99"}))
    out.append(catalogo_simple("sector", "sector", excluir={"99"}))
    out.append(catalogo_simple("tipo_paciente", "tipo_paciente", excluir={"99"}))
    out.append(catalogo_simple("resultado_pcr", "resultado_pcr"))
    out.append(catalogo_simple("resultado_antigeno", "resultado_antigeno"))
    for tabla, archivo in (("clasificacion_covid", "clasificacion_final_covid"),
                           ("clasificacion_flu", "clasificacion_final_flu")):
        filas = [[r["clave"], q(r["clasificacion"]), q(r["descripcion"])] for r in leer(archivo)]
        out.append(insertar(tabla, ["id", "nombre", "descripcion"], filas))

    out.append("""-- Catalogos propios del proyecto
INSERT INTO comorbilidad (id, nombre) VALUES
  (1,'DIABETES'),(2,'EPOC'),(3,'ASMA'),(4,'INMUNOSUPRESION'),(5,'HIPERTENSION'),
  (6,'CARDIOVASCULAR'),(7,'OBESIDAD'),(8,'RENAL CRONICA'),(9,'TABAQUISMO'),(10,'OTRAS');

INSERT INTO grupo_edad (etiqueta, edad_min, edad_max) VALUES
  ('0-4',0,4),('5-14',5,14),('15-24',15,24),('25-44',25,44),('45-64',45,64),('65+',65,120);

INSERT INTO enfermedad (nombre, cie10, tipo, es_notificable) VALUES
  ('COVID-19','U07.1','infecciosa',TRUE),
  ('Influenza','J10','infecciosa',TRUE);
""")
    SALIDA.write_text("\n".join(out), encoding="utf-8")
    print(f"{SALIDA.relative_to(RAIZ)}: {len(ents)} estados, {len(muns)} municipios")


if __name__ == "__main__":
    main()
