USE catchgene;

-- 1. TISSUES (5 registres)
INSERT INTO tissues (pk_id_tissue, name_tissue) VALUES
(1, 'Cerebral cortex'),
(2, 'Liver'),
(3, 'Heart left ventricle'),
(4, 'Lung'),
(5, 'Skeletal muscle');

-- 2. ORGANISMS (5 registres)
INSERT INTO organisms (pk_id_organism, scientific_name, nom_cat, taxid) VALUES
(1, 'Homo sapiens', 'Humà', 9606),
(2, 'Mus musculus', 'Ratolí comú', 10090),
(3, 'Danio rerio', 'Peix zebra', 7955),
(4, 'Drosophila melanogaster', 'Mosca del vinagre', 7227),
(5, 'Rattus norvegicus', 'Rata comuna', 10116);

-- 3. BIOSAMPLES (8 registres) - Corregit purchase_lot a INT
INSERT INTO biosamples (pk_id_biosample, purchase_lot, age, sex, name_bios, fk_id_tissue, fk_id_organism) VALUES
(1, 202301, 34.50, 'Female', 'HS_CORTEX_01', 1, 1),
(2, 202302, 45.00, 'Male', 'HS_LIVER_01', 2, 1),
(3, NULL, 28.00, 'Female', 'HS_HEART_01', 3, 1),
(4, 202303, 0.25, 'Male', 'MM_CORTEX_01', 1, 2),
(5, 202304, 0.50, 'Female', 'MM_LIVER_01', 2, 2),
(6, NULL, NULL, 'Mixed', 'DR_WHOLE_LUNG_01', 4, 3),
(7, 202401, 52.00, 'Male', 'HS_MUSCLE_01', 5, 1),
(8, 202402, 1.00, 'Female', 'RN_HEART_01', 3, 5),
(9, 202403, 41.00, 'Female', 'HS_LUNG_02', 4, 1),
(10, 202404, 60.50, 'Male', 'HS_CORTEX_02', 1, 1),
(11, NULL, 0.75, 'Female', 'MM_HEART_01', 3, 2),
(12, 202405, 1.20, 'Male', 'DR_LIVER_01', 2, 3),
(13, NULL, 0.05, 'Mixed', 'DM_WHOLE_01', 1, 4),
(14, 202406, 1.50, 'Female', 'RN_CORTEX_01', 1, 5),
(15, 202407, 33.00, 'Male', 'HS_LIVER_02', 2, 1);


-- 4. PLATFORMS (5 registres)
INSERT INTO platforms (pk_id_platform, name_platform) VALUES
(1, 'Illumina NovaSeq 6000'),
(2, 'Illumina HiSeq 4000'),
(3, 'Illumina NextSeq 500'),
(4, 'PacBio Sequel II'),
(5, 'Oxford Nanopore PromethION');

-- 5. HISTONE_CATALOG (5 registres)
INSERT INTO histone_catalog (pk_id_hm, name_hm) VALUES
(1, 'H3K27ac'),
(2, 'H3K4me3'),
(3, 'H3K27me3'),
(4, 'H3K36me3'),
(5, 'H3K9me3');

-- 6. TF_CATALOG (5 registres)
INSERT INTO tf_catalog (pk_id_tf, name_tf) VALUES
(1, 'CTCF'),
(2, 'TP53'),
(3, 'MYC'),
(4, 'FOXP3'),
(5, 'GATA1');

-- 7. ACCESSIBILITY_CATALOG (5 registres) - Corregit longitud > 20 caràcters
INSERT INTO accessibility_catalog (pk_id_da, name_da) VALUES
(1, 'ATAC-seq'),
(2, 'DNase-seq'),
(3, 'MNase-seq'),
(4, 'FAIRE-seq'),
(5, 'CUT&RUN-acc');

-- 8. TRANSCRIPTION_CATALOG (5 registres) - Corregida coma faltant i longitud > 20 caràcters
INSERT INTO transcription_catalog (pk_id_tr, name_tr) VALUES
(1, 'bulk RNA-seq'),
(2, 'total RNA-seq'),
(3, 'scRNA-seq'),
(4, 'PRO-seq'),
(5, 'nascent-RNA-seq');

-- 9. LABORATORIES (5 registres)
INSERT INTO laboratories (pk_id_lab, institucio, url_lab) VALUES
(1, 'Centre de Regulació Genòmica (CRG)', 'https://crg.eu'),
(2, 'IRB Barcelona', 'https://irbbarcelona.org'),
(3, 'EMBL-EBI', 'https://ebi.ac.uk'),
(4, 'CNAG-CRG', 'https://cnag.eu'),
(5, 'Broad Institute', 'https://broadinstitute.org'),
(6, 'Institut Català d''Oncologia (ICO)', 'https://gencat.cat/ico7'),
(7, 'Vall d''Hebron Institut d''Oncologia (VHIO)', 'https://vhio.net'),
(8, 'IDIBAPS - Hospital Clínic', 'https://clinicbarcelona.org'),
(9, 'Institut de Biologia Evolutiva (IBE)', 'https://upf-csic.es'),
(10, 'Sanger Institute', 'https://sanger.ac.uk'),
(11, 'Max Planck Institute for Molecular Genetics', 'https://mpg.de'),
(12, 'Cold Spring Harbor Laboratory', 'https://cshl.edu'),
(13, 'Stanford Genetics Lab', 'https://stanford.edu'),
(14, 'ETH Zurich D-BSSE', 'https://ethz.ch'),
(15, 'Institut Pasteur', 'https://pasteur.fr');

-- 10. USERS (6 registres)
INSERT INTO users (pk_id_user, username, email, fk_id_lab) VALUES
(1, 'mgarcia', 'marta.garcia@crg.eu', 1),
(2, 'jperez', 'joan.perez@irbbarcelona.org', 2),
(3, 'lsmith', 'laura.smith@ebi.ac.uk', 3),
(4, 'rpuig', 'roger.puig@cnag.eu', 4),
(5, 'achen', 'alex.chen@broadinstitute.org', 5),
(6, 'esola', 'elena.sola@crg.eu', 1),
(7, 'mvidal', 'marc.vidal@ico.cat', 6),
(8, 'cferrer', 'clara.ferrer@vhio.net', 7),
(9, 'jserra', 'jordi.serra@idibaps.org', 8),
(10, 'alopez', 'anna.lopez@ibe.upf-csic.es', 9),
(11, 'djones', 'david.jones@sanger.ac.uk', 10),
(12, 'kweber', 'klaus.weber@molgen.mpg.de', 11),
(13, 'emiller', 'emily.miller@cshl.edu', 12),
(14, 'rlee', 'ryan.lee@stanford.edu', 13),
(15, 'smuller', 'sophie.muller@bsse.ethz.ch', 14),
(16, 'lmoreau', 'lucas.moreau@pasteur.fr', 15),
(17, 'pcastro', 'paula.castro@crg.eu', 1),
(18, 'nortiz', 'nil.ortiz@cnag.eu', 4),
(19, 'gmas', 'gemma.mas@irbbarcelona.org', 2),
(20, 'tbrown', 'tom.brown@ebi.ac.uk', 3),
(21, 'hkim', 'hana.kim@broadinstitute.org', 5),
(22, 'drossi', 'dario.rossi@ico.cat', 6),
(23, 'snavarro', 'sara.navarro@vhio.net', 7),
(24, 'ocosta', 'oriol.costa@idibaps.org', 8),
(25, 'lroca', 'laia.roca@ibe.upf-csic.es', 9),
(26, 'mwilson', 'mark.wilson@sanger.ac.uk', 10),
(27, 'fschmidt', 'franz.schmidt@molgen.mpg.de', 11),
(28, 'ataylor', 'amy.taylor@cshl.edu', 12),
(29, 'kwang', 'kevin.wang@stanford.edu', 13),
(30, 'ekeller', 'elena.keller@bsse.ethz.ch', 14);


-- 11. USERS_CREATORS (4 registres) - Corregida longitud ORCID a 19 caràcters
INSERT INTO users_creators (pk_fk_id_user, orcid) VALUES
(1, '0000-0002-1825-0097'),
(3, '0000-0001-5109-3700'),
(4, '0000-0003-1415-9269'),
(6, '0000-0002-9079-593X'),
(7, '0000-0001-2345-6789'),
(8, '0000-0002-3456-7891'),
(9, '0000-0003-4567-8912'),
(10, '0000-0001-9876-5432'),
(11, '0000-0002-8765-4321'),
(12, '0000-0003-7654-3210'),
(13, '0000-0001-1122-3344'),
(14, '0000-0002-2233-4455'),
(15, '0000-0003-3344-5566'),
(16, '0000-0001-4455-6677'),
(17, '0000-0002-5566-7788');

-- 12. USERS_READERS (2 registres)
INSERT INTO users_readers (pk_fk_id_user, max_QxD) VALUES
(2, 100), (5, 50), (18, 100), (19, 80), (20, 100), (21, 60),
(22, 100), (23, 90), (24, 100), (25, 75), (26, 100), (27, 100),
(28, 50), (29, 100), (30, 85),
-- Creadors que també actuen com a lectors (IDs 1 a 17)
(1, 100), (3, 100), (4, 100), (6, 100), (7, 100), (8, 100), (9, 100), (10, 100),
(11, 100), (12, 100), (13, 100), (14, 100), (15, 100), (16, 100), (17, 100);

-- 13. AUDIT_LOG (15 registres)
INSERT INTO audit_log (fk_fk_id_user, log_number, table_modified, modification, id_modified, date_audit, detalls) VALUES
(1, 1, 'biosamples', 'INSERT', '1', '2024-01-15 09:12:34', 'Alta inicial mostra HS_CORTEX_01 (Homo sapiens)'),
(1, 2, 'experiments', 'INSERT', '1', '2024-01-16 10:45:10', 'Nou experiment ChIP-seq (biosample: 1, platform: 1)'),
(1, 3, 'expression', 'UPDATE', '1-3', '2024-01-18 14:20:05', 'Recàlcul valor expressió gen MYC: 11.20 -> 12.80'),
(3, 1, 'experiments', 'INSERT', '4', '2024-02-02 11:05:22', 'Nou experiment TF CTCF (biosample: 4)'),
(4, 1, 'genes', 'UPDATE', '2', '2024-02-14 16:30:40', 'Actualització descripció funcional del gen BRCA1'),
(6, 1, 'experiments', 'INSERT', '10', '2024-03-05 08:50:19', 'Nou experiment bulk RNA-seq (biosample: 2)'),
(6, 2, 'expression', 'INSERT', '10-6', '2024-03-06 12:15:00', 'Inserció expressió ACTB (410.50) -> gene_expressed: YES'),
(7, 1, 'assemblies', 'UPDATE', '1', '2024-04-10 17:40:11', 'Actualització puntuació BUSCO GRCh38.p14: 99.10 -> 99.40'),
(8, 1, 'gene_go', 'INSERT', '3-5', '2024-05-19 13:22:45', 'Associació anotació GO al gen EGFR'),
(9, 1, 'biosamples', 'UPDATE', '9', '2024-06-21 09:35:50', 'Correcció edat mostra HS_LUNG_02: 40.00 -> 41.00'),
(10, 1, 'experiments', 'DELETE', '19', '2024-07-08 15:10:03', 'Eliminació experiment duplicat per error de seqüenciació'),
(11, 1, 'gene_ass', 'INSERT', '1-14', '2024-08-12 10:02:18', 'Registre coordenades TSS/TES del gen KRAS a GRCh38.p14'),
(12, 1, 'exp_tr', 'UPDATE', '16', '2024-09-25 18:05:33', 'Canvi kit extracció: RNeasy Mini -> Qiagen RNeasy Plus'),
(14, 1, 'biosamples', 'INSERT', '15', '2024-10-14 11:48:27', 'Alta mostra HS_LIVER_02 (lot: 202407)'),
(17, 1, 'expression', 'DELETE', '18-9', '2024-11-30 16:55:12', "Esborrat lectura anòmala del gen APOE a l'experiment 18");


-- 14. QUERIES (15 registres)
INSERT INTO queries (fk_fk_id_user, query_number, target_topic, query_text, date_query) VALUES
(2, 1, 'genes', 'SELECT * FROM genes WHERE name_gene = "TP53";', '2025-02-10 10:15:00'),
(2, 2, 'experiments', 'SELECT COUNT(*) FROM experiments WHERE fk_id_platform = 1;', '2025-02-10 10:20:00'),
(5, 1, 'tissues', 'SELECT name_tissue FROM tissues;', '2025-02-11 14:05:00'),
(5, 2, 'calcul', 'SELECT AVG(expression_value) FROM expression WHERE pk_fk_id_gene = 1;', '2025-02-11 14:12:00'),
(5, 3, 'general', 'SELECT * FROM organisms;', '2025-02-12 09:30:00'),
(18, 1, 'genes', 'SELECT name_gene FROM genes WHERE description_gene LIKE "%kinase%";', '2025-02-12 11:00:00'),
(19, 1, 'experiments', 'SELECT * FROM experiments WHERE YEAR(date_sequencing) = 2024;', '2025-02-13 09:15:00'),
(20, 1, 'organisms', 'SELECT scientific_name, taxid FROM organisms;', '2025-02-14 16:40:00'),
(21, 1, 'calcul', 'SELECT MAX(expression_value) FROM expression;', '2025-02-15 12:10:00'),
(22, 1, 'tissues', 'SELECT * FROM tissues;', '2025-02-16 10:05:00'),
(23, 1, 'genes', 'SELECT * FROM genes WHERE name_gene = "BRCA1";', '2025-02-17 15:20:00'),
(24, 1, 'general', 'SELECT * FROM assemblies;', '2025-02-18 17:30:00'),
(25, 1, 'calcul', 'SELECT AVG(gene_length) FROM gene_ass;', '2025-02-19 08:45:00'),
(26, 1, 'experiments', 'SELECT * FROM platforms;', '2025-02-20 13:50:00'),
(27, 1, 'genes', 'SELECT * FROM gene_ontologies;', '2025-02-21 18:00:00');

-- 15. EXPERIMENTS (12 registres) - Corregit usuari creador (4 en lloc de 2)
INSERT INTO experiments (pk_id_exp, date_sequencing, fk_id_biosample, fk_id_platform, fk_fk_id_user) VALUES
(1, '2023-05-12', 1, 1, 1),
(2, '2023-06-18', 2, 1, 1),
(3, '2023-07-22', 3, 2, 3),
(4, '2023-08-30', 4, 1, 3),
(5, '2023-09-14', 5, 3, 4),
(6, '2023-10-05', 6, 2, 4),
(7, '2023-11-19', 7, 1, 6),
(8, '2024-01-10', 8, 4, 6),
(9, '2024-02-15', 1, 1, 1),
(10, '2024-03-20', 2, 3, 3),
(11, '2024-04-11', 4, 1, 4),
(12, '2024-05-02', 5, 5, 6),
(13, '2024-06-10', 9, 1, 7),
(14, '2024-07-15', 10, 2, 8),
(15, '2024-08-20', 11, 1, 9),
(16, '2024-09-25', 12, 3, 10),
(17, '2024-10-30', 14, 1, 11),
(18, '2024-11-12', 15, 2, 12);


-- 16-19. TAULES ISA D'EXPERIMENTS (Inserides ABANS d'expression perquè funcioni el trigger)
INSERT INTO exp_hm (pk_fk_id_exp, fk_id_hm, antibody) VALUES
(1, 1, 'Abcam ab4729'),
(2, 2, 'Active Motif 39159'),
(3, 3, 'Millipore 07-449'),
(13, 4, 'Abcam ab9050');

INSERT INTO exp_tf (pk_fk_id_exp, fk_id_tf, antibody) VALUES
(4, 1, 'Millipore 07-729'),
(5, 2, 'Santa Cruz sc-126'),
(6, 3, 'Abcam ab32072'),
(14, 4, 'eBioscience 14-4776');

INSERT INTO exp_da (pk_fk_id_exp, fk_id_da, technique_used) VALUES
(7, 1, 'Omni-ATAC standard protocol'),
(8, 2, 'Double-hit DNase I digestion'),
(9, 1, 'Single-cell ATAC-seq v1.1'),
(15, 3, 'MNase-seq chromatin digestion');


INSERT INTO exp_tr (pk_fk_id_exp, fk_id_tr, rna_extraction_kit) VALUES
(10, 1, 'Qiagen RNeasy Mini Kit'),
(11, 2, 'TRIzol Reagent + Ribo-Zero'),
(12, 3, '10x Genomics Chromium Next GEM'),
(16, 1, 'Qiagen RNeasy Plus'),
(17, 2, 'Ambion PureLink RNA'),
(18, 1, 'Illumina TruSeq Stranded');

-- 20. ASSEMBLIES (5 registres)
INSERT INTO assemblies (pk_id_ass, url_link, busco_score, name_ass, date_of_release, version_ass, fk_id_organism) VALUES
(1, 'https://ensembl.org/GRCh38.p14/', 99.40, 'GRCh38.p14', '2022-02-03', 'GCA_000001405.29', 1),
(2, 'https://ensembl.org/GRCh37.p13/', 98.10, 'GRCh37.p13', '2013-06-28', 'GCA_000001405.14', 1),
(3, 'https://ensembl.org/GRcm39/', 99.10, 'GRCm39', '2020-06-24', 'GCA_000001635.9', 2),
(4, 'https://ensembl.org/GRCz11/', 97.80, 'GRCz11', '2017-05-09', 'GCA_000002035.4', 3),
(5, 'https://ensembl.org/mRatBN7/', 98.50, 'mRatBN7.2', '2020-11-10', 'GCA_015227675.2', 5);

-- 21. GENE_ONTOLOGIES (8 registres)
INSERT INTO gene_ontologies (pk_id_GO, desc_GO, GO_number) VALUES
(1, 'DNA-binding transcription factor activity', 'GO:0003700'),
(2, 'Regulation of transcription by RNA polymerase II', 'GO:0006357'),
(3, 'Apoptotic process', 'GO:0006915'),
(4, 'Cell cycle arrest', 'GO:0007050'),
(5, 'Chromatin remodeling', 'GO:0006338'),
(6, 'Signal transduction', 'GO:0007165'),
(7, 'ATP binding', 'GO:0005524'),
(8, 'Cellular response to DNA damage stimulus', 'GO:0006974');


-- 22. GENES (10 registres)
INSERT INTO genes (pk_id_gene, name_gene, description_gene) VALUES
(1, 'TP53', 'Cellular tumor antigen p53; acts as a tumor suppressor in many tumor types'),
(2, 'BRCA1', 'Breast cancer type 1 susceptibility protein; plays a central role in DNA repair'),
(3, 'MYC', 'Myc proto-oncogene protein; transcription factor that activates growth-related genes'),
(4, 'EGFR', 'Epidermal growth factor receptor; receptor tyrosine kinase binding ligands of the EGF family'),
(5, 'FOXP3', 'Forkhead box protein P3; transcriptional regulator crucial for regulatory T-cell development'),
(6, 'ACTB', 'Actin, cytoplasmic 1; highly conserved protein involved in cell motility and structure'),
(7, 'GAPDH', 'Glyceraldehyde-3-phosphate dehydrogenase; key enzyme in glycolysis'),
(8, 'SOX2', 'Transcription factor SOX-2; critical for early embryogenesis and stem cell pluripotency'),
(9, 'VEGFA', 'Vascular endothelial growth factor A; growth factor active in angiogenesis'),
(10, 'INS', 'Insulin; decreases blood glucose concentration and increases cell permeability to monosaccharides'),
(11, 'APOE', 'Apolipoprotein E; lipid transporter involved in lipoprotein metabolism and CNS clearance'),
(12, 'CFTR', 'Cystic fibrosis transmembrane conductance regulator; ATP-gated chloride channel'),
(13, 'PTEN', 'Phosphatidylinositol 3,4,5-trisphosphate 3-phosphatase; major tumor suppressor'),
(14, 'KRAS', 'GTPase KRas; molecular switch regulating cell proliferation and survival pathways'),
(15, 'HBB', 'Hemoglobin subunit beta; structural component required for oxygen transport in erythrocytes');


-- 23. GENE_GO (15 registres) - Corregit GO 9 inexistent -> 8
INSERT INTO gene_go (pk_fk_id_GO, pk_fk_id_gene) VALUES
(1, 1), (3, 1), (4, 1), (8, 1),
(8, 2), (5, 2),
(1, 3), (2, 3),
(6, 4), (7, 4),
(1, 5), (2, 5),
(1, 8), (2, 8),
(6, 9), (6, 11),
(7, 12),
(4, 13),
(6, 14),
(7, 15);

-- 24. GENE_ASS (15 registres) - Eliminada columna generada gene_length
INSERT INTO gene_ass (pk_fk_id_ass, pk_fk_id_gene, TSS, TES) VALUES
(1, 1, 7668421, 7687490),
(2, 1, 7571720, 7590868),
(1, 2, 43044295, 43170245),
(1, 3, 127735434, 127742951),
(1, 4, 55019017, 55211628),
(1, 5, 49250436, 49264661),
(1, 6, 5527148, 5530601),
(1, 7, 6534517, 6538371),
(1, 8, 181711925, 181714436),
(1, 9, 43770209, 43786487),
(1, 10, 2159779, 2161221),
(3, 1, 69580359, 69591876),
(3, 3, 61857214, 61862205),
(3, 6, 142903115, 142906754),
(3, 7, 125161881, 125166558),
(1, 11, 44905796, 44909393),
(1, 12, 117480025, 117668665),
(1, 13, 87863113, 87971930),
(1, 14, 25205246, 25250929),
(1, 15, 5225464, 5227071);  

-- 25. EXPRESSION (60 registres) - S'executa al final perquè el trigger assigni gene_expressed correctament
INSERT INTO expression (pk_fk_id_exp, pk_fk_id_gene, expression_value) VALUES
-- Exp 1 (HM -> llindar 1.0)
(1, 1, 4.50), (1, 2, 0.40), (1, 3, 12.80), (1, 6, 45.20), (1, 7, 38.10),
-- Exp 2 (HM -> llindar 1.0)
(2, 1, 1.20), (2, 2, 0.80), (2, 4, 15.60), (2, 6, 50.00), (2, 7, 42.30),
-- Exp 3 (HM -> llindar 1.0)
(3, 1, 0.30), (3, 5, 0.10), (3, 6, 33.40), (3, 7, 29.80), (3, 9, 8.90),
-- Exp 4 (TF -> llindar 1.0)
(4, 1, 3.10), (4, 3, 18.40), (4, 6, 22.10), (4, 8, 9.50), (4, 10, 0.05),
-- Exp 5 (TF -> llindar 1.0)
(5, 1, 14.20), (5, 2, 5.60), (5, 4, 2.30), (5, 6, 19.80), (5, 7, 25.40),
-- Exp 6 (TF -> llindar 1.0)
(6, 3, 21.00), (6, 6, 15.20), (6, 7, 18.90), (6, 8, 0.70), (6, 9, 4.10),
-- Exp 7 (DA -> llindar 2.0)
(7, 1, 6.80), (7, 4, 1.50), (7, 6, 60.50), (7, 7, 55.20), (7, 8, 1.10),
-- Exp 8 (DA -> llindar 2.0)
(8, 1, 2.50), (8, 3, 8.40), (8, 6, 48.90), (8, 7, 51.00), (8, 9, 11.20),
-- Exp 9 (DA -> llindar 2.0)
(9, 1, 5.10), (9, 5, 0.90), (9, 6, 58.30), (9, 7, 49.70), (9, 8, 14.60),
-- Exp 10 (TR -> llindar 5.0)
(10, 1, 18.40), (10, 2, 4.20), (10, 4, 32.10), (10, 6, 410.50), (10, 7, 385.20),
-- Exp 11 (TR -> llindar 5.0)
(11, 1, 22.10), (11, 3, 45.80), (11, 6, 520.00), (11, 7, 490.40), (11, 8, 28.90),
-- Exp 12 (TR -> llindar 5.0)
(12, 1, 12.50), (12, 5, 1.80), (12, 6, 390.20), (12, 7, 415.60), (12, 10, 0.20),
(13, 11, 24.50), (13, 12, 0.35), (13, 13, 8.90),
(14, 13, 5.40), (14, 14, 11.20), (14, 15, 0.15),
(15, 11, 14.80), (15, 12, 1.20), (15, 13, 9.60),
(16, 11, 85.40), (16, 14, 42.10), (16, 15, 310.00),
(17, 11, 195.20), (17, 13, 64.30), (18, 12, 18.70);



-- Creacio dels rols de la base de dades utilitzant l'STORE PROCEDURE a usuaris_catchGENE.sql
-- CALL sp_sincronitzar_usuaris_mysql('CatchGene2026!');
