DROP DATABASE IF EXISTS catchgene;

CREATE DATABASE IF NOT EXISTS catchgene;

use catchgene;

/*
-------------------------------------------------------------------------------------------
TABLES for the BIOSAMPLES PART
-------------------------------------------------------------------------------------------
*/
CREATE TABLE IF NOT EXISTS tissues (
    pk_id_tissue INT NOT NULL AUTO_INCREMENT PRIMARY KEY COMMENT 'Identificador únic del teixit anatòmic',
    name_tissue VARCHAR(100) NOT NULL COMMENT 'Nom del teixit o òrgan biològic'
) COMMENT = 'Catàleg de teixits anatòmics i òrgans estudiats';

CREATE TABLE IF NOT EXISTS organisms(
    pk_id_organism int NOT NULL AUTO_INCREMENT PRIMARY KEY COMMENT "Identificador únic de l'organisme",
    scientific_name varchar(50) UNIQUE NOT NULL COMMENT "Nom científic de l'organisme i clau candidata",
    nom_cat varchar(50) COMMENT "Nom vulgar de l'organisme",
    taxid int UNIQUE NOT NULL COMMENT "Identificador internacional de l'organisme i clau candidata"
) COMMENT = 'Catàleg dels organismes estudiats';

CREATE TABLE IF NOT EXISTS biosamples(
    pk_id_biosample int NOT NULL AUTO_INCREMENT PRIMARY KEY COMMENT 'Identificador únic de la mostra',
    purchase_lot int COMMENT "Valor que pot quedar NULL sobretot en mostres provinents de repositoris públics",
    age decimal(10,2) COMMENT "Admet NULL perquè alguns experiments públics no publiquen l'edat del donant. Dades reals en anys.",
    sex varchar(20) COMMENT "Admet NULL quan el sexe no consta o és una barreja de mostres. Dada real d'ENCODE / EMBL-EBI.'",
    name_bios varchar(50) UNIQUE NOT NULL COMMENT "Nom únic de cada mostra",
    fk_id_tissue int COMMENT "FK del teixit específic per a cada mostra",
    fk_id_organism int COMMENT "FK de l'organisme específic per a cada mostra",
    CONSTRAINT age_unsigned CHECK (age >= 0)
) COMMENT = "Catàleg de mostres biològiques provinents d'un únic organisme i un únic teixit. D'una mostra es poden fer varis experiments";
    -- foreign keys biosamples
ALTER TABLE biosamples 
    ADD CONSTRAINT bios_tis 
        FOREIGN KEY (fk_id_tissue) REFERENCES tissues(pk_id_tissue)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    ADD CONSTRAINT bios_org 
        FOREIGN KEY (fk_id_organism) REFERENCES organisms(pk_id_organism)
        ON UPDATE CASCADE ON DELETE RESTRICT;




/*
-------------------------------------------------------------------------------------------
TABLES for the users PART
-------------------------------------------------------------------------------------------
*/
CREATE TABLE IF NOT EXISTS laboratories (
    pk_id_lab int NOT NULL AUTO_INCREMENT PRIMARY KEY COMMENT "Identificador únic del laboratori que ha fet un experiment",
    institucio varchar(50) NOT NULL UNIQUE COMMENT "Nom del laboratori",
    url_lab varchar(100) COMMENT "Link web del laboratori"
) COMMENT = "Catàleg dels laboratoris que han realitzat els experiments que tenim a la BBDD";

CREATE TABLE IF NOT EXISTS users (
    pk_id_user int NOT NULL AUTO_INCREMENT PRIMARY KEY COMMENT "Identificador únic dels usuaris de la BBDD",
    username varchar(50) NOT NULL UNIQUE COMMENT "Nom d'usuari de la persona que pot utilitzar la BBDD",
    email varchar(100) NOT NULL UNIQUE COMMENT "Email de la persona que pot utilitzar la BBDD",
    fk_id_lab int COMMENT "FK del laboratori d'on prové la persona que pot utilitzar la BBDD"
) COMMENT = "Catàleg dels usuaris de la BBDD. Tots venen d'un laboratori concret i es distingeixen entre creadors i lectors";
-- foreign keys
ALTER TABLE users
    ADD CONSTRAINT user_lab
        FOREIGN KEY (fk_id_lab) REFERENCES laboratories(pk_id_lab)
        ON UPDATE CASCADE ON DELETE RESTRICT;

-- tables ISA
CREATE TABLE IF NOT EXISTS users_creators (
    pk_fk_id_user int NOT NULL PRIMARY KEY COMMENT "Identificador únic dels usuaris que fan experiments i els podran entrar a la BBDD",
    orcid varchar(19) UNIQUE COMMENT "Número únic de cada científic que treballa en un laboratori del consorci"
) COMMENT = "Catàleg dels usuaris creadors";
CREATE TABLE IF NOT EXISTS users_readers (
    pk_fk_id_user int NOT NULL PRIMARY KEY COMMENT "Identificador únic dels usuaris que només poden fer consultes a la BBDD",
    max_QxD int DEFAULT 100 COMMENT "Número màxim de consultes per dia per evitar automatitzacions absurdes"
) COMMENT = "Catàleg dels usuaris lectors";

-- foreign keys
ALTER TABLE users_creators
    ADD CONSTRAINT fk_user_creator
        FOREIGN KEY (pk_fk_id_user) REFERENCES users(pk_id_user)
        ON UPDATE CASCADE ON DELETE CASCADE;
ALTER TABLE users_readers
    ADD CONSTRAINT fk_user_readers
        FOREIGN KEY (pk_fk_id_user) REFERENCES users(pk_id_user)
        ON UPDATE CASCADE ON DELETE CASCADE;

CREATE TABLE IF NOT EXISTS audit_log (
    fk_fk_id_user INT NOT NULL COMMENT "FK de l'usuari creador que CRUD la database",
    log_number INT NOT NULL COMMENT "Número de l'auditoria feta per un creador. Cada creador té el seu recompte",
    table_modified VARCHAR(50) NOT NULL COMMENT "Nom de la taula on s'ha fet l'acció",
    modification ENUM('INSERT', 'UPDATE', 'DELETE') NOT NULL COMMENT "Tipus d'operació realitzada",
    id_modified VARCHAR(50) NOT NULL COMMENT 'Clau primària del registre afectat',
    date_audit TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT "Data i hora exacta de l'acció",
    detalls TEXT COMMENT 'Informació addicional del canvi',
    CONSTRAINT pk_audit_log PRIMARY KEY (fk_fk_id_user, log_number)
) COMMENT = "Taula de registre d'auditoria de les modificacions fetes pels usuaris creadors";
-- foreign keys
ALTER TABLE audit_log
    ADD CONSTRAINT ual_us_crea
        FOREIGN KEY (fk_fk_id_user) REFERENCES users_creators(pk_fk_id_user)
        ON UPDATE CASCADE ON DELETE CASCADE;

CREATE TABLE IF NOT EXISTS queries (
    fk_fk_id_user int NOT NULL COMMENT "FK de l'usuari lector que fa la consulta",
    query_number int NOT NULL COMMENT "Número de la consulta feta per un lector. Cada lector té el seu recompte",
    target_topic ENUM('genes', 'tissues', 'organisms', 'experiments', 'calcul', 'general') DEFAULT 'general' COMMENT "Camp per a estructurar les consultes basat en 4 taules principals, un càlcul específic o general per la resta",
    query_text TEXT NOT NULL COMMENT "On queda registrada la consulta feta",
    date_query TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT "Establiment automàtic de la data on s'ha fet la consulta",
    CONSTRAINT pk_user_queries PRIMARY KEY (fk_fk_id_user, query_number) COMMENT "Establiment de l'identificador únic com una combinació de l'usuari lector i el número de consulta"
) COMMENT = "Catàleg de les consultes fetes pels usuaris lectors";
-- foreign keys
ALTER TABLE queries
    ADD CONSTRAINT uq_us_read
        FOREIGN KEY (fk_fk_id_user) REFERENCES users_readers(pk_fk_id_user)
        ON UPDATE CASCADE ON DELETE CASCADE;




/*
-------------------------------------------------------------------------------------------
TABLES for the EXPERIMENTS part
-------------------------------------------------------------------------------------------
*/
CREATE TABLE IF NOT EXISTS platforms(
    pk_id_platform int NOT NULL AUTO_INCREMENT PRIMARY KEY  COMMENT 'Identificador únic de la plataforma de seqüenciació',
    name_platform varchar(100) NOT NULL COMMENT "Nom de la plataforma de seqüenciació amb què s'ha fet l'experiment"
) COMMENT = "Catàleg de plataformes de seqüenciació amb què s'han fet els experiments";

CREATE TABLE IF NOT EXISTS histone_catalog (
    pk_id_hm int NOT NULL PRIMARY KEY COMMENT "Identificador únic del catàleg de marques d'histona que s'han utilitzat en els experiments",
    name_hm varchar(20) NOT NULL UNIQUE COMMENT "Nom de la marca d'histona"
) COMMENT = "Catàleg de les marques d'histona que s'han utilitzat en els experiments";

CREATE TABLE IF NOT EXISTS tf_catalog (
    pk_id_tf int NOT NULL PRIMARY KEY COMMENT "Identificador únic del catàleg de factors de transcripció que s'han utilitzat en els experiments",
    name_tf varchar(20) NOT NULL UNIQUE COMMENT "Nom del factor de transcripció"
) COMMENT = "Catàleg dels factors de transcripció dels quals s'han fet ChIP-Seq i obtingut dades de seqüenciació";

CREATE TABLE IF NOT EXISTS accessibility_catalog (
    pk_id_da int NOT NULL PRIMARY KEY COMMENT "Identificador únic de la tècnica d'accessibilitat utilitzada",
    name_da varchar(20) NOT NULL UNIQUE COMMENT "Nom de la tècnica d'accessibilitat utilitzada"
) COMMENT = "Catàleg de les tècniques d'accessibilitat al ADN amb les que s'ha obtingut dades de seqüenciació";
CREATE TABLE IF NOT EXISTS transcription_catalog(
    pk_id_tr int NOT NULL PRIMARY KEY COMMENT "Identificador únic de la tècnica de transcripció utilitzada",
    name_tr varchar(20) NOT NULL COMMENT "Nom de la tècnica de transcripció utilitzada"
) COMMENT = "Catàleg de les tècniques d'obtenció de l'RNA amb les que s'ha obtingut dades de seqüenciació";

CREATE TABLE IF NOT EXISTS experiments(
    pk_id_exp int NOT NULL AUTO_INCREMENT PRIMARY KEY COMMENT "Identificador únic de cada experiment",
    date_sequencing DATE NOT NULL DEFAULT '2001-01-01' COMMENT "Data on es va seqüenciar l'experiment en cas de no haver-n'hi establert 2001-01-01 per default",
    fk_id_biosample int COMMENT "FK de la mostra d'on s'ha fet l'experiment de seqüenciació",
    fk_id_platform int COMMENT "FK de la plataforma amb què s'ha fet la seqüenciació",
    fk_fk_id_user int COMMENT "FK de l'usuari que ha fet l'experiment"
) COMMENT = "Catàleg dels experiments de seqüenciació de la BBDD. Conté la informació de seqüenciació per a cada gen";
-- foreign keys
    ALTER TABLE experiments 
        ADD CONSTRAINT exp_plat 
            FOREIGN KEY (fk_id_platform) REFERENCES platforms(pk_id_platform)
            ON UPDATE CASCADE ON DELETE RESTRICT,
        ADD CONSTRAINT exp_bios 
            FOREIGN KEY (fk_id_biosample) REFERENCES biosamples(pk_id_biosample)
            ON UPDATE CASCADE ON DELETE RESTRICT,
        ADD CONSTRAINT exp_us_creat 
            FOREIGN KEY (fk_fk_id_user) REFERENCES users_creators(pk_fk_id_user)
            ON UPDATE CASCADE ON DELETE RESTRICT;



-- tables ISA
CREATE TABLE IF NOT EXISTS exp_hm(
    pk_fk_id_exp int NOT NULL PRIMARY KEY COMMENT "Identificador únic de cada experiment de marques d'histona que prové de l'identificador únic de l'experiment",
    fk_id_hm int NOT NULL COMMENT "FK del catàleg de marques d'histona específic per cada experiment",
    antibody varchar(50) COMMENT "Anticòs utilitzat en l'experiment contra una de les marques d'histona"
) COMMENT = "Relació de cada experiment fet amb anticossos contra les marques d'histona";
CREATE TABLE IF NOT EXISTS exp_tf(
    pk_fk_id_exp int NOT NULL PRIMARY KEY  COMMENT "Identificador únic de cada experiment de ChIP-seq amb factors de transcripció que prové de l'identificador únic de l'experiment",
    fk_id_tf int NOT NULL COMMENT "FK del catàleg de factors de transcripció específic per cada experiment",
    antibody varchar(50) COMMENT "Anticòs utilitzat en l'experiment contra un dels factors de transcripció"
) COMMENT = "Relació de cada experiment fet amb anticossos contra factors de transcripció";
CREATE TABLE IF NOT EXISTS exp_da(
    pk_fk_id_exp int NOT NULL PRIMARY KEY COMMENT "Identificador únic de cada experiment d'accessibilitat al DNA que prové de l'identificador únic de l'experiment",
    fk_id_da int NOT NULL COMMENT "FK del catàleg de tècniques d'accessibilitat al DNA específic per cada experiment",
    technique_used varchar(100) NOT NULL COMMENT "Especificacions de la tècnica d'accessibilitat al DNA especifica de cada tècnica"
) COMMENT = "Relació de cada experiment fet amb tècniques d'accessibilitat al DNA";
CREATE TABLE IF NOT EXISTS exp_tr(
    pk_fk_id_exp int NOT NULL PRIMARY KEY COMMENT "Identificador únic de cada experiment de transcripció que prové de l'identificador únic de l'experiment",
    fk_id_tr int NOT NULL COMMENT "FK del catàleg de tècniques de transcripció específic per cada experiment",
    rna_extraction_kit varchar(100) COMMENT "Especificacions de la tècnica de transcripció especifica de cada tècnica"
) COMMENT = "Relació de cada experiment fet directament de transcriptòmica";

-- foreign keys
ALTER TABLE exp_hm 
    ADD CONSTRAINT exp_exphm 
        FOREIGN KEY (pk_fk_id_exp) REFERENCES experiments(pk_id_exp)
        ON UPDATE CASCADE ON DELETE CASCADE,
    ADD CONSTRAINT hm_exphm 
        FOREIGN KEY (fk_id_hm) REFERENCES histone_catalog(pk_id_hm)
        ON UPDATE CASCADE ON DELETE RESTRICT;
ALTER TABLE exp_tr 
    ADD CONSTRAINT exp_exptr 
        FOREIGN KEY (pk_fk_id_exp) REFERENCES experiments(pk_id_exp)
        ON UPDATE CASCADE ON DELETE CASCADE,
    ADD CONSTRAINT tr_exptr 
        FOREIGN KEY (fk_id_tr) REFERENCES transcription_catalog(pk_id_tr)
        ON UPDATE CASCADE ON DELETE RESTRICT;
ALTER TABLE exp_tf 
    ADD CONSTRAINT exp_exptf
        FOREIGN KEY (pk_fk_id_exp) REFERENCES experiments(pk_id_exp)
        ON UPDATE CASCADE ON DELETE CASCADE,
    ADD CONSTRAINT tf_exptf
        FOREIGN KEY (fk_id_tf) REFERENCES tf_catalog(pk_id_tf)
        ON UPDATE CASCADE ON DELETE RESTRICT;
ALTER TABLE exp_da 
    ADD CONSTRAINT exp_expda
        FOREIGN KEY (pk_fk_id_exp) REFERENCES experiments(pk_id_exp)
        ON UPDATE CASCADE ON DELETE CASCADE,
    ADD CONSTRAINT da_expda
        FOREIGN KEY (fk_id_da) REFERENCES accessibility_catalog(pk_id_da)
        ON UPDATE CASCADE ON DELETE RESTRICT;

/*
-------------------------------------------------------------------------------------------
TABLES for the GENES part
-------------------------------------------------------------------------------------------
*/
CREATE TABLE IF NOT EXISTS assemblies(
    pk_id_ass int NOT NULL AUTO_INCREMENT PRIMARY KEY COMMENT "Identificador únic de cada assembly",
    url_link varchar(255) NOT NULL UNIQUE COMMENT "Obligatori (NOT NULL) i únic. URL construïda dinàmicament cap a la fitxa real de l'assemblatge a Ensembl/NCBI.",
    busco_score decimal(10,2) COMMENT "Puntuació de completesa genòmica BUSCO (%) simulada/estimada per a l'assembly.",
    name_ass varchar(100) COMMENT "Nom oficial de l'assembly extret de l'Ensembl",
    date_of_release DATE COMMENT "Data de publicació de l'assembly extreta de l'Ensembl",
    version_ass varchar(50) NOT NULL UNIQUE COMMENT "Codi d'accés de l'assembly extreta de l'Ensembl",
    fk_id_organism int COMMENT "FK que vincula l'assembly a l'organisme al qual pertany"
) COMMENT = "Catàleg d'assemblies on hi ha la posició genòmica de cada gen. Cada organisme pot tenir varis assemblies";

    -- foreign keys
ALTER TABLE assemblies 
    ADD CONSTRAINT ass_org 
        FOREIGN KEY (fk_id_organism) REFERENCES organisms(pk_id_organism)
        ON UPDATE CASCADE ON DELETE RESTRICT;

CREATE TABLE IF NOT EXISTS gene_ontologies(
    pk_id_GO int NOT NULL AUTO_INCREMENT PRIMARY KEY COMMENT "Identificador únic de cada GO per a la BBDD",
    desc_GO TEXT COMMENT "Descripció funcional real extreta d'UniProt / Gene Ontology",
    GO_number varchar(15) NOT NULL UNIQUE COMMENT "Identificador oficial real (ex. GO:0003677) extret d'UniProt / Gene Ontology"
) COMMENT = "Catàleg dels GO que poden tenir els gens presents a la BBDD";

CREATE TABLE IF NOT EXISTS genes(
    pk_id_gene int NOT NULL AUTO_INCREMENT PRIMARY KEY COMMENT "Identificador únic de cada gen per a la BBDD",
    name_gene varchar(50) UNIQUE COMMENT "Símbol oficial real del gen extret d'UniProt / EMBL-EBI.",
    description_gene TEXT COMMENT "Nom complet i funció biològica real de la proteïna extreta d'UniProt."
) COMMENT = "Catàleg dels gens dels quals es té informació en la BBDD";

/*
-------------------------------------------------------------------------------------------
Intermediate tables
-------------------------------------------------------------------------------------------
*/
CREATE TABLE IF NOT EXISTS gene_go(
    pk_fk_id_GO int NOT NULL COMMENT "FK que vincula cada gen amb els diferents GO",
    pk_fk_id_gene int NOT NULL COMMENT "FK que vincula cada GO amb els diferents gens",
    CONSTRAINT pk_id_gene_go PRIMARY KEY (pk_fk_id_GO, pk_fk_id_gene) COMMENT "Constraint que fa que les dues FKs siguin la PK"
) COMMENT = "Relació entre els gens i els GO";

-- foreign keys
ALTER TABLE gene_go 
    ADD CONSTRAINT GGO_go 
        FOREIGN KEY (pk_fk_id_GO) REFERENCES gene_ontologies(pk_id_GO)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    ADD CONSTRAINT GGO_gene 
        FOREIGN KEY (pk_fk_id_gene) REFERENCES genes(pk_id_gene)
        ON UPDATE CASCADE ON DELETE RESTRICT;

CREATE TABLE IF NOT EXISTS gene_ass(
    pk_fk_id_ass int NOT NULL COMMENT "FK que vincula cada assembly amb els diferents gens",
    pk_fk_id_gene int NOT NULL COMMENT "FK que vincula cada gen amb els diferents assemblies",
    TSS int COMMENT "Transcription Start Site simulat a la longitud proteica d'UniProt.",
    TES int COMMENT "Transcription End Site simulat a la longitud proteica d'UniProt",
    gene_length decimal(10,2) GENERATED ALWAYS AS (ABS(TES - TSS)) STORED COMMENT "Columna calculada automàticament (TES - TSS) en parells de bases independentment de l'string positiva o negativa",
    CONSTRAINT pk_id_gene_ass PRIMARY KEY (pk_fk_id_ass, pk_fk_id_gene) COMMENT "Constraint que fa que les dues FKs siguin la PK"
) COMMENT = "Relació entre els gens i els assemblies. On cada gen té una posicio inicial i final diferent i àdhuc una llargada diferent";

-- foreign keys
ALTER TABLE gene_ass 
    ADD CONSTRAINT GA_assembly 
        FOREIGN KEY (pk_fk_id_ass) REFERENCES assemblies(pk_id_ass)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    ADD CONSTRAINT GA_gene 
        FOREIGN KEY (pk_fk_id_gene) REFERENCES genes(pk_id_gene)
        ON UPDATE CASCADE ON DELETE RESTRICT;

CREATE TABLE IF NOT EXISTS expression (
    pk_fk_id_exp INT NOT NULL COMMENT "FK que vincula cada experiment amb els diferents gens",
    pk_fk_id_gene INT NOT NULL COMMENT "FK que vincula cada gen amb els diferents experiments",
    expression_value DECIMAL(10, 2) NOT NULL COMMENT "Valor real en TPM (EMBL-EBI RNA-seq) o senyal simulada (HM/TF/DA d'ENCODE)",
    gene_expressed ENUM('YES', 'NO') COMMENT "Assignat dinàmicament per trigger segons el llindar de la tècnica (TR>=5, DA>=2, TF/HM>=1)",
    CONSTRAINT pk_id_expression PRIMARY KEY (pk_fk_id_exp, pk_fk_id_gene) COMMENT "Constraint que fa que les dues FKs siguin la PK",
    CONSTRAINT chk_expression_positive CHECK (expression_value >= 0)
) COMMENT = "Relació entre els gens i els experiments. Cada gen té un valor diferent en cada experiment";

ALTER TABLE expression 
    ADD CONSTRAINT exp_expression 
        FOREIGN KEY (pk_fk_id_exp) REFERENCES experiments(pk_id_exp)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    ADD CONSTRAINT gen_expression 
        FOREIGN KEY (pk_fk_id_gene) REFERENCES genes(pk_id_gene)
        ON UPDATE CASCADE ON DELETE RESTRICT;



/*
-------------------------------------------------------------------------------------------
TRIGGERS
-------------------------------------------------------------------------------------------
*/
-- trigger to give a quality answer over if a value is expressed or not based on a threshold different for each technique
DELIMITER $$

CREATE TRIGGER trg_threshold_signal_type
BEFORE INSERT ON expression
FOR EACH ROW
BEGIN
    DECLARE llindar DECIMAL(10, 2) DEFAULT 5.00;

    IF EXISTS (SELECT 1 FROM exp_tr WHERE pk_fk_id_exp = NEW.pk_fk_id_exp) THEN
        SET llindar = 5.00;
        
    ELSEIF EXISTS (SELECT 1 FROM exp_da WHERE pk_fk_id_exp = NEW.pk_fk_id_exp) THEN
        SET llindar = 2.00;
        
    ELSEIF EXISTS (SELECT 1 FROM exp_tf WHERE pk_fk_id_exp = NEW.pk_fk_id_exp) 
        OR EXISTS (SELECT 1 FROM exp_hm WHERE pk_fk_id_exp = NEW.pk_fk_id_exp) THEN
        SET llindar = 1.00;
    END IF;

    IF NEW.expression_value >= llindar THEN
        SET NEW.gene_expressed = 'YES';
    ELSE
        SET NEW.gene_expressed = 'NO';
    END IF;
END

DELIMITER ;

-- trigger to block the number of queries a reader is allowed to do per day
DELIMITER $$

CREATE TRIGGER check_max_queries_per_day
BEFORE INSERT ON queries
FOR EACH ROW
BEGIN
    DECLARE consultes_avui INT;
    DECLARE limit_usuari INT;

    SELECT COUNT(*) INTO consultes_avui
    FROM queries
    WHERE fk_fk_id_user = NEW.fk_fk_id_user
      AND DATE(date_query) = CURDATE();

    SELECT max_QxD INTO limit_usuari
    FROM users_readers
    WHERE pk_fk_id_user = NEW.fk_fk_id_user;

    IF consultes_avui >= limit_usuari THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Error: Has superat el límit màxim de consultes diàries (max_QxD).';
    END IF;
END

DELIMITER ;

-- trigger to block inserting an experiment with the sequencing date in the future
DELIMITER $$

CREATE TRIGGER check_sequencing_date
BEFORE INSERT ON experiments
FOR EACH ROW
BEGIN
    IF NEW.date_sequencing > CURDATE() THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Error: La data de seqüenciació no pot ser futura.';
    END IF;
END

DELIMITER ;

/*
-------------------------------------------------------------------------------------
EVENTS
-------------------------------------------------------------------------------------
*/

-- event 
SET GLOBAL event_scheduler = ON;

DELIMITER $$

DROP EVENT IF EXISTS evt_neteja_queries_antigues$$

CREATE EVENT evt_neteja_queries_antigues
ON SCHEDULE EVERY 1 MONTH
STARTS CURRENT_TIMESTAMP
COMMENT 'Esborra mensualment les consultes de la taula queries amb més d''1 any d''antiguitat'
DO
BEGIN
    DELETE FROM queries
    WHERE date_query < DATE_SUB(NOW(), INTERVAL 1 YEAR);
END

DELIMITER ;

/*
-------------------------------------------------------------------------------------------
UDFs
-------------------------------------------------------------------------------------------
*/

-- UDF01 Log2FC between two different experiments
DROP FUNCTION IF EXISTS fn_log2_fold_change_exp;

DELIMITER $$

CREATE FUNCTION fn_log2_fold_change_exp(
        p_name_gene VARCHAR(50),
        p_id_exp_tractament INT,
        p_id_exp_control INT
    )
    RETURNS DECIMAL(10,2)
    READS SQL DATA
    BEGIN
        DECLARE v_val_tractament DECIMAL(10,2);
        DECLARE v_val_control DECIMAL(10,2);
        DECLARE v_msg VARCHAR(255);

        -- Obtain expression value from experiment1
        SELECT ex.expression_value INTO v_val_tractament
            FROM expression ex
            INNER JOIN genes g ON ex.pk_fk_id_gene = g.pk_id_gene
            WHERE g.name_gene = p_name_gene
              AND ex.pk_fk_id_exp = p_id_exp_tractament;

        -- Obtain expression value from experiment2
        SELECT ex.expression_value INTO v_val_control
            FROM expression ex
            INNER JOIN genes g ON ex.pk_fk_id_gene = g.pk_id_gene
            WHERE g.name_gene = p_name_gene
              AND ex.pk_fk_id_exp = p_id_exp_control;

        -- In case an experiment doesn't have a value return error
        IF v_val_tractament IS NULL AND v_val_control IS NULL THEN
            SET v_msg = CONCAT('Error: Els experiments ', p_id_exp_tractament, ' i ', p_id_exp_control, ' no tenen valors per a comprovar.');
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
        ELSEIF v_val_tractament IS NULL THEN
            SET v_msg = CONCAT('Error: L''experiment ', p_id_exp_tractament, ' no té valors per a comprovar.');
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
        ELSEIF v_val_control IS NULL THEN
            SET v_msg = CONCAT('Error: L''experiment ', p_id_exp_control, ' no té valors per a comprovar.');
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
        END IF;

        -- Càlcul del Log2 Fold Change amb pseudocount de 0.01
        RETURN ROUND(LOG2((v_val_tractament + 0.01) / (v_val_control + 0.01)), 4);
    END

DELIMITER ;

-- UDF02 - Function to return a quality value to the quantitative values of the data in expression
DROP FUNCTION IF EXISTS fn_classificar_expressio_gen;

DELIMITER $$


CREATE FUNCTION fn_classificar_expressio_gen(
        p_valor DECIMAL(10,2), 
        p_tipus ENUM('TR', 'DA', 'TF', 'HM')
    )
    RETURNS VARCHAR(30)
    DETERMINISTIC
    BEGIN
        DECLARE v_llindar DECIMAL(10,2);

        -- Same structure than in the trigger
        SET v_llindar = CASE p_tipus
            WHEN 'TR' THEN 5.00
            WHEN 'DA' THEN 2.00
            ELSE 1.00
        END;

        IF p_valor < v_llindar THEN
            RETURN 'Sense senyal';
        ELSEIF p_valor < (v_llindar * 10) THEN
            RETURN CONCAT('Senyal baixa: menys de 10 cops el valor llindar:',v_llindar);
        ELSEIF p_valor < (v_llindar * 50) THEN
            RETURN CONCAT('Senyal moderada: més de 10 cops però menys de 50 que el valor llindar:',v_llindar);
        ELSE
            RETURN CONCAT('Senyal alta: 50 cops més gran que el valor llindar:',v_llindar);
        END IF;
    END

DELIMITER ;


/*
-------------------------------------------------------------------------------------------
STORED PROCEDURES to work with the database
-------------------------------------------------------------------------------------------
*/

-- STORED PROCEDURE to register the queries automatically
DROP PROCEDURE IF EXISTS sp_registrar_i_executar_consulta;

DELIMITER $$

CREATE PROCEDURE sp_registrar_i_executar_consulta(
    IN p_username VARCHAR(50),
    IN p_topic ENUM('genes', 'tissues', 'organisms', 'experiments', 'calcul', 'general'),
    IN p_query_text TEXT
)
    SQL SECURITY DEFINER -- Granting reader users to insert in queries only when applying the procedure
    BEGIN
        DECLARE v_id_user INT DEFAULT NULL;
        DECLARE v_seguent_num INT;
        DECLARE v_topic_final ENUM('genes', 'tissues', 'organisms', 'experiments', 'calcul', 'general');
        DECLARE v_sql_neta TEXT;

        -- Check the username pk and its role as a reader
        SELECT ur.pk_fk_id_user INTO v_id_user
            FROM users u
            INNER JOIN users_readers ur ON u.pk_id_user = ur.pk_fk_id_user
            WHERE u.username = p_username;

        IF v_id_user IS NULL THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error: El username no existeix o no té permisos de lector (users_readers).';
        END IF;

        -- Check that the user just does a SELECT query
        SET v_sql_neta = UPPER(TRIM(p_query_text));
        IF v_sql_neta NOT LIKE 'SELECT%' THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Error de seguretat: Els lectors només poden executar consultes SELECT.';
        END IF;

        -- Assign the topic of the query
        IF p_topic IS NOT NULL THEN
            SET v_topic_final = p_topic;
        ELSEIF v_sql_neta LIKE '%GENES%' OR v_sql_neta LIKE '%GENE_%' OR v_sql_neta LIKE '%EXPRESSION%' THEN
            SET v_topic_final = 'genes';
        ELSEIF v_sql_neta LIKE '%TISSUES%' THEN
            SET v_topic_final = 'tissues';
        ELSEIF v_sql_neta LIKE '%ORGANISMS%' OR v_sql_neta LIKE '%ASSEMBLIES%' THEN
            SET v_topic_final = 'organisms';
        ELSEIF v_sql_neta LIKE '%EXPERIMENTS%' OR v_sql_neta LIKE '%BIOSAMPLES%' THEN
            SET v_topic_final = 'experiments';
        ELSEIF v_sql_neta LIKE '%COUNT(%' OR v_sql_neta LIKE '%AVG(%' OR v_sql_neta LIKE '%SUM(%' THEN
            SET v_topic_final = 'calcul';
        ELSE
            SET v_topic_final = 'general';
        END IF;

        -- Automatization of the query number for the user
        SELECT COALESCE(MAX(query_number), 0) + 1 INTO v_seguent_num
            FROM queries
            WHERE fk_fk_id_user = v_id_user;

        -- Insert to queries (pending to the check_max_queries_per_day trigger activation)
        INSERT INTO queries (fk_fk_id_user, query_number, target_topic, query_text) VALUES (v_id_user, v_seguent_num, v_topic_final, p_query_text);

        -- Dinamic query execution
        SET @sql_dinamic = p_query_text;
        PREPARE stmt FROM @sql_dinamic;
        EXECUTE stmt;
        DEALLOCATE PREPARE stmt;

    END

DELIMITER ;

-- STORED PROCEDURE to apply the UDF01 fn_log2_fold_change_exp for all the elements in the tables
DROP PROCEDURE IF EXISTS sp_comparar_experiments_fc;

DELIMITER $$

CREATE PROCEDURE sp_comparar_experiments_fc(
        IN p_id_exp_tractament INT,
        IN p_id_exp_control INT
    )
    BEGIN
        SELECT 
            g.pk_id_gene,
            g.name_gene as gen,
            e_tract.expression_value as valor_exp1,
            e_ctrl.expression_value as valor_exp2,
            fn_log2_fold_change_exp(g.name_gene, p_id_exp_tractament, p_id_exp_control) AS log2_fold_change,
            CASE 
                WHEN fn_log2_fold_change_exp(g.name_gene, p_id_exp_tractament, p_id_exp_control) >= 1.0 THEN 'Sobreexpressat (Up-regulated)'
                WHEN fn_log2_fold_change_exp(g.name_gene, p_id_exp_tractament, p_id_exp_control) <= -1.0 THEN 'Inhibit (Down-regulated)'
                ELSE 'Sense canvi significatiu'
            END as interpretacio_biologica
        FROM genes g
        INNER JOIN expression e_tract 
            ON g.pk_id_gene = e_tract.pk_fk_id_gene 
        AND e_tract.pk_fk_id_exp = p_id_exp_tractament
        INNER JOIN expression e_ctrl 
            ON g.pk_id_gene = e_ctrl.pk_fk_id_gene 
        AND e_ctrl.pk_fk_id_exp = p_id_exp_control
        ORDER BY ABS(log2_fold_change) DESC;
    END

    DELIMITER ;

-- STORED PROCEDURE to enter all the values from an experiment automatically from a tsv
DROP PROCEDURE IF EXISTS sp_importar_tsv_expressio;

DELIMITER $$

CREATE PROCEDURE sp_importar_tsv_expressio(
	    IN p_id_exp INT,
	    IN p_ruta_tsv VARCHAR(500) -- Exemple: '/var/lib/mysql-files/exp18.tsv'
	)
	BEGIN
	    DECLARE v_id_gene INT;
	    DECLARE v_resta LONGTEXT;
	    DECLARE v_linia VARCHAR(200);
	    DECLARE v_nom_gen VARCHAR(50);
	    DECLARE v_valor DECIMAL(10, 2);
	    DECLARE v_pos_nl INT;
	    DECLARE v_pos_tab INT;
	    DECLARE v_comptador INT DEFAULT 0;

	    DECLARE EXIT HANDLER FOR SQLEXCEPTION
	    BEGIN
		SET @skip_audit_expression = 0;
		ROLLBACK;
		RESIGNAL;
	    END;

	    -- Llegir el fitxer .tsv directament del disc
	    SET v_resta = LOAD_FILE(p_ruta_tsv);
	    IF v_resta IS NULL THEN
		SIGNAL SQLSTATE '45000'
		SET MESSAGE_TEXT = 'Error: No s''ha pogut llegir el fitxer .tsv (comprova la ruta i permisos secure_file_priv).';
	    END IF;

	    SET v_resta = REPLACE(TRIM(v_resta), '\r\n', '\n');

	    START TRANSACTION;

	    -- Check experiment and selecting type
	    IF NOT EXISTS (
		SELECT 1 FROM experiments e
		WHERE e.pk_id_exp = p_id_exp
		  AND (
		      EXISTS (SELECT 1 FROM exp_tr WHERE pk_fk_id_exp = e.pk_id_exp) OR
		      EXISTS (SELECT 1 FROM exp_da WHERE pk_fk_id_exp = e.pk_id_exp) OR
		      EXISTS (SELECT 1 FROM exp_tf WHERE pk_fk_id_exp = e.pk_id_exp) OR
		      EXISTS (SELECT 1 FROM exp_hm WHERE pk_fk_id_exp = e.pk_id_exp)
		  )
	    ) THEN
		SIGNAL SQLSTATE '45000'
		SET MESSAGE_TEXT = 'Error: L''experiment no existeix o no té assignat cap tipus tècnic (TR/DA/TF/HM).';
	    END IF;

	    -- Trigger down
	    SET @skip_audit_expression = 1;

	    -- 2. Start with the insertion
	    WHILE LENGTH(v_resta) > 0 DO
		SET v_pos_nl = LOCATE('\n', v_resta);
		IF v_pos_nl > 0 THEN
		    SET v_linia = TRIM(SUBSTRING(v_resta, 1, v_pos_nl - 1));
		    SET v_resta = SUBSTRING(v_resta, v_pos_nl + 1);
		ELSE
		    SET v_linia = TRIM(v_resta);
		    SET v_resta = '';
		END IF;

		IF v_linia <> '' THEN
		    SET v_pos_tab = LOCATE('\t', v_linia);
		    IF v_pos_tab = 0 THEN
		        SIGNAL SQLSTATE '45000'
		        SET MESSAGE_TEXT = 'Error de format TSV: Cada fila ha de tenir 2 columnes separades per tabulador (GEN\\tVALOR).';
		    END IF;

		    SET v_nom_gen = TRIM(SUBSTRING(v_linia, 1, v_pos_tab - 1));

		    -- Avoid header
		    IF LOWER(v_nom_gen) NOT IN ('gene', 'name_gene', 'gene_name', 'symbol') THEN
		        SET v_valor = CAST(TRIM(SUBSTRING(v_linia, v_pos_tab + 1)) AS DECIMAL(10, 2));

		        SET v_id_gene = NULL;
		        SELECT pk_id_gene INTO v_id_gene
		        FROM genes
		        WHERE UPPER(name_gene) = UPPER(v_nom_gen)
		        LIMIT 1;

		        IF v_id_gene IS NULL THEN
		            SIGNAL SQLSTATE '45000'
		            SET MESSAGE_TEXT = 'Error: Un dels gens del TSV no existeix al catàleg genes.';
		        END IF;

		        INSERT INTO expression (pk_fk_id_exp, pk_fk_id_gene, expression_value)
		        VALUES (p_id_exp, v_id_gene, v_valor);

		        SET v_comptador = v_comptador + 1;
		    END IF;
		END IF;
	    END WHILE;

	    -- Trigger back active
	    SET @skip_audit_expression = 0;

	    CALL sp_registrar_auditoria(
		'expression',
		'INSERT',
		CAST(p_id_exp AS CHAR),
		CONCAT('Importació massiva via sp_importar_tsv_expressio (', v_comptador, ' gens inserits a l''experiment ', p_id_exp, ')')
	    );

	    COMMIT;
	END

DELIMITER ;


-- CALL sp_importar_tsv_expressio(18, 'C:/users/ErnestMontserrat/Projectes/Bombagenica/exp18.tsv');






