USE catchgene;

/*
--------------------------------------------------------------------
USERS ROLE ASSIGNMENT AND GRANT PERMISSIONS
--------------------------------------------------------------------
*/
DROP ROLE IF EXISTS 'rol_catchgene_reader', 'rol_catchgene_creator';
CREATE ROLE 'rol_catchgene_reader';
CREATE ROLE 'rol_catchgene_creator';
CREATE ROLE 'rol_admin';

GRANT ALL PRIVILEGES ON catchgene.* TO 'rol_admin';

GRANT SELECT ON catchgene.* TO 'rol_catchgene_reader';
GRANT EXECUTE ON PROCEDURE catchgene.sp_registrar_i_executar_consulta TO 'rol_catchgene_reader';
GRANT EXECUTE ON PROCEDURE catchgene.sp_comparar_experiments_fc TO 'rol_catchgene_reader';
GRANT EXECUTE ON FUNCTION catchgene.fn_log2_fold_change_exp TO 'rol_catchgene_reader';
GRANT EXECUTE ON FUNCTION catchgene.fn_classificar_expressio_gen TO 'rol_catchgene_reader';

GRANT 'rol_catchgene_reader' TO 'rol_catchgene_creator';

/*
--------------------------------------------------------------
STORED PROCEDURES FOR THE USER PART
--------------------------------------------------------------
*/
-- STORED PROCEDURE to control the permissions of the user_creator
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
            IF v_done THEN LEAVE bucle; END IF;

            SET @sql_grant = CONCAT('GRANT INSERT, UPDATE, DELETE ON catchgene.', v_taula, ' TO ''rol_catchgene_creator''');
            PREPARE stmt FROM @sql_grant;
            EXECUTE stmt;
            DEALLOCATE PREPARE stmt;
        END LOOP;
        CLOSE cur_taules;
        FLUSH PRIVILEGES;
    END

DELIMITER ;
CALL sp_assignar_permisos_creador();

-- STORED PROCEDURE to generate a new user. Both generating the insert to the table and the role
DROP PROCEDURE IF EXISTS sp_crear_usuari_catchgene;
DELIMITER $$

CREATE PROCEDURE sp_crear_usuari_catchgene(
        IN p_username VARCHAR(50),
        IN p_password VARCHAR(100),
        IN p_email VARCHAR(100),
        IN p_id_lab INT,
        IN p_tipus ENUM('READER', 'CREATOR'),
        IN p_extra VARCHAR(20)
    )
    BEGIN
        DECLARE v_new_user_id INT;
        DECLARE v_rol VARCHAR(30);

        INSERT INTO users (username, email, fk_id_lab) VALUES (p_username, p_email, p_id_lab);
        SET v_new_user_id = LAST_INSERT_ID();

        IF p_tipus = 'READER' THEN
            INSERT INTO users_readers (pk_fk_id_user, max_QxD)
            VALUES (v_new_user_id, COALESCE(CAST(p_extra AS UNSIGNED), 100));
            SET v_rol = 'rol_catchgene_reader';
        ELSE
            INSERT INTO users_creators (pk_fk_id_user, orcid) VALUES (v_new_user_id, p_extra);
            INSERT INTO users_readers (pk_fk_id_user, max_QxD) VALUES (v_new_user_id, 100);
            SET v_rol = 'rol_catchgene_creator';
        END IF;

        SET @sql_drop = CONCAT('DROP USER IF EXISTS ', QUOTE(p_username), '@\'localhost\'');
        PREPARE stmt0 FROM @sql_drop; EXECUTE stmt0; DEALLOCATE PREPARE stmt0;

        SET @sql_create = CONCAT('CREATE USER ', QUOTE(p_username), '@\'localhost\' IDENTIFIED BY ', QUOTE(p_password));
        PREPARE stmt1 FROM @sql_create; EXECUTE stmt1; DEALLOCATE PREPARE stmt1;

        SET @sql_grant = CONCAT('GRANT ', v_rol, ' TO ', QUOTE(p_username), '@\'localhost\'');
        PREPARE stmt2 FROM @sql_grant; EXECUTE stmt2; DEALLOCATE PREPARE stmt2;

        SET @sql_default = CONCAT('SET DEFAULT ROLE ', v_rol, ' TO ', QUOTE(p_username), '@\'localhost\'');
        PREPARE stmt3 FROM @sql_default; EXECUTE stmt3; DEALLOCATE PREPARE stmt3;

        FLUSH PRIVILEGES;
    END

DELIMITER ;
-- CALL sp_crear_usuari_catchgene('marc_creador', 'Pass123!', 'marc@crg.eu', 1, 'CREATOR', '0000-0002-1825-0097'); exemple de creacio d'usuari

-- STORED PROCEDURE to generate the roles for each user already inserted in the database givind a random password
DROP PROCEDURE IF EXISTS sp_sincronitzar_usuaris_mysql;
DELIMITER $$

CREATE PROCEDURE sp_sincronitzar_usuaris_mysql(
    IN p_password_defecte VARCHAR(100)
)
    BEGIN
        DECLARE v_done INT DEFAULT FALSE;
        DECLARE v_username VARCHAR(50);
        DECLARE v_es_creador INT DEFAULT 0;
        DECLARE v_rol VARCHAR(30);

        DECLARE cur_usuaris CURSOR FOR
            SELECT u.username,
                   (SELECT COUNT(*) FROM users_creators uc WHERE uc.pk_fk_id_user = u.pk_id_user)
            FROM users u;

        DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;

        OPEN cur_usuaris;
        bucle: LOOP
            FETCH cur_usuaris INTO v_username, v_es_creador;
            IF v_done THEN LEAVE bucle; END IF;

            IF v_es_creador > 0 THEN
                SET v_rol = 'rol_catchgene_creator';
            ELSE
                SET v_rol = 'rol_catchgene_reader';
            END IF;

            SET @sql_drop = CONCAT('DROP USER IF EXISTS ', QUOTE(v_username), '@\'localhost\'');
            PREPARE stmt0 FROM @sql_drop; EXECUTE stmt0; DEALLOCATE PREPARE stmt0;

            SET @sql_create = CONCAT('CREATE USER ', QUOTE(v_username), '@\'localhost\' IDENTIFIED BY ', QUOTE(p_password_defecte));
            PREPARE stmt1 FROM @sql_create; EXECUTE stmt1; DEALLOCATE PREPARE stmt1;

            SET @sql_grant = CONCAT('GRANT ', v_rol, ' TO ', QUOTE(v_username), '@\'localhost\'');
            PREPARE stmt2 FROM @sql_grant; EXECUTE stmt2; DEALLOCATE PREPARE stmt2;

            SET @sql_default = CONCAT('SET DEFAULT ROLE ', v_rol, ' TO ', QUOTE(v_username), '@\'localhost\'');
            PREPARE stmt3 FROM @sql_default; EXECUTE stmt3; DEALLOCATE PREPARE stmt3;
        END LOOP;
        CLOSE cur_usuaris;

        FLUSH PRIVILEGES;
    END

DELIMITER ;

-- STORED PROCEDURE to automatically register any change the user_creator does
DROP PROCEDURE IF EXISTS sp_registrar_auditoria;

DELIMITER $$

CREATE PROCEDURE sp_registrar_auditoria(
        IN p_taula VARCHAR(50),
        IN p_accio ENUM('INSERT', 'UPDATE', 'DELETE'),
        IN p_id_reg VARCHAR(50),
        IN p_detalls TEXT
    )
    SQL SECURITY DEFINER
    BEGIN
        DECLARE v_id_creator INT DEFAULT NULL;
        DECLARE v_next_log INT;

        SELECT uc.pk_fk_id_user INTO v_id_creator 
        FROM users u
        INNER JOIN users_creators uc ON u.pk_id_user = uc.pk_fk_id_user
        WHERE u.username = SUBSTRING_INDEX(USER(), '@', 1);

        IF v_id_creator IS NOT NULL THEN
            SELECT COALESCE(MAX(log_number), 0) + 1 INTO v_next_log
            FROM audit_log
            WHERE fk_fk_id_user = v_id_creator;

            INSERT INTO audit_log (fk_fk_id_user, log_number, table_modified, modification, id_modified, detalls)
            VALUES (v_id_creator, v_next_log, p_taula, p_accio, p_id_reg, p_detalls);
        END IF;
    END
DELIMITER ;

/*
---------------------------------------------------------------------------------
TRIGGERS to delimiter the autority of each user_creator
---------------------------------------------------------------------------------
*/
-- 1. EXPERIMENTS
DROP TRIGGER IF EXISTS trg_experiments_bi;
DELIMITER $$
CREATE TRIGGER trg_experiments_bi BEFORE INSERT ON experiments FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT username INTO v_amo FROM users WHERE pk_id_user = NEW.fk_fk_id_user;
        IF v_user_actual <> v_amo THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: No pots crear experiments assignant-los a un altre usuari.';
        END IF;
    END IF;
END
DELIMITER ;

DROP TRIGGER IF EXISTS trg_experiments_bu;
DELIMITER $$
CREATE TRIGGER trg_experiments_bu BEFORE UPDATE ON experiments FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT username INTO v_amo FROM users WHERE pk_id_user = OLD.fk_fk_id_user;
        IF v_user_actual <> v_amo THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Només pots modificar els teus propis experiments.';
        END IF;
    END IF;
END
DELIMITER ;

DROP TRIGGER IF EXISTS trg_experiments_bd;
DELIMITER $$
CREATE TRIGGER trg_experiments_bd BEFORE DELETE ON experiments FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT username INTO v_amo FROM users WHERE pk_id_user = OLD.fk_fk_id_user;
        IF v_user_actual <> v_amo THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Només pots eliminar els teus propis experiments.';
        END IF;
    END IF;
END
DELIMITER ;

-- 2. EXPRESSION
DROP TRIGGER IF EXISTS trg_expression_bi;
DELIMITER $$
CREATE TRIGGER trg_expression_bi BEFORE INSERT ON expression FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = NEW.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: No pots afegir expressió a un experiment aliè.';
        END IF;
    END IF;
END
DELIMITER ;

DROP TRIGGER IF EXISTS trg_expression_bu;
DELIMITER $$
CREATE TRIGGER trg_expression_bu BEFORE UPDATE ON expression FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: No pots modificar expressió d''un experiment aliè.';
        END IF;
    END IF;
END
DELIMITER ;

DROP TRIGGER IF EXISTS trg_expression_bd;
DELIMITER $$
CREATE TRIGGER trg_expression_bd BEFORE DELETE ON expression FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: No pots eliminar expressió d''un experiment aliè.';
        END IF;
    END IF;
END
DELIMITER ;
-- 1. ISA: exp_hm
DROP TRIGGER IF EXISTS trg_exp_hm_bi;
DELIMITER $$
CREATE TRIGGER trg_exp_hm_bi BEFORE INSERT ON exp_hm FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = NEW.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Experiment aliè.'; END IF;
    END IF;
END
DELIMITER ;

DROP TRIGGER IF EXISTS trg_exp_hm_bu;
DELIMITER $$
CREATE TRIGGER trg_exp_hm_bu BEFORE UPDATE ON exp_hm FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Experiment aliè.'; END IF;
    END IF;
END
DELIMITER ;

DROP TRIGGER IF EXISTS trg_exp_hm_bd;
DELIMITER $$
CREATE TRIGGER trg_exp_hm_bd BEFORE DELETE ON exp_hm FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Experiment aliè.'; END IF;
    END IF;
END
DELIMITER ;

-- 2. ISA: exp_tf
DROP TRIGGER IF EXISTS trg_exp_tf_bi;
DELIMITER $$
CREATE TRIGGER trg_exp_tf_bi BEFORE INSERT ON exp_tf FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = NEW.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Experiment aliè.'; END IF;
    END IF;
END
DELIMITER ;

DROP TRIGGER IF EXISTS trg_exp_tf_bu;
DELIMITER $$
CREATE TRIGGER trg_exp_tf_bu BEFORE UPDATE ON exp_tf FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Experiment aliè.'; END IF;
    END IF;
END
DELIMITER ;

DROP TRIGGER IF EXISTS trg_exp_tf_bd;
DELIMITER $$
CREATE TRIGGER trg_exp_tf_bd BEFORE DELETE ON exp_tf FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Experiment aliè.'; END IF;
    END IF;
END
DELIMITER ;

-- 3. ISA: exp_da
DROP TRIGGER IF EXISTS trg_exp_da_bi;
DELIMITER $$
CREATE TRIGGER trg_exp_da_bi BEFORE INSERT ON exp_da FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = NEW.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Experiment aliè.'; END IF;
    END IF;
END
DELIMITER ;

DROP TRIGGER IF EXISTS trg_exp_da_bu;
DELIMITER $$
CREATE TRIGGER trg_exp_da_bu BEFORE UPDATE ON exp_da FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Experiment aliè.'; END IF;
    END IF;
END
DELIMITER ;

DROP TRIGGER IF EXISTS trg_exp_da_bd;
DELIMITER $$
CREATE TRIGGER trg_exp_da_bd BEFORE DELETE ON exp_da FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Experiment aliè.'; END IF;
    END IF;
END
DELIMITER ;

-- 4. ISA: exp_tr
DROP TRIGGER IF EXISTS trg_exp_tr_bi;
DELIMITER $$
CREATE TRIGGER trg_exp_tr_bi BEFORE INSERT ON exp_tr FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = NEW.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Experiment aliè.'; END IF;
    END IF;
END
DELIMITER ;

DROP TRIGGER IF EXISTS trg_exp_tr_bu;
DELIMITER $$
CREATE TRIGGER trg_exp_tr_bu BEFORE UPDATE ON exp_tr FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Experiment aliè.'; END IF;
    END IF;
END
DELIMITER ;

DROP TRIGGER IF EXISTS trg_exp_tr_bd;
DELIMITER $$
CREATE TRIGGER trg_exp_tr_bd BEFORE DELETE ON exp_tr FOR EACH ROW
BEGIN
    DECLARE v_user_actual VARCHAR(50) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    DECLARE v_amo VARCHAR(50);
    IF EXISTS (SELECT 1 FROM users WHERE username = v_user_actual) THEN
        SELECT u.username INTO v_amo FROM experiments e JOIN users u ON e.fk_fk_id_user = u.pk_id_user WHERE e.pk_id_exp = OLD.pk_fk_id_exp;
        IF v_user_actual <> v_amo THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error: Experiment aliè.'; END IF;
    END IF;
END
DELIMITER ;

/*
---------------------------------
AUDIT_LOG TRIGGERS
---------------------------------
*/
-- experiments & expression
CREATE TRIGGER trg_experiments_ai AFTER INSERT ON experiments FOR EACH ROW CALL sp_registrar_auditoria('experiments', 'INSERT', NEW.pk_id_exp, CONCAT('Nou experiment (biosample: ', NEW.fk_id_biosample, ')'));
CREATE TRIGGER trg_experiments_au AFTER UPDATE ON experiments FOR EACH ROW CALL sp_registrar_auditoria('experiments', 'UPDATE', OLD.pk_id_exp, 'Experiment actualitzat');
CREATE TRIGGER trg_experiments_ad AFTER DELETE ON experiments FOR EACH ROW CALL sp_registrar_auditoria('experiments', 'DELETE', OLD.pk_id_exp, 'Experiment eliminat');

DROP TRIGGER IF EXISTS trg_expression_ai;

DELIMITER $$

CREATE TRIGGER trg_expression_ai AFTER INSERT ON expression FOR EACH ROW
BEGIN
    IF IFNULL(@skip_audit_expression, 0) = 0 THEN
        CALL sp_registrar_auditoria(
            'expression', 
            'INSERT', 
            CONCAT(NEW.pk_fk_id_exp, '-', NEW.pk_fk_id_gene), 
            CONCAT('Inserció individual valor expressió: ', NEW.expression_value)
        );
    END IF;
END

DELIMITER ;

CREATE TRIGGER trg_expression_au AFTER UPDATE ON expression FOR EACH ROW CALL sp_registrar_auditoria('expression', 'UPDATE', CONCAT(OLD.pk_fk_id_exp, '-', OLD.pk_fk_id_gene), CONCAT('Valor: ', OLD.expression_value, ' -> ', NEW.expression_value));
CREATE TRIGGER trg_expression_ad AFTER DELETE ON expression FOR EACH ROW CALL sp_registrar_auditoria('expression', 'DELETE', CONCAT(OLD.pk_fk_id_exp, '-', OLD.pk_fk_id_gene), CONCAT('Registre eliminat (valor: ', OLD.expression_value, ')'));

-- ISA
CREATE TRIGGER trg_exp_hm_ai AFTER INSERT ON exp_hm FOR EACH ROW CALL sp_registrar_auditoria('exp_hm', 'INSERT', NEW.pk_fk_id_exp, NULL);
CREATE TRIGGER trg_exp_hm_au AFTER UPDATE ON exp_hm FOR EACH ROW CALL sp_registrar_auditoria('exp_hm', 'UPDATE', OLD.pk_fk_id_exp, NULL);
CREATE TRIGGER trg_exp_hm_ad AFTER DELETE ON exp_hm FOR EACH ROW CALL sp_registrar_auditoria('exp_hm', 'DELETE', OLD.pk_fk_id_exp, NULL);

CREATE TRIGGER trg_exp_tf_ai AFTER INSERT ON exp_tf FOR EACH ROW CALL sp_registrar_auditoria('exp_tf', 'INSERT', NEW.pk_fk_id_exp, NULL);
CREATE TRIGGER trg_exp_tf_au AFTER UPDATE ON exp_tf FOR EACH ROW CALL sp_registrar_auditoria('exp_tf', 'UPDATE', OLD.pk_fk_id_exp, NULL);
CREATE TRIGGER trg_exp_tf_ad AFTER DELETE ON exp_tf FOR EACH ROW CALL sp_registrar_auditoria('exp_tf', 'DELETE', OLD.pk_fk_id_exp, NULL);

CREATE TRIGGER trg_exp_da_ai AFTER INSERT ON exp_da FOR EACH ROW CALL sp_registrar_auditoria('exp_da', 'INSERT', NEW.pk_fk_id_exp, NULL);
CREATE TRIGGER trg_exp_da_au AFTER UPDATE ON exp_da FOR EACH ROW CALL sp_registrar_auditoria('exp_da', 'UPDATE', OLD.pk_fk_id_exp, NULL);
CREATE TRIGGER trg_exp_da_ad AFTER DELETE ON exp_da FOR EACH ROW CALL sp_registrar_auditoria('exp_da', 'DELETE', OLD.pk_fk_id_exp, NULL);

CREATE TRIGGER trg_exp_tr_ai AFTER INSERT ON exp_tr FOR EACH ROW CALL sp_registrar_auditoria('exp_tr', 'INSERT', NEW.pk_fk_id_exp, NULL);
CREATE TRIGGER trg_exp_tr_au AFTER UPDATE ON exp_tr FOR EACH ROW CALL sp_registrar_auditoria('exp_tr', 'UPDATE', OLD.pk_fk_id_exp, NULL);
CREATE TRIGGER trg_exp_tr_ad AFTER DELETE ON exp_tr FOR EACH ROW CALL sp_registrar_auditoria('exp_tr', 'DELETE', OLD.pk_fk_id_exp, NULL);

-- Resta de taules
CREATE TRIGGER trg_biosamples_ai AFTER INSERT ON biosamples FOR EACH ROW CALL sp_registrar_auditoria('biosamples', 'INSERT', NEW.pk_id_biosample, NULL);
CREATE TRIGGER trg_biosamples_au AFTER UPDATE ON biosamples FOR EACH ROW CALL sp_registrar_auditoria('biosamples', 'UPDATE', OLD.pk_id_biosample, NULL);
CREATE TRIGGER trg_biosamples_ad AFTER DELETE ON biosamples FOR EACH ROW CALL sp_registrar_auditoria('biosamples', 'DELETE', OLD.pk_id_biosample, NULL);

CREATE TRIGGER trg_genes_ai AFTER INSERT ON genes FOR EACH ROW CALL sp_registrar_auditoria('genes', 'INSERT', NEW.pk_id_gene, NULL);
CREATE TRIGGER trg_genes_au AFTER UPDATE ON genes FOR EACH ROW CALL sp_registrar_auditoria('genes', 'UPDATE', OLD.pk_id_gene, NULL);
CREATE TRIGGER trg_genes_ad AFTER DELETE ON genes FOR EACH ROW CALL sp_registrar_auditoria('genes', 'DELETE', OLD.pk_id_gene, NULL);

CREATE TRIGGER trg_assemblies_ai AFTER INSERT ON assemblies FOR EACH ROW CALL sp_registrar_auditoria('assemblies', 'INSERT', NEW.pk_id_ass, NULL);
CREATE TRIGGER trg_assemblies_au AFTER UPDATE ON assemblies FOR EACH ROW CALL sp_registrar_auditoria('assemblies', 'UPDATE', OLD.pk_id_ass, NULL);
CREATE TRIGGER trg_assemblies_ad AFTER DELETE ON assemblies FOR EACH ROW CALL sp_registrar_auditoria('assemblies', 'DELETE', OLD.pk_id_ass, NULL);

CREATE TRIGGER trg_gene_go_ai AFTER INSERT ON gene_go FOR EACH ROW CALL sp_registrar_auditoria('gene_go', 'INSERT', CONCAT(NEW.pk_fk_id_GO, '-', NEW.pk_fk_id_gene), NULL);
CREATE TRIGGER trg_gene_go_au AFTER UPDATE ON gene_go FOR EACH ROW CALL sp_registrar_auditoria('gene_go', 'UPDATE', CONCAT(OLD.pk_fk_id_GO, '-', OLD.pk_fk_id_gene), NULL);
CREATE TRIGGER trg_gene_go_ad AFTER DELETE ON gene_go FOR EACH ROW CALL sp_registrar_auditoria('gene_go', 'DELETE', CONCAT(OLD.pk_fk_id_GO, '-', OLD.pk_fk_id_gene), NULL);

CREATE TRIGGER trg_gene_ass_ai AFTER INSERT ON gene_ass FOR EACH ROW CALL sp_registrar_auditoria('gene_ass', 'INSERT', CONCAT(NEW.pk_fk_id_ass, '-', NEW.pk_fk_id_gene), NULL);
CREATE TRIGGER trg_gene_ass_au AFTER UPDATE ON gene_ass FOR EACH ROW CALL sp_registrar_auditoria('gene_ass', 'UPDATE', CONCAT(OLD.pk_fk_id_ass, '-', OLD.pk_fk_id_gene), NULL);
CREATE TRIGGER trg_gene_ass_ad AFTER DELETE ON gene_ass FOR EACH ROW CALL sp_registrar_auditoria('gene_ass', 'DELETE', CONCAT(OLD.pk_fk_id_ass, '-', OLD.pk_fk_id_gene), NULL);

CREATE TRIGGER trg_tissues_ai AFTER INSERT ON tissues FOR EACH ROW CALL sp_registrar_auditoria('tissues', 'INSERT', NEW.pk_id_tissue, NULL);
CREATE TRIGGER trg_tissues_au AFTER UPDATE ON tissues FOR EACH ROW CALL sp_registrar_auditoria('tissues', 'UPDATE', OLD.pk_id_tissue, NULL);
CREATE TRIGGER trg_tissues_ad AFTER DELETE ON tissues FOR EACH ROW CALL sp_registrar_auditoria('tissues', 'DELETE', OLD.pk_id_tissue, NULL);

CREATE TRIGGER trg_organisms_ai AFTER INSERT ON organisms FOR EACH ROW CALL sp_registrar_auditoria('organisms', 'INSERT', NEW.pk_id_organism, NULL);
CREATE TRIGGER trg_organisms_au AFTER UPDATE ON organisms FOR EACH ROW CALL sp_registrar_auditoria('organisms', 'UPDATE', OLD.pk_id_organism, NULL);
CREATE TRIGGER trg_organisms_ad AFTER DELETE ON organisms FOR EACH ROW CALL sp_registrar_auditoria('organisms', 'DELETE', OLD.pk_id_organism, NULL);

CREATE TRIGGER trg_platforms_ai AFTER INSERT ON platforms FOR EACH ROW CALL sp_registrar_auditoria('platforms', 'INSERT', NEW.pk_id_platform, NULL);
CREATE TRIGGER trg_platforms_au AFTER UPDATE ON platforms FOR EACH ROW CALL sp_registrar_auditoria('platforms', 'UPDATE', OLD.pk_id_platform, NULL);
CREATE TRIGGER trg_platforms_ad AFTER DELETE ON platforms FOR EACH ROW CALL sp_registrar_auditoria('platforms', 'DELETE', OLD.pk_id_platform, NULL);

CREATE TRIGGER trg_gene_ontologies_ai AFTER INSERT ON gene_ontologies FOR EACH ROW CALL sp_registrar_auditoria('gene_ontologies', 'INSERT', NEW.pk_id_GO, NULL);
CREATE TRIGGER trg_gene_ontologies_au AFTER UPDATE ON gene_ontologies FOR EACH ROW CALL sp_registrar_auditoria('gene_ontologies', 'UPDATE', OLD.pk_id_GO, NULL);
CREATE TRIGGER trg_gene_ontologies_ad AFTER DELETE ON gene_ontologies FOR EACH ROW CALL sp_registrar_auditoria('gene_ontologies', 'DELETE', OLD.pk_id_GO, NULL);

CREATE TRIGGER trg_histone_ai AFTER INSERT ON histone_catalog FOR EACH ROW CALL sp_registrar_auditoria('histone_catalog', 'INSERT', NEW.pk_id_hm, NULL);
CREATE TRIGGER trg_histone_au AFTER UPDATE ON histone_catalog FOR EACH ROW CALL sp_registrar_auditoria('histone_catalog', 'UPDATE', OLD.pk_id_hm, NULL);
CREATE TRIGGER trg_histone_ad AFTER DELETE ON histone_catalog FOR EACH ROW CALL sp_registrar_auditoria('histone_catalog', 'DELETE', OLD.pk_id_hm, NULL);

CREATE TRIGGER trg_tf_ai AFTER INSERT ON tf_catalog FOR EACH ROW CALL sp_registrar_auditoria('tf_catalog', 'INSERT', NEW.pk_id_tf, NULL);
CREATE TRIGGER trg_tf_au AFTER UPDATE ON tf_catalog FOR EACH ROW CALL sp_registrar_auditoria('tf_catalog', 'UPDATE', OLD.pk_id_tf, NULL);
CREATE TRIGGER trg_tf_ad AFTER DELETE ON tf_catalog FOR EACH ROW CALL sp_registrar_auditoria('tf_catalog', 'DELETE', OLD.pk_id_tf, NULL);

CREATE TRIGGER trg_da_ai AFTER INSERT ON accessibility_catalog FOR EACH ROW CALL sp_registrar_auditoria('accessibility_catalog', 'INSERT', NEW.pk_id_da, NULL);
CREATE TRIGGER trg_da_au AFTER UPDATE ON accessibility_catalog FOR EACH ROW CALL sp_registrar_auditoria('accessibility_catalog', 'UPDATE', OLD.pk_id_da, NULL);
CREATE TRIGGER trg_da_ad AFTER DELETE ON accessibility_catalog FOR EACH ROW CALL sp_registrar_auditoria('accessibility_catalog', 'DELETE', OLD.pk_id_da, NULL);

CREATE TRIGGER trg_tr_ai AFTER INSERT ON transcription_catalog FOR EACH ROW CALL sp_registrar_auditoria('transcription_catalog', 'INSERT', NEW.pk_id_tr, NULL);
CREATE TRIGGER trg_tr_au AFTER UPDATE ON transcription_catalog FOR EACH ROW CALL sp_registrar_auditoria('transcription_catalog', 'UPDATE', OLD.pk_id_tr, NULL);
CREATE TRIGGER trg_tr_ad AFTER DELETE ON transcription_catalog FOR EACH ROW CALL sp_registrar_auditoria('transcription_catalog', 'DELETE', OLD.pk_id_tr, NULL);
