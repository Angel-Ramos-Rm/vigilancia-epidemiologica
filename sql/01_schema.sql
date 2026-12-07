-- =====================================================================
-- 01_schema.sql (v2)  |  Vigilancia epidemiologica  |  MySQL 8.0
-- Disenado sobre los datos abiertos de la DGE (COVID-19 / virus
-- respiratorios, SISVER). Ver docs/decisiones.md (D-16 en adelante).
-- Orden: geografia -> demografia -> catalogos -> entidades/hechos ->
--        trazabilidad ETL -> staging -> bitacora.
-- =====================================================================
SET NAMES utf8mb4;

-- ---------------------------------------------------------------------
-- 1. GEOGRAFIA
-- ---------------------------------------------------------------------
CREATE TABLE estado (
    id     TINYINT UNSIGNED NOT NULL COMMENT 'Igual a la clave INEGI numerica (1-32)',
    clave  CHAR(2)          NOT NULL COMMENT 'Clave INEGI de 2 digitos',
    nombre VARCHAR(60)      NOT NULL,
    CONSTRAINT pk_estado        PRIMARY KEY (id),
    CONSTRAINT uq_estado_clave  UNIQUE (clave),
    CONSTRAINT uq_estado_nombre UNIQUE (nombre),
    CONSTRAINT chk_estado_id    CHECK (id BETWEEN 1 AND 32)
) ENGINE=InnoDB COMMENT='Entidades federativas (catalogo DGE/INEGI, solo las 32 reales)';

CREATE TABLE municipio (
    id             SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    estado_id      TINYINT UNSIGNED  NOT NULL,
    clave          CHAR(3)           NOT NULL COMMENT 'Clave INEGI de 3 digitos, unica dentro del estado',
    nombre         VARCHAR(100)      NOT NULL,
    superficie_km2 DECIMAL(10,2)     NULL COMMENT 'No viene en el catalogo de la DGE; se puede completar con INEGI',
    CONSTRAINT pk_municipio        PRIMARY KEY (id),
    CONSTRAINT uq_municipio_clave  UNIQUE (estado_id, clave),
    CONSTRAINT fk_municipio_estado FOREIGN KEY (estado_id) REFERENCES estado (id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT chk_municipio_superficie CHECK (superficie_km2 IS NULL OR superficie_km2 > 0)
) ENGINE=InnoDB COMMENT='Municipios de Mexico (catalogo DGE/INEGI)';

-- ---------------------------------------------------------------------
-- 2. DEMOGRAFIA (denominador de las tasas)
-- ---------------------------------------------------------------------
CREATE TABLE grupo_edad (
    id       TINYINT UNSIGNED NOT NULL AUTO_INCREMENT,
    etiqueta VARCHAR(10)      NOT NULL,
    edad_min TINYINT UNSIGNED NOT NULL,
    edad_max TINYINT UNSIGNED NOT NULL,
    CONSTRAINT pk_grupo_edad PRIMARY KEY (id),
    CONSTRAINT uq_grupo_edad_etiqueta UNIQUE (etiqueta),
    CONSTRAINT chk_grupo_edad_rango CHECK (edad_max >= edad_min)
) ENGINE=InnoDB COMMENT='Grupos de edad para tasas';

CREATE TABLE poblacion_municipio (
    municipio_id  SMALLINT UNSIGNED NOT NULL,
    anio          SMALLINT UNSIGNED NOT NULL,
    grupo_edad_id TINYINT UNSIGNED  NOT NULL,
    sexo          CHAR(1)           NOT NULL,
    poblacion     INT UNSIGNED      NOT NULL,
    CONSTRAINT pk_poblacion_municipio PRIMARY KEY (municipio_id, anio, grupo_edad_id, sexo),
    CONSTRAINT fk_poblacion_municipio FOREIGN KEY (municipio_id) REFERENCES municipio (id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_poblacion_grupo FOREIGN KEY (grupo_edad_id) REFERENCES grupo_edad (id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT chk_poblacion_sexo CHECK (sexo IN ('M','F')),
    CONSTRAINT chk_poblacion_anio CHECK (anio BETWEEN 1990 AND 2100)
) ENGINE=InnoDB COMMENT='Poblacion por municipio, anio, grupo de edad y sexo (CONAPO, se carga aparte)';

-- ---------------------------------------------------------------------
-- 3. CATALOGOS (claves oficiales de la DGE como PK, ver D-18)
-- ---------------------------------------------------------------------
CREATE TABLE origen (
    id     SMALLINT UNSIGNED NOT NULL,
    nombre VARCHAR(60)       NOT NULL,
    CONSTRAINT pk_origen PRIMARY KEY (id),
    CONSTRAINT uq_origen_nombre UNIQUE (nombre)
) ENGINE=InnoDB COMMENT='USMER (vigilancia centinela) o fuera de USMER';

CREATE TABLE sector (
    id     SMALLINT UNSIGNED NOT NULL,
    nombre VARCHAR(60)       NOT NULL,
    CONSTRAINT pk_sector PRIMARY KEY (id),
    CONSTRAINT uq_sector_nombre UNIQUE (nombre)
) ENGINE=InnoDB COMMENT='Institucion del Sistema Nacional de Salud que dio la atencion';

CREATE TABLE tipo_paciente (
    id     SMALLINT UNSIGNED NOT NULL,
    nombre VARCHAR(30)       NOT NULL,
    CONSTRAINT pk_tipo_paciente PRIMARY KEY (id),
    CONSTRAINT uq_tipo_paciente_nombre UNIQUE (nombre)
) ENGINE=InnoDB COMMENT='Ambulatorio u hospitalizado';

CREATE TABLE resultado_pcr (
    id     SMALLINT UNSIGNED NOT NULL,
    nombre VARCHAR(80)       NOT NULL,
    CONSTRAINT pk_resultado_pcr PRIMARY KEY (id),
    CONSTRAINT uq_resultado_pcr_nombre UNIQUE (nombre)
) ENGINE=InnoDB COMMENT='Virus identificado por PCR u otro resultado de la muestra';

CREATE TABLE resultado_antigeno (
    id     SMALLINT UNSIGNED NOT NULL,
    nombre VARCHAR(60)       NOT NULL,
    CONSTRAINT pk_resultado_antigeno PRIMARY KEY (id),
    CONSTRAINT uq_resultado_antigeno_nombre UNIQUE (nombre)
) ENGINE=InnoDB COMMENT='Resultado de la prueba de antigeno';

CREATE TABLE clasificacion_covid (
    id          SMALLINT UNSIGNED NOT NULL,
    nombre      VARCHAR(100)      NOT NULL,
    descripcion TEXT              NULL,
    CONSTRAINT pk_clasificacion_covid PRIMARY KEY (id),
    CONSTRAINT uq_clasificacion_covid_nombre UNIQUE (nombre)
) ENGINE=InnoDB COMMENT='Clasificacion final COVID-19 (confirmado, sospechoso, negativo...)';

CREATE TABLE clasificacion_flu (
    id          SMALLINT UNSIGNED NOT NULL,
    nombre      VARCHAR(100)      NOT NULL,
    descripcion TEXT              NULL,
    CONSTRAINT pk_clasificacion_flu PRIMARY KEY (id),
    CONSTRAINT uq_clasificacion_flu_nombre UNIQUE (nombre)
) ENGINE=InnoDB COMMENT='Clasificacion final influenza (solo desde julio de 2024)';

CREATE TABLE comorbilidad (
    id     TINYINT UNSIGNED NOT NULL,
    nombre VARCHAR(40)      NOT NULL,
    CONSTRAINT pk_comorbilidad PRIMARY KEY (id),
    CONSTRAINT uq_comorbilidad_nombre UNIQUE (nombre)
) ENGINE=InnoDB COMMENT='Comorbilidades que registra la DGE';

CREATE TABLE enfermedad (
    id             SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    nombre         VARCHAR(120)      NOT NULL,
    cie10          VARCHAR(8)        NOT NULL,
    tipo           ENUM('infecciosa','cronica','otra') NOT NULL,
    es_notificable BOOLEAN           NOT NULL DEFAULT TRUE,
    CONSTRAINT pk_enfermedad        PRIMARY KEY (id),
    CONSTRAINT uq_enfermedad_cie10  UNIQUE (cie10),
    CONSTRAINT uq_enfermedad_nombre UNIQUE (nombre)
) ENGINE=InnoDB COMMENT='Enfermedades confirmadas a partir de las clasificaciones (ver v_caso_enfermedad)';

-- ---------------------------------------------------------------------
-- 4. TRAZABILIDAD DEL ETL
-- ---------------------------------------------------------------------
CREATE TABLE etl_carga (
    id               INT UNSIGNED NOT NULL AUTO_INCREMENT,
    archivo          VARCHAR(255) NOT NULL,
    entidad_filtro   CHAR(2)      NULL COMMENT 'NULL = todo el pais',
    inicio           DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    fin              DATETIME     NULL,
    filas_leidas     INT UNSIGNED NOT NULL DEFAULT 0,
    filas_en_filtro  INT UNSIGNED NOT NULL DEFAULT 0,
    filas_cargadas   INT UNSIGNED NOT NULL DEFAULT 0,
    filas_rechazadas INT UNSIGNED NOT NULL DEFAULT 0,
    filas_duplicadas INT UNSIGNED NOT NULL DEFAULT 0,
    estado           ENUM('en_proceso','ok','error') NOT NULL DEFAULT 'en_proceso',
    mensaje          TEXT         NULL,
    CONSTRAINT pk_etl_carga PRIMARY KEY (id)
) ENGINE=InnoDB COMMENT='Una fila por ejecucion del ETL';

CREATE TABLE etl_rechazo (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    carga_id    INT UNSIGNED    NOT NULL,
    id_registro VARCHAR(20)     NULL,
    motivo      VARCHAR(80)     NOT NULL,
    CONSTRAINT pk_etl_rechazo PRIMARY KEY (id),
    CONSTRAINT fk_rechazo_carga FOREIGN KEY (carga_id) REFERENCES etl_carga (id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    INDEX idx_rechazo_carga_motivo (carga_id, motivo)
) ENGINE=InnoDB COMMENT='Filas descartadas por el ETL y por que';

-- ---------------------------------------------------------------------
-- 5. ENTIDADES Y HECHOS
-- ---------------------------------------------------------------------
CREATE TABLE paciente (
    id                    INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    sexo                  CHAR(1)           NULL,
    municipio_id          SMALLINT UNSIGNED NULL COMMENT 'Municipio de residencia; NULL si no se especifica',
    entidad_nac_id        TINYINT UNSIGNED  NULL,
    es_extranjero         BOOLEAN           NULL,
    es_indigena           BOOLEAN           NULL,
    habla_lengua_indigena BOOLEAN           NULL,
    es_migrante           BOOLEAN           NULL,
    CONSTRAINT pk_paciente PRIMARY KEY (id),
    CONSTRAINT fk_paciente_municipio FOREIGN KEY (municipio_id) REFERENCES municipio (id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_paciente_entidad_nac FOREIGN KEY (entidad_nac_id) REFERENCES estado (id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT chk_paciente_sexo CHECK (sexo IN ('M','F'))
) ENGINE=InnoDB COMMENT='Paciente anonimizado: sin nombre ni identificadores directos';

CREATE TABLE caso (
    id                           INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    id_registro_origen           VARCHAR(20)       NULL COMMENT 'ID_REGISTRO de la DGE; NULL en datos sinteticos',
    paciente_id                  INT UNSIGNED      NOT NULL,
    origen_id                    SMALLINT UNSIGNED NULL,
    sector_id                    SMALLINT UNSIGNED NULL,
    entidad_um_id                TINYINT UNSIGNED  NULL COMMENT 'Entidad de la unidad medica',
    tipo_paciente_id             SMALLINT UNSIGNED NULL,
    fecha_sintomas               DATE              NOT NULL,
    fecha_ingreso                DATE              NOT NULL COMMENT 'Ingreso a la unidad de atencion',
    fecha_defuncion              DATE              NULL COMMENT 'NULL si no hay defuncion registrada',
    edad_anios                   TINYINT UNSIGNED  NOT NULL COMMENT 'Edad al momento del caso',
    intubado                     BOOLEAN           NULL,
    neumonia                     BOOLEAN           NULL,
    uci                          BOOLEAN           NULL,
    embarazo                     BOOLEAN           NULL,
    contacto_caso                BOOLEAN           NULL COMMENT 'Contacto con otro caso confirmado',
    resultado_pcr_id             SMALLINT UNSIGNED NULL,
    resultado_pcr_coinfeccion_id SMALLINT UNSIGNED NULL,
    resultado_antigeno_id        SMALLINT UNSIGNED NULL,
    clasificacion_covid_id       SMALLINT UNSIGNED NULL,
    clasificacion_flu_id         SMALLINT UNSIGNED NULL,
    carga_id                     INT UNSIGNED      NULL COMMENT 'Ejecucion del ETL que lo cargo',
    CONSTRAINT pk_caso PRIMARY KEY (id),
    CONSTRAINT uq_caso_registro UNIQUE (id_registro_origen),
    CONSTRAINT fk_caso_paciente FOREIGN KEY (paciente_id) REFERENCES paciente (id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_caso_origen FOREIGN KEY (origen_id) REFERENCES origen (id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_caso_sector FOREIGN KEY (sector_id) REFERENCES sector (id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_caso_entidad_um FOREIGN KEY (entidad_um_id) REFERENCES estado (id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_caso_tipo_paciente FOREIGN KEY (tipo_paciente_id) REFERENCES tipo_paciente (id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_caso_pcr FOREIGN KEY (resultado_pcr_id) REFERENCES resultado_pcr (id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_caso_pcr_coinf FOREIGN KEY (resultado_pcr_coinfeccion_id) REFERENCES resultado_pcr (id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_caso_antigeno FOREIGN KEY (resultado_antigeno_id) REFERENCES resultado_antigeno (id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_caso_clas_covid FOREIGN KEY (clasificacion_covid_id) REFERENCES clasificacion_covid (id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_caso_clas_flu FOREIGN KEY (clasificacion_flu_id) REFERENCES clasificacion_flu (id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_caso_carga FOREIGN KEY (carga_id) REFERENCES etl_carga (id)
        ON DELETE SET NULL ON UPDATE CASCADE,
    CONSTRAINT chk_caso_ingreso   CHECK (fecha_ingreso >= fecha_sintomas),
    CONSTRAINT chk_caso_defuncion CHECK (fecha_defuncion IS NULL OR fecha_defuncion >= fecha_sintomas),
    CONSTRAINT chk_caso_edad      CHECK (edad_anios <= 120)
) ENGINE=InnoDB COMMENT='Caso notificado de enfermedad respiratoria (un registro de la DGE)';

CREATE TABLE caso_comorbilidad (
    caso_id         INT UNSIGNED     NOT NULL,
    comorbilidad_id TINYINT UNSIGNED NOT NULL,
    CONSTRAINT pk_caso_comorbilidad PRIMARY KEY (caso_id, comorbilidad_id),
    CONSTRAINT fk_cc_caso FOREIGN KEY (caso_id) REFERENCES caso (id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_cc_comorbilidad FOREIGN KEY (comorbilidad_id) REFERENCES comorbilidad (id)
        ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB COMMENT='Solo comorbilidades positivas; ausencia = no o se ignora (D-22)';

-- ---------------------------------------------------------------------
-- 6. STAGING (copia cruda del CSV; todo texto)
-- ---------------------------------------------------------------------
CREATE TABLE stg_covid (
    rid                          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    carga_id                     INT UNSIGNED    NOT NULL,
    id_registro                  VARCHAR(20)  NULL,
    origen                       VARCHAR(8)   NULL,
    sector                       VARCHAR(8)   NULL,
    entidad_um                   VARCHAR(8)   NULL,
    sexo                         VARCHAR(8)   NULL,
    entidad_nac                  VARCHAR(8)   NULL,
    entidad_res                  VARCHAR(8)   NULL,
    municipio_res                VARCHAR(8)   NULL,
    tipo_paciente                VARCHAR(8)   NULL,
    fecha_ingreso                VARCHAR(16)  NULL,
    fecha_sintomas               VARCHAR(16)  NULL,
    fecha_def                    VARCHAR(16)  NULL,
    intubado                     VARCHAR(8)   NULL,
    neumonia                     VARCHAR(8)   NULL,
    edad                         VARCHAR(8)   NULL,
    nacionalidad                 VARCHAR(8)   NULL,
    embarazo                     VARCHAR(8)   NULL,
    habla_lengua_indig           VARCHAR(8)   NULL,
    indigena                     VARCHAR(8)   NULL,
    diabetes                     VARCHAR(8)   NULL,
    epoc                         VARCHAR(8)   NULL,
    asma                         VARCHAR(8)   NULL,
    inmusupr                     VARCHAR(8)   NULL,
    hipertension                 VARCHAR(8)   NULL,
    otra_com                     VARCHAR(8)   NULL,
    cardiovascular               VARCHAR(8)   NULL,
    obesidad                     VARCHAR(8)   NULL,
    renal_cronica                VARCHAR(8)   NULL,
    tabaquismo                   VARCHAR(8)   NULL,
    otro_caso                    VARCHAR(8)   NULL,
    resultado_lab                VARCHAR(8)   NULL COMMENT 'Solo archivos anteriores a julio 2024',
    resultado_pcr                VARCHAR(8)   NULL,
    resultado_pcr_coinfeccion    VARCHAR(8)   NULL,
    resultado_antigeno           VARCHAR(8)   NULL,
    clasificacion_final_covid    VARCHAR(8)   NULL,
    clasificacion_final_flu      VARCHAR(8)   NULL,
    migrante                     VARCHAR(8)   NULL,
    uci                          VARCHAR(8)   NULL,
    -- columnas de trabajo del ETL
    f_sintomas  DATE NULL, f_ingreso DATE NULL, f_def DATE NULL,
    edad_n      INT  NULL, pcr_n INT NULL, coinf_n INT NULL,
    estado_fila ENUM('pendiente','rechazada','duplicada','cargada') NOT NULL DEFAULT 'pendiente',
    motivo      VARCHAR(80) NULL,
    CONSTRAINT pk_stg_covid PRIMARY KEY (rid),
    INDEX idx_stg_carga (carga_id, estado_fila),
    INDEX idx_stg_registro (id_registro)
) ENGINE=InnoDB COMMENT='Area de paso del ETL; se vacia despues de cada carga exitosa';

-- ---------------------------------------------------------------------
-- 7. AUDITORIA (particionada por anio; sin FK, ver D-12)
-- ---------------------------------------------------------------------
CREATE TABLE bitacora_auditoria (
    id               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    fecha_evento     DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    tabla            VARCHAR(64)     NOT NULL,
    registro_id      BIGINT UNSIGNED NOT NULL,
    accion           ENUM('INSERT','UPDATE','DELETE') NOT NULL,
    usuario          VARCHAR(128)    NOT NULL DEFAULT (CURRENT_USER()),
    datos_anteriores JSON            NULL,
    datos_nuevos     JSON            NULL,
    CONSTRAINT pk_bitacora PRIMARY KEY (id, fecha_evento)
) ENGINE=InnoDB COMMENT='Registro de cambios; llenada por triggers'
PARTITION BY RANGE (YEAR(fecha_evento)) (
    PARTITION p2025 VALUES LESS THAN (2026),
    PARTITION p2026 VALUES LESS THAN (2027),
    PARTITION p2027 VALUES LESS THAN (2028),
    PARTITION pmax  VALUES LESS THAN MAXVALUE
);

-- fin del esquema
