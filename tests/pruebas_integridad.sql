-- =====================================================================
-- tests/pruebas_integridad.sql (v2)
-- Cada bloque "ESPERADO: ERROR" debe fallar. Ejecutar con --force para ver
-- todos los errores:  mysql --force -u... vigilancia < tests/pruebas_integridad.sql
-- Todo corre dentro de una transaccion que se deshace al final.
-- Requiere sql/01 y sql/02 cargados.
-- =====================================================================
START TRANSACTION;

INSERT INTO paciente (sexo, municipio_id)
VALUES ('F', (SELECT id FROM municipio WHERE estado_id = 16 AND clave = '053'));
SET @pac = LAST_INSERT_ID();

SELECT 'OK: caso valido' AS prueba;
INSERT INTO caso (id_registro_origen, paciente_id, fecha_sintomas, fecha_ingreso, edad_anios)
VALUES ('T00001', @pac, '2025-01-10', '2025-01-12', 40);

-- ESPERADO: ERROR 3819 (CHECK sexo)
INSERT INTO paciente (sexo) VALUES ('X');

-- ESPERADO: ERROR 3819 (CHECK ingreso anterior a sintomas)
INSERT INTO caso (id_registro_origen, paciente_id, fecha_sintomas, fecha_ingreso, edad_anios)
VALUES ('T00002', @pac, '2025-02-10', '2025-02-01', 40);

-- ESPERADO: ERROR 3819 (CHECK defuncion anterior a sintomas)
INSERT INTO caso (id_registro_origen, paciente_id, fecha_sintomas, fecha_ingreso, fecha_defuncion, edad_anios)
VALUES ('T00003', @pac, '2025-02-10', '2025-02-11', '2025-02-01', 40);

-- ESPERADO: ERROR 3819 (CHECK edad > 120)
INSERT INTO caso (id_registro_origen, paciente_id, fecha_sintomas, fecha_ingreso, edad_anios)
VALUES ('T00004', @pac, '2025-02-10', '2025-02-11', 150);

-- ESPERADO: ERROR 1062 (UNIQUE id_registro_origen)
INSERT INTO caso (id_registro_origen, paciente_id, fecha_sintomas, fecha_ingreso, edad_anios)
VALUES ('T00001', @pac, '2025-03-01', '2025-03-02', 40);

-- ESPERADO: ERROR 1452 (FK: clasificacion inexistente)
INSERT INTO caso (id_registro_origen, paciente_id, fecha_sintomas, fecha_ingreso, edad_anios, clasificacion_covid_id)
VALUES ('T00005', @pac, '2025-03-01', '2025-03-02', 40, 99);

-- ESPERADO: ERROR 1451 (FK RESTRICT: paciente con casos)
DELETE FROM paciente WHERE id = @pac;

-- ESPERADO: ERROR 1062 (UNIQUE cie10)
INSERT INTO enfermedad (nombre, cie10, tipo) VALUES ('COVID repetido', 'U07.1', 'infecciosa');

-- ESPERADO: ERROR 3819 (CHECK id de estado fuera de 1-32)
INSERT INTO estado (id, clave, nombre) VALUES (40, '40', 'Estado inventado');

-- ESPERADO: OK, no falla: ON DELETE CASCADE de caso a comorbilidades
INSERT INTO caso_comorbilidad (caso_id, comorbilidad_id)
SELECT id, 1 FROM caso WHERE id_registro_origen = 'T00001';
DELETE FROM caso WHERE id_registro_origen = 'T00001';
SELECT COUNT(*) AS comorbilidades_huerfanas_debe_ser_0
FROM caso_comorbilidad cc LEFT JOIN caso c ON c.id = cc.caso_id WHERE c.id IS NULL;

ROLLBACK;
SELECT 'Fin de pruebas: transaccion revertida' AS resultado;
