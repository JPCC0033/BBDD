# Experiment Report: CatchGeneNet (`q_d6ba310a`)

## 1. Resum de l'Execució i Dades
* **Data i hora:** 2026-12-02 16:52:36
* **Total de registres processats:** 200,000 (Train: 160,079 | Test: 39,921)
* **Balanç de classes:** 116,319 Expressats (`YES`, 58.2%) vs 83,681 Inactius (`NO`, 41.8%)
* **Estratègia de partició:** `GroupShuffleSplit` agrupat per `pk_id_gene` (80% Train / 20% Test) per evitar *data leakage* entre observacions del mateix gen.

## 2. Preprocessament i Features Detectades (12 variables -> 626 dimensions)
* **Variables Numèriques (`StandardScaler`):** `avg_histone_signal`, `avg_chromatin_access`, `avg_tf_binding`, `num_epigenetic_assays`
* **Variables Categòriques (`OneHotEncoder`):** `age`, `sex`, `species`, `tissue`, `rna_technique`
* **Variables de Text / NLP (`TfidfVectorizer`):** `description_gene`, `go_terms`, `go_ids`

## 3. Arquitectura i Hiperparàmetres
* **Model:** Perceptró Multicapa (`CatchGeneClassifier`: `626 -> 256 -> 128 -> 1`) amb `BatchNorm1d`, `ReLU` i `Dropout(0.3 / 0.2)`.
* **Funció de pèrdua:** `BCEWithLogitsLoss` ponderada amb `pos_weight = 0.7204`.
* **Optimitzador:** `Adam` (`lr=1e-3`, `weight_decay=1e-4`) durant `12` èpoques (`batch_size=512`).

## 4. Resultats en Conjunt de Test (Gens no vists)
* **ROC-AUC:** `0.7570`
* **PR-AUC:** `0.8086`
* **Accuracy (llindar 0.50):** `68.61%`
* **F1-Score (llindar 0.50):** `0.7121` *(F1 màxim possible: `0.7665` amb llindar `0.264`)*

```text
                 precision    recall  f1-score   support

  NO (Inactive)       0.60      0.71      0.65     16651
YES (Expressed)       0.77      0.67      0.71     23270

       accuracy                           0.69     39921
      macro avg       0.68      0.69      0.68     39921
   weighted avg       0.70      0.69      0.69     39921

```

## 5. Consulta SQL Utilitzada (`SQL_QUERY`)
Aquesta és la consulta exacta executada contra la base de dades `catchgene` per construir el *dataset* d'aquest experiment:

```sql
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
        b_epi.fk_id_organism,
        e.pk_fk_id_gene,
        AVG(CASE WHEN hm.pk_fk_id_exp IS NOT NULL THEN e.expression_value END) AS avg_histone_signal,
        AVG(CASE WHEN da.pk_fk_id_exp IS NOT NULL THEN e.expression_value END) AS avg_chromatin_access,
        AVG(CASE WHEN tf.pk_fk_id_exp IS NOT NULL THEN e.expression_value END) AS avg_tf_binding,
        COUNT(DISTINCT exp.pk_id_exp) AS num_epigenetic_assays
    FROM expression e
    JOIN experiments exp ON e.pk_fk_id_exp = exp.pk_id_exp
    JOIN biosamples b_epi ON exp.fk_id_biosample = b_epi.pk_id_biosample
    LEFT JOIN exp_hm hm ON exp.pk_id_exp = hm.pk_fk_id_exp
    LEFT JOIN exp_da da ON exp.pk_id_exp = da.pk_fk_id_exp
    LEFT JOIN exp_tf tf ON exp.pk_id_exp = tf.pk_fk_id_exp
    WHERE hm.pk_fk_id_exp IS NOT NULL 
       OR da.pk_fk_id_exp IS NOT NULL 
       OR tf.pk_fk_id_exp IS NOT NULL
    GROUP BY b_epi.fk_id_organism, e.pk_fk_id_gene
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
    ON b.fk_id_organism = epi.fk_id_organism 
    AND e.pk_fk_id_gene = epi.pk_fk_id_gene
WHERE e.gene_expressed IS NOT NULL;
```

## 6. Fitxers Associats a aquesta Execució
* **Pesos del model:** `catchgene_classifier_q_d6ba310a.pth`
* **Preprocessador:** `catchgene_preprocessor_q_d6ba310a.joblib`
* **Gràfica d'avaluació:** `resultats_catchgene_nn_q_d6ba310a.png`

---

## 7. Anàlisi d'Interpretabilitat i Conclusions (`interpret_NN.py`)

### Rànquing d'Importància de Variables (*Permutation Importance*)
En permutar aleatòriament cada columna sobre el conjunt de test (`ROC-AUC Base = 0.7570`), observem quin pes real té cada dada en la predicció:

| Posició | Variable | Caiguda de ROC-AUC | AUC sense variable |
| :---: | :--- | :---: | :---: |
| 1 | `description_gene` | **-0.0846** | 0.6724 |
| 2 | `go_terms` | **-0.0823** | 0.6746 |
| 3 | `species` | **-0.0362** | 0.7208 |
| 4 | `go_ids` | **-0.0318** | 0.7252 |
| 5 | `avg_histone_signal` | **-0.0006** | 0.7564 |
| 6 | `avg_tf_binding` | **-0.0006** | 0.7564 |
| 7 | `num_epigenetic_assays` | **-0.0004** | 0.7565 |
| 8 | `avg_chromatin_access` | **-0.0003** | 0.7567 |
| 9 | `age` | **-0.0000** | 0.7570 |
| 10 | `sex` | **-0.0000** | 0.7570 |
| 11 | `tissue` | **-0.0000** | 0.7570 |
| 12 | `rna_technique` | **-0.0000** | 0.7570 |

### Direcció de l'Efecte: Top 10 Activadors vs. Silenciadors (*Input × Gradient*)
A diferència dels pesos absoluts de la primera capa, el producte `Input × Gradient` avalua com cada terme empeny la predicció final de tota la xarxa cap a l'activació (`+`) o el silenciament (`-`):

| Rànquing | Terme Activador (`YES`) | Contribució Net (`Input×Grad`) | Terme Silenciador (`NO`) | Contribució Net (`Input×Grad`) |
| :---: | :--- | :---: | :--- | :---: |
| 1 | `membrane` | `+0.03739` | `receptor` | `-0.02935` |
| 2 | `regulation` | `+0.03469` | `immune` | `-0.02661` |
| 3 | `signaling` | `+0.03398` | `0005576` | `-0.01739` |
| 4 | `role` | `+0.02790` | `pathway` | `-0.01678` |
| 5 | `mitochondrial` | `+0.02714` | `0004984` | `-0.01500` |
| 6 | `pathway` | `+0.02493` | `plasma` | `-0.01341` |
| 7 | `transcription` | `+0.02452` | `cytoskeleton` | `-0.01225` |
| 8 | `binding` | `+0.02422` | `essential` | `-0.01193` |
| 9 | `signaling` | `+0.02339` | `ii` | `-0.01160` |
| 10 | `degradation` | `+0.02289` | `sperm` | `-0.01108` |

### Conclusions Biològiques i Tècniques de l'Experiment
1. **Variables més influents:** Les tres variables amb més impacte en la capacitat discriminativa de la xarxa són `description_gene`, `go_terms`, `species`.
2. **Polaritat funcional:** La xarxa distingeix patrons moleculars que promouen l'expressió constitutiva d'aquells associats a gens reprimits o altament específics de teixit.
3. **Gràfica associada:** `nn_interpretability_q_d6ba310a.png`
