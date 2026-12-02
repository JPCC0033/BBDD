# Experiment Report: CatchGeneNet (`q_3251614e`)

## 1. Resum de l'Execució i Dades
* **Data i hora:** 2026-12-02 17:01:44
* **Total de registres processats:** 12,788 (Train: 10,178 | Test: 2,610)
* **Balanç de classes:** 8,211 Expressats (`YES`, 64.2%) vs 4,577 Inactius (`NO`, 35.8%)
* **Estratègia de partició:** `GroupShuffleSplit` agrupat per `pk_id_gene` (80% Train / 20% Test) per evitar *data leakage* entre observacions del mateix gen.

## 2. Preprocessament i Features Detectades (12 variables -> 612 dimensions)
* **Variables Numèriques (`StandardScaler`):** `avg_histone_signal`, `avg_chromatin_access`, `avg_tf_binding`, `num_epigenetic_assays`
* **Variables Categòriques (`OneHotEncoder`):** `age`, `sex`, `species`, `tissue`, `rna_technique`
* **Variables de Text / NLP (`TfidfVectorizer`):** `description_gene`, `go_terms`, `go_ids`

## 3. Arquitectura i Hiperparàmetres
* **Model:** Perceptró Multicapa (`CatchGeneClassifier`: `612 -> 256 -> 128 -> 1`) amb `BatchNorm1d`, `ReLU` i `Dropout(0.3 / 0.2)`.
* **Funció de pèrdua:** `BCEWithLogitsLoss` ponderada amb `pos_weight = 0.5511`.
* **Optimitzador:** `Adam` (`lr=1e-3`, `weight_decay=1e-4`) durant `12` èpoques (`batch_size=512`).

## 4. Resultats en Conjunt de Test (Gens no vists)
* **ROC-AUC:** `0.7400`
* **PR-AUC:** `0.8135`
* **Accuracy (llindar 0.50):** `69.62%`
* **F1-Score (llindar 0.50):** `0.7451` *(F1 màxim possible: `0.7918` amb llindar `0.424`)*

```text
                 precision    recall  f1-score   support

  NO (Inactive)       0.57      0.68      0.62       961
YES (Expressed)       0.79      0.70      0.75      1649

       accuracy                           0.70      2610
      macro avg       0.68      0.69      0.68      2610
   weighted avg       0.71      0.70      0.70      2610

```

## 5. Consulta SQL Utilitzada (`SQL_QUERY`)
Aquesta és la consulta exacta executada contra la base de dades `catchgene` per construir el *dataset* d'aquest experiment:

```sql
WITH go_agg as (
    SELECT ggo.pk_fk_id_gene,
            GROUP_CONCAT(go.desc_GO SEPARATOR ' ') as go_terms,
            GROUP_CONCAT(go.GO_number SEPARATOR ' ') as go_ids
        FROM gene_go ggo
        JOIN gene_ontologies go ON ggo.pk_fk_id_GO = go.pk_id_GO
        GROUP BY ggo.pk_fk_id_gene
),
epigenetic_context AS (
    SELECT b_epi.fk_id_organism,
            e.pk_fk_id_gene,
            AVG(CASE WHEN hm.pk_fk_id_exp IS NOT NULL THEN e.expression_value END) as avg_histone_signal,
            AVG(CASE WHEN da.pk_fk_id_exp IS NOT NULL THEN e.expression_value END) as avg_chromatin_access,
            AVG(CASE WHEN tf.pk_fk_id_exp IS NOT NULL THEN e.expression_value END) as avg_tf_binding,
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
SELECT g.pk_id_gene,
        g.description_gene,
        ga.go_terms,
        ga.go_ids,
        b.age,
        b.sex,
        o.scientific_name AS species,
        t.name_tissue AS tissue,
        tc.name_tr AS rna_technique,
        COALESCE(epi.avg_histone_signal, 0) as avg_histone_signal,
        COALESCE(epi.avg_chromatin_access, 0) as avg_chromatin_access,
        COALESCE(epi.avg_tf_binding, 0) as avg_tf_binding,
        COALESCE(epi.num_epigenetic_assays, 0) as num_epigenetic_assays,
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
    JOIN epigenetic_context epi 
        ON b.fk_id_organism = epi.fk_id_organism 
        AND e.pk_fk_id_gene = epi.pk_fk_id_gene
    WHERE e.gene_expressed IS NOT NULL;
```

## 6. Fitxers Associats a aquesta Execució
* **Pesos del model:** `catchgene_classifier_q_3251614e.pth`
* **Preprocessador:** `catchgene_preprocessor_q_3251614e.joblib`
* **Gràfica d'avaluació:** `resultats_catchgene_nn_q_3251614e.png`

---

## 7. Anàlisi d'Interpretabilitat i Conclusions (`interpret_NN.py`)

### Rànquing d'Importància de Variables (*Permutation Importance*)
En permutar aleatòriament cada columna sobre el conjunt de test (`ROC-AUC Base = 0.7400`), observem quin pes real té cada dada en la predicció:

| Posició | Variable | Caiguda de ROC-AUC | AUC sense variable |
| :---: | :--- | :---: | :---: |
| 1 | `go_terms` | **-0.0570** | 0.6829 |
| 2 | `description_gene` | **-0.0465** | 0.6934 |
| 3 | `avg_chromatin_access` | **-0.0261** | 0.7139 |
| 4 | `go_ids` | **-0.0237** | 0.7163 |
| 5 | `avg_histone_signal` | **-0.0163** | 0.7237 |
| 6 | `num_epigenetic_assays` | **-0.0160** | 0.7240 |
| 7 | `species` | **-0.0120** | 0.7280 |
| 8 | `age` | **-0.0000** | 0.7400 |
| 9 | `sex` | **-0.0000** | 0.7400 |
| 10 | `tissue` | **-0.0000** | 0.7400 |
| 11 | `rna_technique` | **-0.0000** | 0.7400 |
| 12 | `avg_tf_binding` | **--0.0014** | 0.7414 |

### Direcció de l'Efecte: Top 10 Activadors vs. Silenciadors (*Input × Gradient*)
A diferència dels pesos absoluts de la primera capa, el producte `Input × Gradient` avalua com cada terme empeny la predicció final de tota la xarxa cap a l'activació (`+`) o el silenciament (`-`):

| Rànquing | Terme Activador (`YES`) | Contribució Net (`Input×Grad`) | Terme Silenciador (`NO`) | Contribució Net (`Input×Grad`) |
| :---: | :--- | :---: | :--- | :---: |
| 1 | `0009792` | `+0.00806` | `signaling` | `-0.00733` |
| 2 | `negative` | `+0.00751` | `uniprotkb` | `-0.00586` |
| 3 | `rna` | `+0.00487` | `receptor` | `-0.00510` |
| 4 | `subunit` | `+0.00473` | `response` | `-0.00486` |
| 5 | `regulation` | `+0.00469` | `receptor` | `-0.00453` |
| 6 | `transcriptional` | `+0.00446` | `differentiation` | `-0.00397` |
| 7 | `membrane` | `+0.00440` | `0005576` | `-0.00387` |
| 8 | `signaling` | `+0.00436` | `neurons` | `-0.00376` |
| 9 | `transport` | `+0.00414` | `development` | `-0.00352` |
| 10 | `transcription` | `+0.00410` | `differentiation` | `-0.00328` |

### Conclusions Biològiques i Tècniques de l'Experiment
1. **Variables més influents:** Les tres variables amb més impacte en la capacitat discriminativa de la xarxa són `go_terms`, `description_gene`, `avg_chromatin_access`.
2. **Polaritat funcional:** La xarxa distingeix patrons moleculars que promouen l'expressió constitutiva d'aquells associats a gens reprimits o altament específics de teixit.
3. **Gràfica associada:** `nn_interpretability_q_3251614e.png`
