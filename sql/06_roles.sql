-- =====================================================================
-- 06_roles.sql
-- Roles, privilegios por perfil y usuarios de aplicacion (MySQL 8.0).
-- =====================================================================
SET NAMES utf8mb4;

CREATE ROLE IF NOT EXISTS
    'rol_admin',
    'rol_etl',
    'rol_capturista',
    'rol_analista';

-- 1. Administrador del sistema
GRANT ALL PRIVILEGES ON vigilancia.* TO 'rol_admin' WITH GRANT OPTION;

-- 2. Pipeline ETL: lectura de catalogos y escritura en staging, hechos y bitacora ETL
GRANT SELECT ON vigilancia.* TO 'rol_etl';
GRANT INSERT, UPDATE, DELETE ON vigilancia.stg_covid           TO 'rol_etl';
GRANT INSERT, UPDATE, DELETE ON vigilancia.etl_carga           TO 'rol_etl';
GRANT INSERT, UPDATE, DELETE ON vigilancia.etl_rechazo         TO 'rol_etl';
GRANT INSERT, UPDATE         ON vigilancia.paciente            TO 'rol_etl';
GRANT INSERT, UPDATE         ON vigilancia.caso                TO 'rol_etl';
GRANT INSERT, UPDATE, DELETE ON vigilancia.caso_comorbilidad   TO 'rol_etl';
GRANT INSERT, UPDATE         ON vigilancia.poblacion_municipio TO 'rol_etl';
GRANT INSERT                 ON vigilancia.bitacora_auditoria  TO 'rol_etl';

-- 3. Capturista clinico: consulta y alta/actualizacion mediante tablas o procedimientos
GRANT SELECT ON vigilancia.* TO 'rol_capturista';
GRANT INSERT, UPDATE ON vigilancia.paciente           TO 'rol_capturista';
GRANT INSERT, UPDATE ON vigilancia.caso               TO 'rol_capturista';
GRANT INSERT, DELETE ON vigilancia.caso_comorbilidad  TO 'rol_capturista';
GRANT INSERT         ON vigilancia.bitacora_auditoria TO 'rol_capturista';
GRANT EXECUTE ON PROCEDURE vigilancia.sp_registrar_caso_clinico TO 'rol_capturista';
GRANT EXECUTE ON PROCEDURE vigilancia.sp_actualizar_desenlace   TO 'rol_capturista';

-- 4. Analista epidemiologico / SIR: solo lectura sobre tablas y vistas
GRANT SELECT, SHOW VIEW ON vigilancia.* TO 'rol_analista';

-- Usuarios de ejemplo en localhost (reemplazar credenciales en produccion)
CREATE USER IF NOT EXISTS 'usr_etl'@'127.0.0.1'       IDENTIFIED BY 'Etl_Vigilancia_2026!';
CREATE USER IF NOT EXISTS 'usr_captura'@'127.0.0.1'   IDENTIFIED BY 'Captura_Clinica_2026!';
CREATE USER IF NOT EXISTS 'usr_analista'@'127.0.0.1'  IDENTIFIED BY 'Analista_Sir_2026!';

GRANT 'rol_etl'        TO 'usr_etl'@'127.0.0.1';
GRANT 'rol_capturista' TO 'usr_captura'@'127.0.0.1';
GRANT 'rol_analista'   TO 'usr_analista'@'127.0.0.1';

SET DEFAULT ROLE ALL TO
    'usr_etl'@'127.0.0.1',
    'usr_captura'@'127.0.0.1',
    'usr_analista'@'127.0.0.1';

FLUSH PRIVILEGES;
