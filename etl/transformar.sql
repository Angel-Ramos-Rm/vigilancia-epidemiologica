-- =====================================================================
-- etl/transformar.sql  |  Transformacion y carga: stg_covid -> modelo
-- Lo ejecuta etl/cargar_covid.py dentro de UNA transaccion, con @carga ya definido.
-- Una sentencia por bloque, separadas por punto y coma al final de linea.
-- =====================================================================

-- 1. Parseo: convierte texto a fecha/numero. El centinela 9999-99-99 (sin defuncion) pasa a NULL.
UPDATE stg_covid SET
    f_sintomas = STR_TO_DATE(fecha_sintomas, '%Y-%m-%d'),
    f_ingreso  = STR_TO_DATE(fecha_ingreso,  '%Y-%m-%d'),
    f_def      = IF(fecha_def = '9999-99-99', NULL, STR_TO_DATE(fecha_def, '%Y-%m-%d')),
    edad_n     = IF(edad REGEXP '^[0-9]+$', CAST(edad AS UNSIGNED), NULL),
    pcr_n      = IF(resultado_pcr IS NOT NULL AND resultado_pcr REGEXP '^[0-9]+$',
                    CAST(resultado_pcr AS UNSIGNED),
                    CASE resultado_lab WHEN '1' THEN 34 WHEN '2' THEN 5 WHEN '3' THEN 999
                                       WHEN '4' THEN 6  WHEN '97' THEN 997 END),
    coinf_n    = IF(resultado_pcr_coinfeccion REGEXP '^[0-9]+$', CAST(resultado_pcr_coinfeccion AS UNSIGNED), NULL)
WHERE carga_id = @carga;

-- 2. Validaciones, en orden de prioridad (una fila recibe solo el primer motivo)
UPDATE stg_covid SET estado_fila = 'rechazada', motivo = 'id_registro vacio'
WHERE carga_id = @carga AND estado_fila = 'pendiente' AND id_registro IS NULL;

UPDATE stg_covid SET estado_fila = 'rechazada', motivo = 'fecha_sintomas invalida'
WHERE carga_id = @carga AND estado_fila = 'pendiente' AND f_sintomas IS NULL;

UPDATE stg_covid SET estado_fila = 'rechazada', motivo = 'fecha_ingreso invalida'
WHERE carga_id = @carga AND estado_fila = 'pendiente' AND f_ingreso IS NULL;

UPDATE stg_covid SET estado_fila = 'rechazada', motivo = 'fecha_def invalida'
WHERE carga_id = @carga AND estado_fila = 'pendiente'
  AND fecha_def IS NOT NULL AND fecha_def <> '9999-99-99' AND f_def IS NULL;

UPDATE stg_covid SET estado_fila = 'rechazada', motivo = 'edad invalida o fuera de rango'
WHERE carga_id = @carga AND estado_fila = 'pendiente' AND (edad_n IS NULL OR edad_n > 120);

UPDATE stg_covid SET estado_fila = 'rechazada', motivo = 'ingreso anterior a sintomas'
WHERE carga_id = @carga AND estado_fila = 'pendiente' AND f_ingreso < f_sintomas;

UPDATE stg_covid SET estado_fila = 'rechazada', motivo = 'defuncion anterior a sintomas'
WHERE carga_id = @carga AND estado_fila = 'pendiente' AND f_def IS NOT NULL AND f_def < f_sintomas;

-- 3. Duplicados: repetidos dentro del archivo (se conserva la primera fila) ...
UPDATE stg_covid s
JOIN (SELECT id_registro, MIN(rid) AS conservar
      FROM stg_covid WHERE carga_id = @carga AND estado_fila = 'pendiente'
      GROUP BY id_registro) k ON k.id_registro = s.id_registro
SET s.estado_fila = 'duplicada', s.motivo = 'id_registro repetido en el archivo'
WHERE s.carga_id = @carga AND s.estado_fila = 'pendiente' AND s.rid <> k.conservar;

-- ... y ya cargados en una ejecucion anterior (hace el ETL idempotente)
UPDATE stg_covid s
JOIN caso c ON c.id_registro_origen = s.id_registro
SET s.estado_fila = 'duplicada', s.motivo = 'id_registro ya cargado'
WHERE s.carga_id = @carga AND s.estado_fila = 'pendiente';

-- 4. Bitacora de rechazos y duplicados
INSERT INTO etl_rechazo (carga_id, id_registro, motivo)
SELECT carga_id, id_registro, motivo FROM stg_covid
WHERE carga_id = @carga AND estado_fila IN ('rechazada', 'duplicada');

-- 5. Offsets para asignar el id de paciente (relacion 1:1 en los datos de la DGE)
SELECT COALESCE(MAX(id), 0) INTO @off FROM paciente;

SELECT COALESCE(MIN(rid), 0) INTO @minrid FROM stg_covid WHERE carga_id = @carga;

-- 6. Pacientes. 97/98/99 no existen en los catalogos y los LEFT JOIN los convierten en NULL.
INSERT INTO paciente (id, sexo, municipio_id, entidad_nac_id,
                      es_extranjero, es_indigena, habla_lengua_indigena, es_migrante)
SELECT @off + (s.rid - @minrid + 1),
       CASE s.sexo WHEN '1' THEN 'F' WHEN '2' THEN 'M' END,
       m.id,
       en.id,
       CASE s.nacionalidad       WHEN '2' THEN 1 WHEN '1' THEN 0 END,
       CASE s.indigena           WHEN '1' THEN 1 WHEN '2' THEN 0 END,
       CASE s.habla_lengua_indig WHEN '1' THEN 1 WHEN '2' THEN 0 END,
       CASE s.migrante           WHEN '1' THEN 1 WHEN '2' THEN 0 END
FROM stg_covid s
LEFT JOIN municipio m ON m.estado_id = CAST(s.entidad_res AS UNSIGNED) AND m.clave = s.municipio_res
LEFT JOIN estado en   ON en.id = CAST(s.entidad_nac AS UNSIGNED)
WHERE s.carga_id = @carga AND s.estado_fila = 'pendiente';

-- 7. Casos
INSERT INTO caso (id_registro_origen, paciente_id, origen_id, sector_id, entidad_um_id, tipo_paciente_id,
                  fecha_sintomas, fecha_ingreso, fecha_defuncion, edad_anios,
                  intubado, neumonia, uci, embarazo, contacto_caso,
                  resultado_pcr_id, resultado_pcr_coinfeccion_id, resultado_antigeno_id,
                  clasificacion_covid_id, clasificacion_flu_id, carga_id)
SELECT s.id_registro,
       @off + (s.rid - @minrid + 1),
       o.id, se.id, eu.id, tp.id,
       s.f_sintomas, s.f_ingreso, s.f_def, s.edad_n,
       CASE s.intubado  WHEN '1' THEN 1 WHEN '2' THEN 0 END,
       CASE s.neumonia  WHEN '1' THEN 1 WHEN '2' THEN 0 END,
       CASE s.uci       WHEN '1' THEN 1 WHEN '2' THEN 0 END,
       CASE s.embarazo  WHEN '1' THEN 1 WHEN '2' THEN 0 END,
       CASE s.otro_caso WHEN '1' THEN 1 WHEN '2' THEN 0 END,
       rp.id, rc.id, ra.id, cc.id, cf.id, @carga
FROM stg_covid s
LEFT JOIN origen             o  ON o.id  = CAST(s.origen AS UNSIGNED)
LEFT JOIN sector             se ON se.id = CAST(s.sector AS UNSIGNED)
LEFT JOIN estado             eu ON eu.id = CAST(s.entidad_um AS UNSIGNED)
LEFT JOIN tipo_paciente      tp ON tp.id = CAST(s.tipo_paciente AS UNSIGNED)
LEFT JOIN resultado_pcr      rp ON rp.id = s.pcr_n
LEFT JOIN resultado_pcr      rc ON rc.id = s.coinf_n
LEFT JOIN resultado_antigeno ra ON ra.id = CAST(s.resultado_antigeno AS UNSIGNED)
LEFT JOIN clasificacion_covid cc ON cc.id = CAST(s.clasificacion_final_covid AS UNSIGNED)
LEFT JOIN clasificacion_flu  cf ON cf.id = CAST(s.clasificacion_final_flu AS UNSIGNED)
WHERE s.carga_id = @carga AND s.estado_fila = 'pendiente';

-- 8. Comorbilidades (solo las positivas: 1 = SI)
INSERT INTO caso_comorbilidad (caso_id, comorbilidad_id)
SELECT c.id, x.cid
FROM stg_covid s
JOIN caso c ON c.id_registro_origen = s.id_registro AND c.carga_id = @carga
JOIN (SELECT 1 AS cid, 'diabetes' AS col UNION ALL SELECT 2, 'epoc' UNION ALL SELECT 3, 'asma'
      UNION ALL SELECT 4, 'inmusupr' UNION ALL SELECT 5, 'hipertension'
      UNION ALL SELECT 6, 'cardiovascular' UNION ALL SELECT 7, 'obesidad'
      UNION ALL SELECT 8, 'renal_cronica' UNION ALL SELECT 9, 'tabaquismo'
      UNION ALL SELECT 10, 'otra_com') x
  ON '1' = CASE x.col
       WHEN 'diabetes' THEN s.diabetes WHEN 'epoc' THEN s.epoc WHEN 'asma' THEN s.asma
       WHEN 'inmusupr' THEN s.inmusupr WHEN 'hipertension' THEN s.hipertension
       WHEN 'cardiovascular' THEN s.cardiovascular WHEN 'obesidad' THEN s.obesidad
       WHEN 'renal_cronica' THEN s.renal_cronica WHEN 'tabaquismo' THEN s.tabaquismo
       WHEN 'otra_com' THEN s.otra_com END
WHERE s.carga_id = @carga AND s.estado_fila = 'pendiente';

-- 9. Cierre: marca las filas cargadas
UPDATE stg_covid SET estado_fila = 'cargada'
WHERE carga_id = @carga AND estado_fila = 'pendiente';
