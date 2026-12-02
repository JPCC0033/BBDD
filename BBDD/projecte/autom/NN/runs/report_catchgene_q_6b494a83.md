# Experiment Report: CatchGeneNet (`q_6b494a83`)

## 1. Resum de l'Execució i Dades
* **Data i hora:** 2026-12-02 16:29:30
* **Total de registres processats:** 200,000 (Train: 159,565 | Test: 40,435)
* **Balanç de classes:** 116,015 Expressats (`YES`, 58.0%) vs 83,985 Inactius (`NO`, 42.0%)
* **Estratègia de partició:** `GroupShuffleSplit` agrupat per `pk_id_gene` (80% Train / 20% Test) per evitar *data leakage* entre observacions del mateix gen.

## 2. Preprocessament i Features Detectades (12 variables -> 626 dimensions)
* **Variables Numèriques (`StandardScaler`):** `avg_histone_signal`, `avg_chromatin_access`, `avg_tf_binding`, `num_epigenetic_assays`
* **Variables Categòriques (`OneHotEncoder`):** `age`, `sex`, `species`, `tissue`, `rna_technique`
* **Variables de Text / NLP (`TfidfVectorizer`):** `description_gene`, `go_terms`, `go_ids`

## 3. Arquitectura i Hiperparàmetres
* **Model:** Perceptró Multicapa (`CatchGeneClassifier`: `626 -> 256 -> 128 -> 1`) amb `BatchNorm1d`, `ReLU` i `Dropout(0.3 / 0.2)`.
* **Funció de pèrdua:** `BCEWithLogitsLoss` ponderada amb `pos_weight = 0.7243`.
* **Optimitzador:** `Adam` (`lr=1e-3`, `weight_decay=1e-4`) durant `12` èpoques (`batch_size=512`).

## 4. Resultats en Conjunt de Test (Gens no vists)
* **ROC-AUC:** `0.7672`
* **PR-AUC:** `0.8144`
* **Accuracy (llindar 0.50):** `69.30%`
* **F1-Score (llindar 0.50):** `0.7191` *(F1 màxim possible: `0.7703` amb llindar `0.232`)*

```text
                 precision    recall  f1-score   support

  NO (Inactive)       0.62      0.72      0.66     16958
YES (Expressed)       0.77      0.68      0.72     23477

       accuracy                           0.69     40435
      macro avg       0.69      0.70      0.69     40435
   weighted avg       0.70      0.69      0.69     40435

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
```

## 6. Fitxers Associats a aquesta Execució
* **Pesos del model:** `catchgene_classifier_q_6b494a83.pth`
* **Preprocessador:** `catchgene_preprocessor_q_6b494a83.joblib`
* **Gràfica d'avaluació:** `resultats_catchgene_nn_q_6b494a83.png`

---

## 7. Anàlisi d'Interpretabilitat i Conclusions (`interpret_NN.py`)

### Rànquing d'Importància de Variables (*Permutation Importance*)
En permutar aleatòriament cada columna sobre el conjunt de test (`ROC-AUC Base = 0.7672`), observem quin pes real té cada dada en la predicció:

| Posició | Variable | Caiguda de ROC-AUC | AUC sense variable |
| :---: | :--- | :---: | :---: |
| 1 | `description_gene` | **-0.0965** | 0.6707 |
| 2 | `go_terms` | **-0.0865** | 0.6807 |
| 3 | `species` | **-0.0412** | 0.7260 |
| 4 | `go_ids` | **-0.0349** | 0.7324 |
| 5 | `age` | **-0.0000** | 0.7672 |
| 6 | `sex` | **-0.0000** | 0.7672 |
| 7 | `tissue` | **-0.0000** | 0.7672 |
| 8 | `rna_technique` | **-0.0000** | 0.7672 |
| 9 | `avg_histone_signal` | **-0.0000** | 0.7672 |
| 10 | `avg_chromatin_access` | **-0.0000** | 0.7672 |
| 11 | `avg_tf_binding` | **-0.0000** | 0.7672 |
| 12 | `num_epigenetic_assays` | **-0.0000** | 0.7672 |

### Direcció de l'Efecte: Top 10 Activadors vs. Silenciadors (*Input × Gradient*)
A diferència dels pesos absoluts de la primera capa, el producte `Input × Gradient` avalua com cada terme empeny la predicció final de tota la xarxa cap a l'activació (`+`) o el silenciament (`-`):

| Rànquing | Terme Activador (`YES`) | Contribució Net (`Input×Grad`) | Terme Silenciador (`NO`) | Contribució Net (`Input×Grad`) |
| :---: | :--- | :---: | :--- | :---: |
| 1 | `0000269` | `+0.16677` | `eco` | `-0.06900` |
| 2 | `pubmed` | `+0.16298` | `response` | `-0.04300` |
| 3 | `protein` | `+0.07754` | `cell` | `-0.03154` |
| 4 | `process` | `+0.06280` | `plasma` | `-0.02784` |
| 5 | `complex` | `+0.06210` | `activity` | `-0.02729` |
| 6 | `cellular` | `+0.05010` | `0004984` | `-0.02414` |
| 7 | `rna` | `+0.04400` | `cells` | `-0.02403` |
| 8 | `cell` | `+0.04380` | `intracellular` | `-0.01846` |
| 9 | `involved` | `+0.03192` | `polymerase` | `-0.01751` |
| 10 | `required` | `+0.02931` | `receptor` | `-0.01699` |

### Conclusions Biològiques i Tècniques de l'Experiment
1. **Variables més influents:** Les tres variables amb més impacte en la capacitat discriminativa de la xarxa són `description_gene`, `go_terms`, `species`.
2. **Polaritat funcional:** La xarxa distingeix patrons moleculars que promouen l'expressió constitutiva d'aquells associats a gens reprimits o altament específics de teixit.
3. **Gràfica associada:** `nn_interpretability_q_6b494a83.png`
