import getpass
import re
from urllib.parse import quote_plus
import pandas as pd
import numpy as np
from sqlalchemy import create_engine, text
from sqlalchemy.exc import OperationalError
from sklearn.preprocessing import StandardScaler, OneHotEncoder
from sklearn.feature_extraction.text import TfidfVectorizer, ENGLISH_STOP_WORDS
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
    p.name_platform AS platform,
    tc.name_tr AS rna_technique,
    e.gene_expressed
FROM expression e
JOIN experiments exp ON e.pk_fk_id_exp = exp.pk_id_exp
JOIN exp_tr tr ON exp.pk_id_exp = tr.pk_fk_id_exp
JOIN transcription_catalog tc ON tr.fk_id_tr = tc.pk_id_tr
JOIN genes g ON e.pk_fk_id_gene = g.pk_id_gene
JOIN biosamples b ON exp.fk_id_biosample = b.pk_id_biosample
JOIN organisms o ON b.fk_id_organism = o.pk_id_organism
JOIN tissues t ON b.fk_id_tissue = t.pk_id_tissue
JOIN platforms p ON exp.fk_id_platform = p.pk_id_platform
LEFT JOIN go_agg ga ON g.pk_id_gene = ga.pk_fk_id_gene
WHERE e.gene_expressed IS NOT NULL
  AND tc.name_tr != 'Long-read RNA-seq';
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
            nn.Dropout(0.4),
            
            nn.Linear(256, 128),
            nn.BatchNorm1d(128),
            nn.ReLU(),
            nn.Dropout(0.3),
            
            nn.Linear(128, 1)
        )
        
    def forward(self, x):
        return self.network(x).squeeze(-1)

def netejar_text_biologic(serie):
    # Elimina cites PubMed:1234, codis d'evidència ECO:0000256 i números aïllats
    s = serie.astype(str).str.replace(r'PubMed:\d+|ECO:\d+', ' ', regex=True)
    s = s.str.replace(r'\b\d+\b', ' ', regex=True)
    return s

def carregar_dades_i_preprocessor(max_files=200000):
    max_intents = 3
    for intent in range(1, max_intents + 1):
        usuari = input("Usuari de MySQL [jpcebria]: ").strip() or "jpcebria"
        contrasenya = getpass.getpass("Contrasenya de MySQL: ")
        engine = create_engine(f"mysql+pymysql://{usuari}:{quote_plus(contrasenya)}@localhost:3306/catchgene")
        try:
            with engine.connect() as conn:
                conn.execute(text("SELECT 1"))
            break
        except OperationalError as e:
            if "1045" in str(e):
                if intent < max_intents:
                    print(f"❌ Wrong password (intent {intent}/{max_intents}). Torna-ho a provar.\n")
                else:
                    print(f"❌ Wrong password (intent {intent}/{max_intents}). Sortint del programa...")
                    raise SystemExit(1)
            else:
                print(f"❌ Error de connexió amb MySQL: {e.orig}\n")
                raise SystemExit(1)

    df = pd.read_sql(SQL_QUERY, engine)
    if len(df) > max_files:
        df = df.sample(n=max_files, random_state=42).reset_index(drop=True)
        
    cols_excloure = {'pk_id_gene', 'pk_id_exp', 'gene_expressed', 'expression_value'}
    feature_cols = [c for c in df.columns if c not in cols_excloure]
    
    bio_stopwords = list(ENGLISH_STOP_WORDS.union({
        'protein', 'proteins', 'process', 'activity', 'cell', 'cells', 
        'cellular', 'involved', 'required', 'function', 'component', 'complex', 'pubmed', 'eco'
    }))

    num_cols, cat_cols, txt_cols = [], [], []
    for col in feature_cols:
        if pd.api.types.is_numeric_dtype(df[col]):
            df[col] = df[col].fillna(df[col].median())
            num_cols.append(col)
        else:
            df[col] = df[col].fillna('')
            if df[col].astype(str).str.len().mean() > 25:
                if col != 'go_ids':
                    df[col] = netejar_text_biologic(df[col])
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
        if t_col == 'go_ids':
            # Accepta tant el format 'GO:0000269' com '0000269'
            transformers.append((f'txt_{t_col}', TfidfVectorizer(max_features=200, token_pattern=r'(?u)\b(?:GO:)?\d+\b'), t_col))

        else:
            transformers.append((f'txt_{t_col}', TfidfVectorizer(max_features=200, stop_words=bio_stopwords), t_col))
        
    preprocessor = ColumnTransformer(transformers=transformers)
    y = (df['gene_expressed'] == 'YES').astype(np.float32).values
    
    return df, y, preprocessor, feature_cols
