# Diagrama entidad-relación (v2)

```mermaid
erDiagram
    estado ||--o{ municipio : contiene
    municipio ||--o{ paciente : "es residencia de"
    estado ||--o{ paciente : "lugar de nacimiento"
    estado ||--o{ caso : "entidad de la unidad"
    municipio ||--o{ poblacion_municipio : tiene
    grupo_edad ||--o{ poblacion_municipio : clasifica
    paciente ||--o{ caso : presenta
    caso ||--o{ caso_comorbilidad : tiene
    comorbilidad ||--o{ caso_comorbilidad : clasifica
    origen ||--o{ caso : clasifica
    sector ||--o{ caso : atiende
    tipo_paciente ||--o{ caso : clasifica
    resultado_pcr ||--o{ caso : "resultado y coinfeccion"
    resultado_antigeno ||--o{ caso : clasifica
    clasificacion_covid ||--o{ caso : clasifica
    clasificacion_flu ||--o{ caso : clasifica
    etl_carga ||--o{ caso : "cargado por"
    etl_carga ||--o{ etl_rechazo : registra

    caso {
        int id PK
        varchar id_registro_origen UK
        int paciente_id FK
        date fecha_sintomas
        date fecha_ingreso
        date fecha_defuncion
        tinyint edad_anios
        boolean intubado
        boolean uci
        int carga_id FK
    }
    paciente {
        int id PK
        char sexo
        smallint municipio_id FK
        tinyint entidad_nac_id FK
        boolean es_indigena
    }
    bitacora_auditoria {
        bigint id PK
        datetime fecha_evento PK
        varchar tabla
        enum accion
        json datos_nuevos
    }
```

- `enfermedad` no se relaciona con `caso` por llave: la enfermedad confirmada se deriva en la vista `v_caso_enfermedad` (D-26).
- `stg_covid` es el área de paso del ETL y no forma parte del modelo.
- `bitacora_auditoria` no tiene relaciones: está particionada y MySQL no permite llaves foráneas en tablas particionadas (D-12).
