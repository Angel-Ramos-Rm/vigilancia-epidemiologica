-- =====================================================================
-- 05_procedimientos_triggers.sql
-- Triggers de integridad temporal y auditoria, y procedimientos
-- almacenados transaccionales para operaciones de aplicacion.
-- =====================================================================
SET NAMES utf8mb4;

DROP TRIGGER IF EXISTS trg_caso_fechas_bi;
DROP TRIGGER IF EXISTS trg_caso_fechas_bu;
DROP TRIGGER IF EXISTS trg_caso_auditoria_ai;
DROP TRIGGER IF EXISTS trg_caso_auditoria_au;
DROP TRIGGER IF EXISTS trg_caso_auditoria_ad;
DROP PROCEDURE IF EXISTS sp_registrar_caso_clinico;
DROP PROCEDURE IF EXISTS sp_actualizar_desenlace;

DELIMITER //

-- ---------------------------------------------------------------------
-- 1. Triggers de validacion de fechas (CURDATE() no es valido en CHECK)
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_caso_fechas_bi
BEFORE INSERT ON caso
FOR EACH ROW
BEGIN
    IF NEW.fecha_sintomas > CURDATE() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'fecha_sintomas no puede ser posterior a la fecha actual';
    END IF;
    IF NEW.fecha_ingreso > CURDATE() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'fecha_ingreso no puede ser posterior a la fecha actual';
    END IF;
    IF NEW.fecha_defuncion IS NOT NULL AND NEW.fecha_defuncion > CURDATE() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'fecha_defuncion no puede ser posterior a la fecha actual';
    END IF;
END//

CREATE TRIGGER trg_caso_fechas_bu
BEFORE UPDATE ON caso
FOR EACH ROW
BEGIN
    IF NEW.fecha_sintomas > CURDATE() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'fecha_sintomas no puede ser posterior a la fecha actual';
    END IF;
    IF NEW.fecha_ingreso > CURDATE() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'fecha_ingreso no puede ser posterior a la fecha actual';
    END IF;
    IF NEW.fecha_defuncion IS NOT NULL AND NEW.fecha_defuncion > CURDATE() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'fecha_defuncion no puede ser posterior a la fecha actual';
    END IF;
END//

-- ---------------------------------------------------------------------
-- 2. Triggers de auditoria sobre caso -> bitacora_auditoria
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_caso_auditoria_ai
AFTER INSERT ON caso
FOR EACH ROW
BEGIN
    IF COALESCE(@desactivar_auditoria, 0) = 0 THEN
        INSERT INTO bitacora_auditoria (
            fecha_evento, tabla, registro_id, accion, usuario, datos_anteriores, datos_nuevos
        ) VALUES (
            NOW(),
            'caso',
            NEW.id,
            'INSERT',
            CURRENT_USER(),
            NULL,
            JSON_OBJECT(
                'paciente_id', NEW.paciente_id,
                'tipo_paciente_id', NEW.tipo_paciente_id,
                'clasificacion_covid_id', NEW.clasificacion_covid_id,
                'clasificacion_flu_id', NEW.clasificacion_flu_id,
                'fecha_sintomas', NEW.fecha_sintomas,
                'fecha_ingreso', NEW.fecha_ingreso,
                'fecha_defuncion', NEW.fecha_defuncion
            )
        );
    END IF;
END//

CREATE TRIGGER trg_caso_auditoria_au
AFTER UPDATE ON caso
FOR EACH ROW
BEGIN
    IF COALESCE(@desactivar_auditoria, 0) = 0 THEN
        INSERT INTO bitacora_auditoria (
            fecha_evento, tabla, registro_id, accion, usuario, datos_anteriores, datos_nuevos
        ) VALUES (
            NOW(),
            'caso',
            NEW.id,
            'UPDATE',
            CURRENT_USER(),
            JSON_OBJECT(
                'tipo_paciente_id', OLD.tipo_paciente_id,
                'clasificacion_covid_id', OLD.clasificacion_covid_id,
                'clasificacion_flu_id', OLD.clasificacion_flu_id,
                'fecha_defuncion', OLD.fecha_defuncion,
                'neumonia', OLD.neumonia,
                'intubado', OLD.intubado,
                'uci', OLD.uci
            ),
            JSON_OBJECT(
                'tipo_paciente_id', NEW.tipo_paciente_id,
                'clasificacion_covid_id', NEW.clasificacion_covid_id,
                'clasificacion_flu_id', NEW.clasificacion_flu_id,
                'fecha_defuncion', NEW.fecha_defuncion,
                'neumonia', NEW.neumonia,
                'intubado', NEW.intubado,
                'uci', NEW.uci
            )
        );
    END IF;
END//

CREATE TRIGGER trg_caso_auditoria_ad
AFTER DELETE ON caso
FOR EACH ROW
BEGIN
    IF COALESCE(@desactivar_auditoria, 0) = 0 THEN
        INSERT INTO bitacora_auditoria (
            fecha_evento, tabla, registro_id, accion, usuario, datos_anteriores, datos_nuevos
        ) VALUES (
            NOW(),
            'caso',
            OLD.id,
            'DELETE',
            CURRENT_USER(),
            JSON_OBJECT(
                'id_registro_origen', OLD.id_registro_origen,
                'paciente_id', OLD.paciente_id,
                'clasificacion_covid_id', OLD.clasificacion_covid_id,
                'fecha_sintomas', OLD.fecha_sintomas,
                'fecha_defuncion', OLD.fecha_defuncion
            ),
            NULL
        );
    END IF;
END//

-- ---------------------------------------------------------------------
-- 3. Procedimiento almacenado: alta atomica de paciente + caso + comorbilidades
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_registrar_caso_clinico(
    IN  p_sexo                 CHAR(1),
    IN  p_municipio_id         SMALLINT UNSIGNED,
    IN  p_entidad_nac_id       TINYINT UNSIGNED,
    IN  p_es_indigena          BOOLEAN,
    IN  p_origen_id            SMALLINT UNSIGNED,
    IN  p_sector_id            SMALLINT UNSIGNED,
    IN  p_entidad_um_id        TINYINT UNSIGNED,
    IN  p_tipo_paciente_id     SMALLINT UNSIGNED,
    IN  p_clasificacion_covid  SMALLINT UNSIGNED,
    IN  p_fecha_sintomas       DATE,
    IN  p_fecha_ingreso        DATE,
    IN  p_edad_anios           TINYINT UNSIGNED,
    IN  p_neumonia             BOOLEAN,
    IN  p_comorbilidades_csv   VARCHAR(64),   -- ej. '1,5,7' (Diabetes, Hipertension, Obesidad)
    OUT p_nuevo_caso_id        INT UNSIGNED
)
BEGIN
    DECLARE v_paciente_id INT UNSIGNED;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    INSERT INTO paciente (sexo, municipio_id, entidad_nac_id, es_indigena)
    VALUES (p_sexo, p_municipio_id, p_entidad_nac_id, p_es_indigena);

    SET v_paciente_id = LAST_INSERT_ID();

    INSERT INTO caso (
        paciente_id, origen_id, sector_id, entidad_um_id, tipo_paciente_id,
        clasificacion_covid_id, fecha_sintomas, fecha_ingreso, edad_anios, neumonia
    ) VALUES (
        v_paciente_id, p_origen_id, p_sector_id, p_entidad_um_id, p_tipo_paciente_id,
        p_clasificacion_covid, p_fecha_sintomas, p_fecha_ingreso, p_edad_anios, p_neumonia
    );

    SET p_nuevo_caso_id = LAST_INSERT_ID();

    IF p_comorbilidades_csv IS NOT NULL AND TRIM(p_comorbilidades_csv) <> '' THEN
        INSERT INTO caso_comorbilidad (caso_id, comorbilidad_id)
        SELECT p_nuevo_caso_id, id
        FROM comorbilidad
        WHERE FIND_IN_SET(CAST(id AS CHAR), REPLACE(p_comorbilidades_csv, ' ', '')) > 0;
    END IF;

    COMMIT;
END//

-- ---------------------------------------------------------------------
-- 4. Procedimiento almacenado: actualizacion atomica de evolucion clinica
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_actualizar_desenlace(
    IN p_caso_id          INT UNSIGNED,
    IN p_tipo_paciente_id SMALLINT UNSIGNED,
    IN p_neumonia         BOOLEAN,
    IN p_intubado         BOOLEAN,
    IN p_uci              BOOLEAN,
    IN p_fecha_defuncion  DATE
)
BEGIN
    DECLARE v_existe INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT COUNT(*) INTO v_existe
    FROM caso
    WHERE id = p_caso_id
    FOR UPDATE;

    IF v_existe = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'El caso especificado no existe';
    END IF;

    UPDATE caso
    SET tipo_paciente_id = COALESCE(p_tipo_paciente_id, tipo_paciente_id),
        neumonia         = COALESCE(p_neumonia, neumonia),
        intubado         = COALESCE(p_intubado, intubado),
        uci              = COALESCE(p_uci, uci),
        fecha_defuncion  = COALESCE(p_fecha_defuncion, fecha_defuncion)
    WHERE id = p_caso_id;

    COMMIT;
END//

DELIMITER ;
