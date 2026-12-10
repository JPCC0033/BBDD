use catchgene;
-- consulta documentacio
CREATE OR REPLACE VIEW info_tablas AS
    SELECT
        TABLE_NAME AS 'Tabla',
        COLUMN_NAME AS 'Campo',
        DATA_TYPE AS 'Tipo',
        CHARACTER_MAXIMUM_LENGTH AS 'Tamano',
        COLUMN_KEY AS 'Claves',
        COLUMN_COMMENT AS 'Comentarios del campo'
    FROM information_schema.COLUMNS
    WHERE TABLE_SCHEMA = 'catchgene';


-- consulta registres de la base de dades
CREATE OR REPLACE VIEW registros_tablas AS
    SELECT 'tissues' AS Tabla, COUNT(*) AS Registros FROM tissues
    UNION ALL
    SELECT 'organisms', COUNT(*) FROM organisms
    UNION ALL
    SELECT 'biosamples', COUNT(*) FROM biosamples
    UNION ALL
    SELECT 'platforms', COUNT(*) FROM platforms
    UNION ALL
    SELECT 'histone_catalog', COUNT(*) FROM histone_catalog
    UNION ALL
    SELECT 'tf_catalog', COUNT(*) FROM tf_catalog
    UNION ALL
    SELECT 'accessibility_catalog', COUNT(*) FROM accessibility_catalog
    UNION ALL
    SELECT 'transcription_catalog', COUNT(*) FROM transcription_catalog
    UNION ALL
    SELECT 'laboratories', COUNT(*) FROM laboratories
    UNION ALL
    SELECT 'users', COUNT(*) FROM users
    UNION ALL
    SELECT 'users_creators', COUNT(*) FROM users_creators
    UNION ALL
    SELECT 'audit_log', COUNT(*) FROM audit_log
    UNION ALL
    SELECT 'users_readers', COUNT(*) FROM users_readers
    UNION ALL
    SELECT 'queries', COUNT(*) FROM queries
    UNION ALL
    SELECT 'experiments', COUNT(*) FROM experiments
    UNION ALL
    SELECT 'exp_hm', COUNT(*) FROM exp_hm
    UNION ALL
    SELECT 'exp_tf', COUNT(*) FROM exp_tf
    UNION ALL
    SELECT 'exp_da', COUNT(*) FROM exp_da
    UNION ALL
    SELECT 'exp_tr', COUNT(*) FROM exp_tr
    UNION ALL
    SELECT 'assemblies', COUNT(*) FROM assemblies
    UNION ALL
    SELECT 'gene_ontologies', COUNT(*) FROM gene_ontologies
    UNION ALL
    SELECT 'genes', COUNT(*) FROM genes
    UNION ALL
    SELECT 'gene_ass', COUNT(*) FROM gene_ass    
    UNION ALL
    SELECT 'gene_go', COUNT(*) FROM gene_go
    UNION ALL
    SELECT 'expression', COUNT(*) FROM expression;

-- consulta estructura base de datos

CREATE OR REPLACE VIEW estructura_bbdd AS
    SELECT TABLE_NAME AS 'Objeto', TABLE_TYPE AS 'Tipo'
        FROM information_schema.TABLES
        WHERE TABLE_SCHEMA = 'catchgene'
    UNION
    SELECT EVENT_OBJECT_TABLE AS 'Tabla', TRIGGER_NAME AS 'Trigger'
        FROM information_schema.TRIGGERS
        WHERE TRIGGER_SCHEMA = 'catchgene'
    UNION
    SELECT ROUTINE_NAME AS 'Objeto', ROUTINE_TYPE AS 'Tipo'
        FROM information_schema.ROUTINES
        WHERE ROUTINE_SCHEMA = 'catchgene';

SELECT * FROM info_tablas;
SELECT * FROM registros_tablas;
SELECT * FROM estructura_bbdd;

-- consultes de selecció simple
-- Quins son tots els teixits de la database
SELECT * FROM tissues;

-- Hi ha el gen BRCA1 a la database?
SELECT * FROM genes WHERE name_gene = "BRCA1";

-- Quins son els cientifics names i taxids dels organismes de la database
SELECT scientific_name, taxid FROM organisms;

-- Quants experiments es van sequenciar abans del primer de gener del 2026?
SELECT COUNT(*) FROM experiments WHERE date_sequencing < "2026-01-01";

-- Quins gens es descriuen com a kinase a la database?
SELECT name_gene FROM genes WHERE description_gene LIKE "%kinase%";

-- consultes de selecció múltiple amb almenys dos tipus de JOIN
-- quin 5 teixits tenen més gens en els nostres experiments
SELECT tissues.name_tissue as teixit,
        COUNT(DISTINCT expression.pk_fk_id_gene) as total_gens_diferents
    FROM tissues
    JOIN biosamples ON tissues.pk_id_tissue = biosamples.fk_id_tissue
    JOIN experiments ON biosamples.pk_id_biosample = experiments.fk_id_biosample
    JOIN expression ON experiments.pk_id_exp = expression.pk_fk_id_exp
    GROUP BY tissues.pk_id_tissue, tissues.name_tissue
    ORDER BY total_gens_diferents DESC
    LIMIT 5;

-- Quines espècies tenen l'assembly més recentment o durant el 2020. Enganxa el seu nom i el taxid entre parèntesis
SELECT DISTINCT CONCAT(o.scientific_name, ' (', o.taxid, ')') as especie_taxid, 
                a.name_ass as 'Nom de la versio',
                a.date_of_release as 'Release date'
    FROM organisms o
    INNER JOIN assemblies a ON o.pk_id_organism = a.fk_id_organism
    WHERE YEAR(a.date_of_release) >= 2020;

-- Llista tots els teixits de la BBDD i el nombre d'experiments associats (fins i tot si en tenen 0)
SELECT t.name_tissue as teixit,
       COUNT(e.pk_id_exp) as total_experiments
    FROM tissues t
    LEFT JOIN biosamples b ON t.pk_id_tissue = b.fk_id_tissue
    LEFT JOIN experiments e ON b.pk_id_biosample = e.fk_id_biosample
    GROUP BY t.pk_id_tissue, t.name_tissue
    ORDER BY total_experiments DESC;

-- Usant almenys 10 diferents funcions de MySQL en les consultes
-- Quants gens per teixit tinc en tots els experiments de la database
SELECT tissues.name_tissue, 
    COUNT(DISTINCT expression.pk_fk_id_gene) as number_of_genes
    FROM tissues 
        JOIN biosamples ON tissues.pk_id_tissue = biosamples.fk_id_tissue 
        JOIN experiments ON biosamples.pk_id_biosample = experiments.fk_id_biosample 
        JOIN expression ON experiments.pk_id_exp = expression.pk_fk_id_exp 
    GROUP BY tissues.name_tissue
    ORDER BY number_of_genes DESC;



-- All the genes expressed in liver
SELECT DISTINCT 
    genes.name_gene
    FROM genes
        JOIN expression ON genes.pk_id_gene = expression.pk_fk_id_gene
        JOIN experiments ON expression.pk_fk_id_exp = experiments.pk_id_exp
        JOIN biosamples ON experiments.fk_id_biosample = biosamples.pk_id_biosample
        JOIN tissues ON biosamples.fk_id_tissue = tissues.pk_id_tissue
    WHERE LOWER(tissues.name_tissue) = 'liver'
      AND expression.gene_expressed = 'YES';
 
-- Estadístiques d'expressió gènica (mitjana, màxim i mínim) per organisme i teixit en experiments de transcripció
SELECT organisms.scientific_name as organisme,
        tissues.name_tissue as teixit,
        COUNT(DISTINCT expression.pk_fk_id_gene) as total_gens_expressats,
        ROUND(AVG(expression.expression_value), 2) as expressio_mitjana,
        MAX(expression.expression_value) as expressio_maxima,
        MIN(expression.expression_value) as expressio_minima
    FROM expression
        JOIN experiments ON expression.pk_fk_id_exp = experiments.pk_id_exp
        JOIN exp_tr ON experiments.pk_id_exp = exp_tr.pk_fk_id_exp
        JOIN biosamples ON experiments.fk_id_biosample = biosamples.pk_id_biosample
        JOIN tissues ON biosamples.fk_id_tissue = tissues.pk_id_tissue
        JOIN organisms ON biosamples.fk_id_organism = organisms.pk_id_organism
    GROUP BY organisms.scientific_name, tissues.name_tissue
    ORDER BY expressio_mitjana DESC;

-- Llargada mitjana, màxima i mínima dels gens registrats a cada assembly
SELECT organisms.scientific_name as organisme,
        assemblies.name_ass as assembly,
        assemblies.version_ass as versio,
        COUNT(gene_ass.pk_fk_id_gene) as total_gens,
        ROUND(AVG(gene_ass.gene_length), 2) as llargada_mitjana_pb,
        MAX(ABS(gene_ass.gene_length)) as gen_mes_llarg_pb,
        MIN(ABS(gene_ass.gene_length)) as gen_mes_curt_pb
    FROM gene_ass
        JOIN assemblies ON gene_ass.pk_fk_id_ass = assemblies.pk_id_ass
        JOIN organisms ON assemblies.fk_id_organism = organisms.pk_id_organism
    GROUP BY organisms.scientific_name, assemblies.name_ass, assemblies.version_ass
    ORDER BY llargada_mitjana_pb DESC;

-- From all available DNA accessibility experiments in human, which tissue has the most?
SELECT tissues.name_tissue,
    COUNT(experiments.pk_id_exp) as total_accessibility_experiments
    FROM experiments
        JOIN exp_da ON experiments.pk_id_exp = exp_da.pk_fk_id_exp
        JOIN biosamples ON experiments.fk_id_biosample = biosamples.pk_id_biosample
        JOIN tissues ON biosamples.fk_id_tissue = tissues.pk_id_tissue
        JOIN organisms ON biosamples.fk_id_organism = organisms.pk_id_organism
    WHERE LOWER(organisms.scientific_name) = 'homo sapiens'
    GROUP BY tissues.pk_id_tissue, tissues.name_tissue
    ORDER BY total_accessibility_experiments DESC
    LIMIT 1;

-- Which is the location of the highest expressed gene in human?
SELECT 
    genes.name_gene,
    assemblies.version_ass as assembly_version,
    gene_ass.TSS,
    gene_ass.TES,
    gene_ass.gene_length,
    expression.expression_value
    FROM expression
        JOIN experiments ON expression.pk_fk_id_exp = experiments.pk_id_exp
        JOIN biosamples ON experiments.fk_id_biosample = biosamples.pk_id_biosample
        JOIN organisms ON biosamples.fk_id_organism = organisms.pk_id_organism
        JOIN genes ON expression.pk_fk_id_gene = genes.pk_id_gene
        JOIN gene_ass ON genes.pk_id_gene = gene_ass.pk_fk_id_gene
        JOIN assemblies ON gene_ass.pk_fk_id_ass = assemblies.pk_id_ass
    WHERE LOWER(organisms.scientific_name) = 'homo sapiens'
      AND assemblies.fk_id_organism = organisms.pk_id_organism
    ORDER BY expression.expression_value DESC
    LIMIT 1;

-- Calcular el valor mitjà d'expressió (expression_value) i el nombre de registres agrupats per any i mes de seqüenciació (date_sequencing), 
SELECT YEAR(e.date_sequencing) as any_seq,
        MONTH(e.date_sequencing) as mes_seq,
        COUNT(DISTINCT e.pk_id_exp) as total_experiments,
        ROUND(AVG(ex.expression_value), 2) as mitjana_expressio
    FROM experiments e
    INNER JOIN expression ex ON e.pk_id_exp = ex.pk_fk_id_exp
    GROUP BY YEAR(e.date_sequencing), MONTH(e.date_sequencing)
    ORDER BY any_seq DESC, mes_seq DESC;

-- Una consulta que utilice subconsulta y que esta última no sea de tipo correlacionado. De ser así, resolver con CTEs.
-- In which tisses does TP53 have maxim expression for each species? Is it always the same tissue?
WITH max_expression_per_species as (
    SELECT 
        organisms.pk_id_organism,
        organisms.scientific_name,
        tissues.name_tissue,
        MAX(expression.expression_value) as max_expression,
        RANK() OVER (
            PARTITION BY organisms.pk_id_organism 
            ORDER BY MAX(expression.expression_value) DESC
        ) as ranking
    FROM expression
        JOIN genes ON expression.pk_fk_id_gene = genes.pk_id_gene
        JOIN experiments ON expression.pk_fk_id_exp = experiments.pk_id_exp
        JOIN biosamples ON experiments.fk_id_biosample = biosamples.pk_id_biosample
        JOIN organisms ON biosamples.fk_id_organism = organisms.pk_id_organism
        JOIN tissues ON biosamples.fk_id_tissue = tissues.pk_id_tissue
    WHERE UPPER(genes.name_gene) = 'TP53'
    GROUP BY organisms.pk_id_organism, organisms.scientific_name, tissues.name_tissue
)
SELECT scientific_name,
        name_tissue as tissue_with_max_expression,
        max_expression
    FROM max_expression_per_species
    WHERE ranking = 1
    ORDER BY scientific_name;

-- Obtenir per a cada experiment el teixit estudiat, el valor mitjà d'expressió, la quantitat de gens que superen aquesta mitjana i el valor d'expressió màxim enregistrat.
WITH MitjanaExperiment as (
    SELECT 
        pk_fk_id_exp, 
        AVG(expression_value) as mitjana_exp
    FROM expression
    GROUP BY pk_fk_id_exp
)
SELECT e.pk_fk_id_exp as id_experiment,
        t.name_tissue as teixit,
        ROUND(m.mitjana_exp, 2) as mitjana_experiment,
        COUNT(e.pk_fk_id_gene) as gens_sobre_mitjana,
        MAX(e.expression_value) as expressio_maxima
    FROM expression e
    INNER JOIN MitjanaExperiment m ON e.pk_fk_id_exp = m.pk_fk_id_exp
    INNER JOIN experiments exp ON e.pk_fk_id_exp = exp.pk_id_exp
    INNER JOIN biosamples b ON exp.fk_id_biosample = b.pk_id_biosample
    INNER JOIN tissues t ON b.fk_id_tissue = t.pk_id_tissue
    WHERE e.expression_value > m.mitjana_exp
    GROUP BY e.pk_fk_id_exp, t.name_tissue, m.mitjana_exp
    ORDER BY gens_sobre_mitjana DESC;


-- Mostrar per a cada teixit anatòmic la seva mitjana d'expressió, quants gens diferents la superen i el valor màxim registrat.
WITH MitjanaPerTeixit as (
    SELECT 
        b.fk_id_tissue,
        AVG(ex.expression_value) as mitjana_teixit
    FROM expression ex
    INNER JOIN experiments e ON ex.pk_fk_id_exp = e.pk_id_exp
    INNER JOIN biosamples b ON e.fk_id_biosample = b.pk_id_biosample
    GROUP BY b.fk_id_tissue
)
SELECT t.name_tissue as teixit,
        ROUND(mt.mitjana_teixit, 2) as mitjana_del_teixit,
        COUNT(DISTINCT ex.pk_fk_id_gene) as gens_diferents_sobre_mitjana,
        MAX(ex.expression_value) as expressio_maxima
    FROM expression ex
    INNER JOIN experiments e ON ex.pk_fk_id_exp = e.pk_id_exp
    INNER JOIN biosamples b ON e.fk_id_biosample = b.pk_id_biosample
    INNER JOIN tissues t ON b.fk_id_tissue = t.pk_id_tissue
    INNER JOIN MitjanaPerTeixit mt ON b.fk_id_tissue = mt.fk_id_tissue
    WHERE ex.expression_value > mt.mitjana_teixit
    GROUP BY t.pk_id_tissue, t.name_tissue, mt.mitjana_teixit
    ORDER BY gens_diferents_sobre_mitjana DESC;

-- Crear al menos una consulta que haga uso de Windows Functions
--  Calcular el recompte acumulatiu d'experiments seqüenciats al llarg dels anys, ordenats cronològicament per l'any de seqüenciació (date_sequencing).
SELECT YEAR(date_sequencing) as any_sequenciacio,
        COUNT(pk_id_exp) as experiments_aquell_any,
        SUM(COUNT(pk_id_exp)) OVER (ORDER BY YEAR(date_sequencing)) as total_acumulat
    FROM experiments
    GROUP BY YEAR(date_sequencing)
    ORDER BY any_sequenciacio;

--  Assignar un rànquing seqüencial (ROW_NUMBER) als assemblatges genòmics (assemblies) ordenats de més a menys busco_score dins de cada organisme (organisms).
SELECT o.scientific_name as organisme,
        a.name_ass as assemblatge,
        a.version_ass as versio,
        a.busco_score as puntuacio_busco,
        ROW_NUMBER() OVER (
            PARTITION BY o.pk_id_organism 
            ORDER BY a.busco_score DESC
        ) as posicio_en_organisme
    FROM assemblies a
    INNER JOIN organisms o ON a.fk_id_organism = o.pk_id_organism
    WHERE a.busco_score IS NOT NULL;



