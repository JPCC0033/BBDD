import getpass
from urllib.parse import quote_plus
import pandas as pd
import numpy as np
from sqlalchemy import create_engine
from sklearn.preprocessing import StandardScaler, OneHotEncoder
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.compose import ColumnTransformer
import torch.nn as nn
import hashlib

# 1. LA QUERY SQL ÚNICA (Si la canvies aquí, s'actualitza a tot arreu)
SQL_QUERY = """
WITH go_agg AS (
    SELECT 
        ggo.pk_fk_id_gene,
        GROUP_CONCAT(go.desc_GO SEPARATOR ' ') AS go_terms,
        GROUP_CONCAT(go.GO_number SEPARATOR ' ') AS go_ids
    FROM gene_go ggo
    JOIN gene_ontologies go ON ggo.pk_fk_id_GO = go.pk_id_GO
    GROUP BY ggo.pk_fk_id_gene
),
epigenetic_context AS (
    SELECT 
        exp.fk_id_biosample,
        e.pk_fk_id_gene,
        AVG(CASE WHEN hm.pk_fk_id_exp IS NOT NULL THEN e.expression_value END) AS avg_histone_signal,
        AVG(CASE WHEN da.pk_fk_id_exp IS NOT NULL THEN e.expression_value END) AS avg_chromatin_access,
        AVG(CASE WHEN tf.pk_fk_id_exp IS NOT NULL THEN e.expression_value END) AS avg_tf_binding,
        COUNT(DISTINCT exp.pk_id_exp) AS num_epigenetic_assays
    FROM expression e
    JOIN experiments exp ON e.pk_fk_id_exp = exp.pk_id_exp
    LEFT JOIN exp_hm hm ON exp.pk_id_exp = hm.pk_fk_id_exp
    LEFT JOIN exp_da da ON exp.pk_id_exp = da.pk_fk_id_exp
    LEFT JOIN exp_tf tf ON exp.pk_id_exp = tf.pk_fk_id_exp
    WHERE hm.pk_fk_id_exp IS NOT NULL 
       OR da.pk_fk_id_exp IS NOT NULL 
       OR tf.pk_fk_id_exp IS NOT NULL
    GROUP BY exp.fk_id_biosample, e.pk_fk_id_gene
)
SELECT 
    g.pk_id_gene,
    g.description_gene,
    ga.go_terms,
    ga.go_ids,
    b.age,
    b.sex,
    o.scientific_name AS species,
    t.name_tissue AS tissue,
    tc.name_tr AS rna_technique,
    COALESCE(epi.avg_histone_signal, 0) AS avg_histone_signal,
    COALESCE(epi.avg_chromatin_access, 0) AS avg_chromatin_access,
    COALESCE(epi.avg_tf_binding, 0) AS avg_tf_binding,
    COALESCE(epi.num_epigenetic_assays, 0) AS num_epigenetic_assays,
    e.gene_expressed
FROM expression e
JOIN experiments exp ON e.pk_fk_id_exp = exp.pk_id_exp
JOIN exp_tr tr ON exp.pk_id_exp = tr.pk_fk_id_exp
JOIN transcription_catalog tc ON tr.fk_id_tr = tc.pk_id_tr
JOIN genes g ON e.pk_fk_id_gene = g.pk_id_gene
JOIN biosamples b ON exp.fk_id_biosample = b.pk_id_biosample
JOIN organisms o ON b.fk_id_organism = o.pk_id_organism
JOIN tissues t ON b.fk_id_tissue = t.pk_id_tissue
LEFT JOIN go_agg ga ON g.pk_id_gene = ga.pk_fk_id_gene
LEFT JOIN epigenetic_context epi 
    ON exp.fk_id_biosample = epi.fk_id_biosample 
    AND e.pk_fk_id_gene = epi.pk_fk_id_gene
WHERE e.gene_expressed IS NOT NULL;
"""
""" ----------- exemple anterior ---------------------------------------------------------
WITH go_agg AS (
    SELECT 
        ggo.pk_fk_id_gene,
        GROUP_CONCAT(go.desc_GO SEPARATOR ' ') AS go_terms,
        GROUP_CONCAT(go.GO_number SEPARATOR ' ') AS go_ids
    FROM gene_go ggo
    JOIN gene_ontologies go ON ggo.pk_fk_id_GO = go.pk_id_GO
    GROUP BY ggo.pk_fk_id_gene
),
genomic_agg AS (
    SELECT 
        ga.pk_fk_id_gene,
        AVG(ga.gene_length) AS avg_gene_length,
        AVG(a.busco_score) AS avg_busco_score,
        COUNT(DISTINCT ga.pk_fk_id_ass) AS num_assemblies
    FROM gene_ass ga
    JOIN assemblies a ON ga.pk_fk_id_ass = a.pk_id_ass
    GROUP BY ga.pk_fk_id_gene
)
SELECT 
    g.pk_id_gene,
    g.description_gene,
    ga.go_terms,
    ga.go_ids,
    gen.avg_gene_length,
    gen.avg_busco_score,
    gen.num_assemblies,
    b.age,
    b.sex,
    o.scientific_name AS species,
    t.name_tissue AS tissue,
    p.name_platform AS platform,
    CASE 
        WHEN tr.pk_fk_id_exp IS NOT NULL THEN CONCAT('TR_', tc.name_tr)
        WHEN da.pk_fk_id_exp IS NOT NULL THEN CONCAT('DA_', ac.name_da)
        WHEN tf.pk_fk_id_exp IS NOT NULL THEN CONCAT('TF_', tfc.name_tf)
        WHEN hm.pk_fk_id_exp IS NOT NULL THEN CONCAT('HM_', hc.name_hm)
        ELSE 'UNKNOWN'
    END AS exp_subtype,
    COALESCE(hm.antibody, tf.antibody, da.technique_used, tr.rna_extraction_kit, 'Standard') AS technique_detail,
    e.gene_expressed
FROM expression e
JOIN genes g ON e.pk_fk_id_gene = g.pk_id_gene
JOIN experiments exp ON e.pk_fk_id_exp = exp.pk_id_exp
JOIN biosamples b ON exp.fk_id_biosample = b.pk_id_biosample
JOIN organisms o ON b.fk_id_organism = o.pk_id_organism
JOIN tissues t ON b.fk_id_tissue = t.pk_id_tissue
JOIN platforms p ON exp.fk_id_platform = p.pk_id_platform
LEFT JOIN go_agg ga ON g.pk_id_gene = ga.pk_fk_id_gene
LEFT JOIN genomic_agg gen ON g.pk_id_gene = gen.pk_fk_id_gene
LEFT JOIN exp_tr tr ON exp.pk_id_exp = tr.pk_fk_id_exp
LEFT JOIN transcription_catalog tc ON tr.fk_id_tr = tc.pk_id_tr
LEFT JOIN exp_da da ON exp.pk_id_exp = da.pk_fk_id_exp
LEFT JOIN accessibility_catalog ac ON da.fk_id_da = ac.pk_id_da
LEFT JOIN exp_tf tf ON exp.pk_id_exp = tf.pk_fk_id_exp
LEFT JOIN tf_catalog tfc ON tf.fk_id_tf = tfc.pk_id_tf
LEFT JOIN exp_hm hm ON exp.pk_id_exp = hm.pk_fk_id_exp
LEFT JOIN histone_catalog hc ON hm.fk_id_hm = hc.pk_id_hm
WHERE e.gene_expressed IS NOT NULL;
)
----------------------------------------------------------------------------------------------------------------
"""

query_neta = " ".join(SQL_QUERY.split()) # Ignora espais/salts de línia irrellevants
QUERY_ID = f"q_{hashlib.sha256(query_neta.encode('utf-8')).hexdigest()[:8]}"

# 2. ARQUITECTURA DE LA XARXA NEURONAL ÚNICA
class CatchGeneClassifier(nn.Module):
    def __init__(self, input_dim):
        super().__init__()
        self.network = nn.Sequential(
            nn.Linear(input_dim, 256),
            nn.BatchNorm1d(256),
            nn.ReLU(),
            nn.Dropout(0.3),
            
            nn.Linear(256, 128),
            nn.BatchNorm1d(128),
            nn.ReLU(),
            nn.Dropout(0.2),
            
            nn.Linear(128, 1)
        )
        
    def forward(self, x):
        return self.network(x).squeeze(-1)

# 3. FUNCIÓ COMPARTIDA PER CARREGAR I NETEJAR DADES AUTOMÀTICAMENT
def carregar_dades_i_preprocessor(max_files=200000):
    usuari = input("Usuari de MySQL [jpcebria]: ").strip() or "jpcebria"
    contrasenya = getpass.getpass("Contrasenya de MySQL: ")
    engine = create_engine(f"mysql+pymysql://{usuari}:{quote_plus(contrasenya)}@localhost:3306/catchgene")
    
    df = pd.read_sql(SQL_QUERY, engine)
    if len(df) > max_files:
        df = df.sample(n=max_files, random_state=42).reset_index(drop=True)
        
    cols_excloure = {'pk_id_gene', 'pk_id_exp', 'gene_expressed', 'expression_value'}
    feature_cols = [c for c in df.columns if c not in cols_excloure]
    
    num_cols, cat_cols, txt_cols = [], [], []
    for col in feature_cols:
        if pd.api.types.is_numeric_dtype(df[col]):
            df[col] = df[col].fillna(df[col].median())
            num_cols.append(col)
        else:
            df[col] = df[col].fillna('')
            if df[col].astype(str).str.len().mean() > 25:
                txt_cols.append(col)
            else:
                df[col] = df[col].replace('', 'Unknown')
                cat_cols.append(col)
                
    transformers = []
    if num_cols:
        transformers.append(('num', StandardScaler(), num_cols))
    if cat_cols:
        transformers.append(('cat', OneHotEncoder(handle_unknown='ignore'), cat_cols))
    for t_col in txt_cols:
        transformers.append((f'txt_{t_col}', TfidfVectorizer(max_features=200, stop_words='english'), t_col))
        
    preprocessor = ColumnTransformer(transformers=transformers)
    y = (df['gene_expressed'] == 'YES').astype(np.float32).values
    
    return df, y, preprocessor, feature_cols
