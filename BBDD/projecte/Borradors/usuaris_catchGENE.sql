-- =========================================================================================
-- FITXER: usuaris_catchGENE.sql (Part 1/3)
-- REQUISIT: Haver executat prèviament catchGENE.sql
-- =========================================================================================
USE catchgene;

-- 1. Neteja prèvia per si es re-executa l'script
DROP ROLE IF EXISTS 'rol_catchgene_reader', 'rol_catchgene_creator';

-- 2. Creació dels rols base
CREATE ROLE 'rol_catchgene_reader';
CREATE ROLE 'rol_catchgene_creator';

-- 3. Permisos per al LECTOR (només lectura i execució de funcions/procediments de consulta)
GRANT SELECT ON catchgene.* TO 'rol_catchgene_reader';
GRANT EXECUTE ON PROCEDURE catchgene.sp_registrar_i_executar_consulta TO 'rol_catchgene_reader';
GRANT EXECUTE ON PROCEDURE catchgene.sp_comparar_experiments_fc TO 'rol_catchgene_reader';
GRANT EXECUTE ON FUNCTION catchgene.fn_log2_fold_change_exp TO 'rol_catchgene_reader';
GRANT EXECUTE ON FUNCTION catchgene.fn_classificar_expressio_gen TO 'rol_catchgene_reader';

-- 4. El CREADOR hereta tots els permisos del LECTOR
GRANT 'rol_catchgene_reader' TO 'rol_catchgene_creator';

-- 5. Procediment per donar INSERT, UPDATE, DELETE a totes les taules EXCEPTE les d'administració
DROP PROCEDURE IF EXISTS sp_assignar_permisos_creador;
DELIMITER $$

CREATE PROCEDURE sp_assignar_permisos_creador()
BEGIN
    DECLARE v_done INT DEFAULT FALSE;
    DECLARE v_taula VARCHAR(64);
    
    DECLARE cur_taules CURSOR FOR 
        SELECT TABLE_NAME 
        FROM INFORMATION_SCHEMA.TABLES 
        WHERE TABLE_SCHEMA = 'catchgene' 
          AND TABLE_TYPE = 'BASE TABLE'
          AND TABLE_NAME NOT IN ('users', 'users_creators', 'users_readers', 'laboratories', 'queries', 'audit_log');
          
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;

    OPEN cur_taules;
    bucle: LOOP
        FETCH cur_taules INTO v_taula;
        IF v_done THEN
            LEAVE bucle;
        END IF;

        SET @sql_grant = CONCAT('GRANT INSERT, UPDATE, DELETE ON catchgene.', v_taula, ' TO ''rol_catchgene_creator''');
        PREPARE stmt FROM @sql_grant;
        EXECUTE stmt;
        DEALLOCATE PREPARE stmt;
    END LOOP;
    CLOSE cur_taules;

    FLUSH PRIVILEGES;
END$$

DELIMITER ;

-- Executem el procediment per aplicar els permisos al rol creador
CALL sp_assignar_permisos_creador();


-- =========================================================================================
-- FITXER: usuaris_catchGENE.sql (Part 2/3) - Alta unificada d'usuaris
-- =========================================================================================
DROP PROCEDURE IF EXISTS sp_crear_usuari_catchgene;
DELIMITER $$

CREATE PROCEDURE sp_crear_usuari_catchgene(
    IN p_username VARCHAR(50),
    IN p_password VARCHAR(100),
    IN p_email VARCHAR(100),
    IN p_id_lab INT,
    IN p_tipus ENUM('READER', 'CREATOR'),
    IN p_extra VARCHAR(20) -- max_QxD (ex: '100') si és READER, o ORCID (ex: '0000-0002-1825-0097') si és CREATOR
)
BEGIN
    DECLARE v_new_user_id INT;
    DECLARE v_rol VARCHAR(30);

    -- 1. Inserir a la taula general users
    INSERT INTO users (username, email, fk_id_lab)
    VALUES (p_username, p_email, p_id_lab);
    
    SET v_new_user_id = LAST_INSERT_ID();

    -- 2. Inserir a la subtaula ISA corresponent i triar rol
    IF p_tipus = 'READER' THEN
        INSERT INTO users_readers (pk_fk_id_user, max_QxD)
        VALUES (v_new_user_id, COALESCE(CAST(p_extra AS UNSIGNED), 100));
        SET v_rol = 'rol_catchgene_reader';
    ELSE
        INSERT INTO users_creators (pk_fk_id_user, orcid)
        VALUES (v_new_user_id, p_extra);
        SET v_rol = 'rol_catchgene_creator';
    END IF;

    -- 3. Crear l'usuari al servidor MySQL i activar el seu rol per defecte
    SET @sql_drop = CONCAT('DROP USER IF EXISTS ', QUOTE(p_username), '@\'localhost\'');
    PREPARE stmt0 FROM @sql_drop;
    EXECUTE stmt0;
    DEALLOCATE PREPARE stmt0;

    SET @sql_create = CONCAT('CREATE USER ', QUOTE(p_username), '@\'localhost\' IDENTIFIED BY ', QUOTE(p_password));
    PREPARE stmt1 FROM @sql_create;
    EXECUTE stmt1;
    DEALLOCATE PREPARE stmt1;

    SET @sql_grant = CONCAT('GRANT ', v_rol, ' TO ', QUOTE(p_username), '@\'localhost\'');
    PREPARE stmt2 FROM @sql_grant;
    EXECUTE stmt2;
    DEALLOCATE PREPARE stmt2;

    SET @sql_default = CONCAT('SET DEFAULT ROLE ', v_rol, ' TO ', QUOTE(p_username), '@\'localhost\'');
    PREPARE stmt3 FROM @sql_default;
    EXECUTE stmt3;
    DEALLOCATE PREPARE stmt3;

    FLUSH PRIVILEGES;
END$$

DELIMITER ;
-- =========================================================================================
-- FITXER: usuaris_catchGENE.sql (Part 3/3) - Auditoria i Control de Propietat
-- =========================================================================================
CREATE TABLE IF NOT EXISTS audit_log (
    pk_id_log INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    taula_afectada VARCHAR(50) NOT NULL,
    accio ENUM('INSERT', 'UPDATE', 'DELETE') NOT NULL,
    id_registre VARCHAR(50) NOT NULL,
    usuari_mysql VARCHAR(100) NOT NULL,
    data_accio TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    detalls TEXT
) COMMENT = 'Registre automàtic de canvis fets sobre les dades científiques';

DELIMITER $$

-- -----------------------------------------------------------------------------------------
-- TRIGGERS PER A LA TAULA: experiments (Control de propietat + Auditoria)
-- -----------------------------------------------------------------------------------------
CREATE TRIGGER trg_experiments_bu BEFORE UPDATE ON experiments FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50);
    DECLARE v_user_amo VARCHAR(50);
    SET v_user_actual = SUBSTRING_INDEX(USER(), '@', 1);
    SELECT username INTO v_user_amo FROM users WHERE pk_id_user = OLD.fk_fk_id_user;

    IF v_user_actual <> 'root' AND v_user_actual <> v_user_amo THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Només pots modificar els teus propis experiments.';
    END IF;
END$$

CREATE TRIGGER trg_experiments_bd BEFORE DELETE ON experiments FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50);
    DECLARE v_user_amo VARCHAR(50);
    SET v_user_actual = SUBSTRING_INDEX(USER(), '@', 1);
    SELECT username INTO v_user_amo FROM users WHERE pk_id_user = OLD.fk_fk_id_user;

    IF v_user_actual <> 'root' AND v_user_actual <> v_user_amo THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Només pots eliminar els teus propis experiments.';
    END IF;
END$$

CREATE TRIGGER trg_experiments_ai AFTER INSERT ON experiments FOR EACH ROW
BEGIN
    INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql, detalls)
    VALUES ('experiments', 'INSERT', NEW.pk_id_exp, USER(), CONCAT('Nou experiment creat (biosample: ', NEW.fk_id_biosample, ')'));
END$$

CREATE TRIGGER trg_experiments_au AFTER UPDATE ON experiments FOR EACH ROW
BEGIN
    INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql, detalls)
    VALUES ('experiments', 'UPDATE', OLD.pk_id_exp, USER(), 'Experiment actualitzat');
END$$

CREATE TRIGGER trg_experiments_ad AFTER DELETE ON experiments FOR EACH ROW
BEGIN
    INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql, detalls)
    VALUES ('experiments', 'DELETE', OLD.pk_id_exp, USER(), 'Experiment eliminat');
END$$

-- -----------------------------------------------------------------------------------------
-- TRIGGERS PER A LA TAULA: expression (Control de propietat via experiment + Auditoria)
-- -----------------------------------------------------------------------------------------
CREATE TRIGGER trg_expression_bu BEFORE UPDATE ON expression FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50);
    DECLARE v_user_amo VARCHAR(50);
    SET v_user_actual = SUBSTRING_INDEX(USER(), '@', 1);
    SELECT u.username INTO v_user_amo 
    FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user 
    WHERE e.pk_id_exp = OLD.pk_fk_id_exp;

    IF v_user_actual <> 'root' AND v_user_actual <> v_user_amo THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: No pots modificar valors d''expressió d''un experiment aliè.';
    END IF;
END$$

CREATE TRIGGER trg_expression_bd BEFORE DELETE ON expression FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50);
    DECLARE v_user_amo VARCHAR(50);
    SET v_user_actual = SUBSTRING_INDEX(USER(), '@', 1);
    SELECT u.username INTO v_user_amo 
    FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user 
    WHERE e.pk_id_exp = OLD.pk_fk_id_exp;

    IF v_user_actual <> 'root' AND v_user_actual <> v_user_amo THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: No pots eliminar valors d''expressió d''un experiment aliè.';
    END IF;
END$$

CREATE TRIGGER trg_expression_ai AFTER INSERT ON expression FOR EACH ROW
BEGIN
    INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql, detalls)
    VALUES ('expression', 'INSERT', CONCAT(NEW.pk_fk_id_exp, '-', NEW.pk_fk_id_gene), USER(), CONCAT('Valor afegit: ', NEW.expression_value));
END$$

DELIMITER ;

-- =========================================================================================
-- EXEMPLES D'EXECUCIÓ I PROVA (Descomentar per provar)
-- =========================================================================================
-- INSERT INTO laboratories (institucio, url_lab) VALUES ('CRG Barcelona', 'https://crg.eu');
-- CALL sp_crear_usuari_catchgene('anna_lectora', 'LectorPass123!', 'anna@crg.eu', 1, 'READER', '50');
-- CALL sp_crear_usuari_catchgene('marc_creador', 'CreadorPass123!', 'marc@crg.eu', 1, 'CREATOR', '0000-0002-1825-0097');

-- =========================================================================================
-- FITXER: usuaris_catchGENE.sql (Part 4A/4) - Taules ISA d'experiments
-- =========================================================================================
DELIMITER $$

-- 1. TAULA: exp_hm
CREATE TRIGGER trg_exp_hm_bu BEFORE UPDATE ON exp_hm FOR EACH ROW
BEGIN
    DECLARE v_amo VARCHAR(50);
    SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
    IF SUBSTRING_INDEX(USER(), '@', 1) NOT IN ('root', v_amo) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: No pots modificar exp_hm d''un experiment aliè.';
    END IF;
END$$

CREATE TRIGGER trg_exp_hm_bd BEFORE DELETE ON exp_hm FOR EACH ROW
BEGIN
    DECLARE v_amo VARCHAR(50);
    SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
    IF SUBSTRING_INDEX(USER(), '@', 1) NOT IN ('root', v_amo) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: No pots eliminar exp_hm d''un experiment aliè.';
    END IF;
END$$

CREATE TRIGGER trg_exp_hm_ai AFTER INSERT ON exp_hm FOR EACH ROW
BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('exp_hm', 'INSERT', NEW.pk_fk_id_exp, USER()); END$$

CREATE TRIGGER trg_exp_hm_au AFTER UPDATE ON exp_hm FOR EACH ROW
BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('exp_hm', 'UPDATE', OLD.pk_fk_id_exp, USER()); END$$

CREATE TRIGGER trg_exp_hm_ad AFTER DELETE ON exp_hm FOR EACH ROW
BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('exp_hm', 'DELETE', OLD.pk_fk_id_exp, USER()); END$$

-- 2. TAULA: exp_tf
CREATE TRIGGER trg_exp_tf_bu BEFORE UPDATE ON exp_tf FOR EACH ROW
BEGIN
    DECLARE v_amo VARCHAR(50);
    SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
    IF SUBSTRING_INDEX(USER(), '@', 1) NOT IN ('root', v_amo) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: No pots modificar exp_tf d''un experiment aliè.';
    END IF;
END$$

CREATE TRIGGER trg_exp_tf_bd BEFORE DELETE ON exp_tf FOR EACH ROW
BEGIN
    DECLARE v_amo VARCHAR(50);
    SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
    IF SUBSTRING_INDEX(USER(), '@', 1) NOT IN ('root', v_amo) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: No pots eliminar exp_tf d''un experiment aliè.';
    END IF;
END$$

CREATE TRIGGER trg_exp_tf_ai AFTER INSERT ON exp_tf FOR EACH ROW
BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('exp_tf', 'INSERT', NEW.pk_fk_id_exp, USER()); END$$

CREATE TRIGGER trg_exp_tf_au AFTER UPDATE ON exp_tf FOR EACH ROW
BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('exp_tf', 'UPDATE', OLD.pk_fk_id_exp, USER()); END$$

CREATE TRIGGER trg_exp_tf_ad AFTER DELETE ON exp_tf FOR EACH ROW
BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('exp_tf', 'DELETE', OLD.pk_fk_id_exp, USER()); END$$

-- 3. TAULA: exp_da
CREATE TRIGGER trg_exp_da_bu BEFORE UPDATE ON exp_da FOR EACH ROW
BEGIN
    DECLARE v_amo VARCHAR(50);
    SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
    IF SUBSTRING_INDEX(USER(), '@', 1) NOT IN ('root', v_amo) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: No pots modificar exp_da d''un experiment aliè.';
    END IF;
END$$

CREATE TRIGGER trg_exp_da_bd BEFORE DELETE ON exp_da FOR EACH ROW
BEGIN
    DECLARE v_amo VARCHAR(50);
    SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
    IF SUBSTRING_INDEX(USER(), '@', 1) NOT IN ('root', v_amo) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: No pots eliminar exp_da d''un experiment aliè.';
    END IF;
END$$

CREATE TRIGGER trg_exp_da_ai AFTER INSERT ON exp_da FOR EACH ROW
BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('exp_da', 'INSERT', NEW.pk_fk_id_exp, USER()); END$$

CREATE TRIGGER trg_exp_da_au AFTER UPDATE ON exp_da FOR EACH ROW
BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('exp_da', 'UPDATE', OLD.pk_fk_id_exp, USER()); END$$

CREATE TRIGGER trg_exp_da_ad AFTER DELETE ON exp_da FOR EACH ROW
BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('exp_da', 'DELETE', OLD.pk_fk_id_exp, USER()); END$$

-- 4. TAULA: exp_tr
CREATE TRIGGER trg_exp_tr_bu BEFORE UPDATE ON exp_tr FOR EACH ROW
BEGIN
    DECLARE v_amo VARCHAR(50);
    SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
    IF SUBSTRING_INDEX(USER(), '@', 1) NOT IN ('root', v_amo) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: No pots modificar exp_tr d''un experiment aliè.';
    END IF;
END$$

CREATE TRIGGER trg_exp_tr_bd BEFORE DELETE ON exp_tr FOR EACH ROW
BEGIN
    DECLARE v_amo VARCHAR(50);
    SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
    IF SUBSTRING_INDEX(USER(), '@', 1) NOT IN ('root', v_amo) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: No pots eliminar exp_tr d''un experiment aliè.';
    END IF;
END$$

CREATE TRIGGER trg_exp_tr_ai AFTER INSERT ON exp_tr FOR EACH ROW
BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('exp_tr', 'INSERT', NEW.pk_fk_id_exp, USER()); END$$

CREATE TRIGGER trg_exp_tr_au AFTER UPDATE ON exp_tr FOR EACH ROW
BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('exp_tr', 'UPDATE', OLD.pk_fk_id_exp, USER()); END$$

CREATE TRIGGER trg_exp_tr_ad AFTER DELETE ON exp_tr FOR EACH ROW
BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('exp_tr', 'DELETE', OLD.pk_fk_id_exp, USER()); END$$


-- biosamples
CREATE TRIGGER trg_biosamples_ai AFTER INSERT ON biosamples FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('biosamples', 'INSERT', NEW.pk_id_biosample, USER()); END$$
CREATE TRIGGER trg_biosamples_au AFTER UPDATE ON biosamples FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('biosamples', 'UPDATE', OLD.pk_id_biosample, USER()); END$$
CREATE TRIGGER trg_biosamples_ad AFTER DELETE ON biosamples FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('biosamples', 'DELETE', OLD.pk_id_biosample, USER()); END$$

-- genes
CREATE TRIGGER trg_genes_ai AFTER INSERT ON genes FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('genes', 'INSERT', NEW.pk_id_gene, USER()); END$$
CREATE TRIGGER trg_genes_au AFTER UPDATE ON genes FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('genes', 'UPDATE', OLD.pk_id_gene, USER()); END$$
CREATE TRIGGER trg_genes_ad AFTER DELETE ON genes FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('genes', 'DELETE', OLD.pk_id_gene, USER()); END$$

-- assemblies
CREATE TRIGGER trg_assemblies_ai AFTER INSERT ON assemblies FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('assemblies', 'INSERT', NEW.pk_id_ass, USER()); END$$
CREATE TRIGGER trg_assemblies_au AFTER UPDATE ON assemblies FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('assemblies', 'UPDATE', OLD.pk_id_ass, USER()); END$$
CREATE TRIGGER trg_assemblies_ad AFTER DELETE ON assemblies FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('assemblies', 'DELETE', OLD.pk_id_ass, USER()); END$$

-- gene_go (clau composta)
CREATE TRIGGER trg_gene_go_ai AFTER INSERT ON gene_go FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('gene_go', 'INSERT', CONCAT(NEW.pk_fk_id_GO, '-', NEW.pk_fk_id_gene), USER()); END$$
CREATE TRIGGER trg_gene_go_au AFTER UPDATE ON gene_go FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('gene_go', 'UPDATE', CONCAT(OLD.pk_fk_id_GO, '-', OLD.pk_fk_id_gene), USER()); END$$
CREATE TRIGGER trg_gene_go_ad AFTER DELETE ON gene_go FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('gene_go', 'DELETE', CONCAT(OLD.pk_fk_id_GO, '-', OLD.pk_fk_id_gene), USER()); END$$

-- gene_ass (clau composta)
CREATE TRIGGER trg_gene_ass_ai AFTER INSERT ON gene_ass FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('gene_ass', 'INSERT', CONCAT(NEW.pk_fk_id_ass, '-', NEW.pk_fk_id_gene), USER()); END$$
CREATE TRIGGER trg_gene_ass_au AFTER UPDATE ON gene_ass FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('gene_ass', 'UPDATE', CONCAT(OLD.pk_fk_id_ass, '-', OLD.pk_fk_id_gene), USER()); END$$
CREATE TRIGGER trg_gene_ass_ad AFTER DELETE ON gene_ass FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('gene_ass', 'DELETE', CONCAT(OLD.pk_fk_id_ass, '-', OLD.pk_fk_id_gene), USER()); END$$

-- tissues
CREATE TRIGGER trg_tissues_ai AFTER INSERT ON tissues FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('tissues', 'INSERT', NEW.pk_id_tissue, USER()); END$$
CREATE TRIGGER trg_tissues_au AFTER UPDATE ON tissues FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('tissues', 'UPDATE', OLD.pk_id_tissue, USER()); END$$
CREATE TRIGGER trg_tissues_ad AFTER DELETE ON tissues FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('tissues', 'DELETE', OLD.pk_id_tissue, USER()); END$$

-- organisms
CREATE TRIGGER trg_organisms_ai AFTER INSERT ON organisms FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('organisms', 'INSERT', NEW.pk_id_organism, USER()); END$$
CREATE TRIGGER trg_organisms_au AFTER UPDATE ON organisms FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('organisms', 'UPDATE', OLD.pk_id_organism, USER()); END$$
CREATE TRIGGER trg_organisms_ad AFTER DELETE ON organisms FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('organisms', 'DELETE', OLD.pk_id_organism, USER()); END$$

-- platforms
CREATE TRIGGER trg_platforms_ai AFTER INSERT ON platforms FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('platforms', 'INSERT', NEW.pk_id_platform, USER()); END$$
CREATE TRIGGER trg_platforms_au AFTER UPDATE ON platforms FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('platforms', 'UPDATE', OLD.pk_id_platform, USER()); END$$
CREATE TRIGGER trg_platforms_ad AFTER DELETE ON platforms FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('platforms', 'DELETE', OLD.pk_id_platform, USER()); END$$

-- gene_ontologies
CREATE TRIGGER trg_gene_ontologies_ai AFTER INSERT ON gene_ontologies FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('gene_ontologies', 'INSERT', NEW.pk_id_GO, USER()); END$$
CREATE TRIGGER trg_gene_ontologies_au AFTER UPDATE ON gene_ontologies FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('gene_ontologies', 'UPDATE', OLD.pk_id_GO, USER()); END$$
CREATE TRIGGER trg_gene_ontologies_ad AFTER DELETE ON gene_ontologies FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('gene_ontologies', 'DELETE', OLD.pk_id_GO, USER()); END$$

-- catàlegs de tècniques (histone, tf, accessibility, transcription)
CREATE TRIGGER trg_histone_ai AFTER INSERT ON histone_catalog FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('histone_catalog', 'INSERT', NEW.pk_id_hm, USER()); END$$
CREATE TRIGGER trg_histone_au AFTER UPDATE ON histone_catalog FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('histone_catalog', 'UPDATE', OLD.pk_id_hm, USER()); END$$
CREATE TRIGGER trg_histone_ad AFTER DELETE ON histone_catalog FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('histone_catalog', 'DELETE', OLD.pk_id_hm, USER()); END$$

CREATE TRIGGER trg_tf_ai AFTER INSERT ON tf_catalog FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('tf_catalog', 'INSERT', NEW.pk_id_tf, USER()); END$$
CREATE TRIGGER trg_tf_au AFTER UPDATE ON tf_catalog FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('tf_catalog', 'UPDATE', OLD.pk_id_tf, USER()); END$$
CREATE TRIGGER trg_tf_ad AFTER DELETE ON tf_catalog FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('tf_catalog', 'DELETE', OLD.pk_id_tf, USER()); END$$

CREATE TRIGGER trg_da_ai AFTER INSERT ON accessibility_catalog FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('accessibility_catalog', 'INSERT', NEW.pk_id_da, USER()); END$$
CREATE TRIGGER trg_da_au AFTER UPDATE ON accessibility_catalog FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('accessibility_catalog', 'UPDATE', OLD.pk_id_da, USER()); END$$
CREATE TRIGGER trg_da_ad AFTER DELETE ON accessibility_catalog FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('accessibility_catalog', 'DELETE', OLD.pk_id_da, USER()); END$$

CREATE TRIGGER trg_tr_ai AFTER INSERT ON transcription_catalog FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('transcription_catalog', 'INSERT', NEW.pk_id_tr, USER()); END$$
CREATE TRIGGER trg_tr_au AFTER UPDATE ON transcription_catalog FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('transcription_catalog', 'UPDATE', OLD.pk_id_tr, USER()); END$$
CREATE TRIGGER trg_tr_ad AFTER DELETE ON transcription_catalog FOR EACH ROW BEGIN INSERT INTO audit_log (taula_afectada, accio, id_registre, usuari_mysql) VALUES ('transcription_catalog', 'DELETE', OLD.pk_id_tr, USER()); END$$

DELIMITER ;
