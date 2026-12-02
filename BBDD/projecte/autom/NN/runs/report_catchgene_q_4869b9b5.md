# Experiment Report: CatchGeneNet (`q_4869b9b5`)

## 1. Resum de l'Execució i Dades
* **Data i hora:** 2026-12-02 17:11:12
* **Total de registres processats:** 200,000 (Train: 159,565 | Test: 40,435)
* **Balanç de classes:** 115,964 Expressats (`YES`, 58.0%) vs 84,036 Inactius (`NO`, 42.0%)
* **Estratègia de partició:** `GroupShuffleSplit` agrupat per `pk_id_gene` (80% Train / 20% Test) per evitar *data leakage* entre observacions del mateix gen.

## 2. Preprocessament i Features Detectades (9 variables -> 623 dimensions)
* **Variables Numèriques (`StandardScaler`):** Cap
* **Variables Categòriques (`OneHotEncoder`):** `age`, `sex`, `species`, `tissue`, `platform`, `rna_technique`
* **Variables de Text / NLP (`TfidfVectorizer`):** `description_gene`, `go_terms`, `go_ids`

## 3. Arquitectura i Hiperparàmetres
* **Model:** Perceptró Multicapa (`CatchGeneClassifier`: `623 -> 256 -> 128 -> 1`) amb `BatchNorm1d`, `ReLU` i `Dropout(0.3 / 0.2)`.
* **Funció de pèrdua:** `BCEWithLogitsLoss` ponderada amb `pos_weight = 0.7238`.
* **Optimitzador:** `Adam` (`lr=1e-3`, `weight_decay=1e-4`) durant `12` èpoques (`batch_size=512`).

## 4. Resultats en Conjunt de Test (Gens no vists)
* **ROC-AUC:** `0.7755`
* **PR-AUC:** `0.8197`
* **Accuracy (llindar 0.50):** `70.20%`
* **F1-Score (llindar 0.50):** `0.7289` *(F1 màxim possible: `0.7729` amb llindar `0.277`)*

```text
                 precision    recall  f1-score   support

  NO (Inactive)       0.63      0.72      0.67     17035
YES (Expressed)       0.77      0.69      0.73     23400

       accuracy                           0.70     40435
      macro avg       0.70      0.70      0.70     40435
   weighted avg       0.71      0.70      0.70     40435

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
```

## 6. Fitxers Associats a aquesta Execució
* **Pesos del model:** `catchgene_classifier_q_4869b9b5.pth`
* **Preprocessador:** `catchgene_preprocessor_q_4869b9b5.joblib`
* **Gràfica d'avaluació:** `resultats_catchgene_nn_q_4869b9b5.png`

---

## 7. Anàlisi d'Interpretabilitat i Conclusions (`interpret_NN.py`)

### Rànquing d'Importància de Variables (*Permutation Importance*)
En permutar aleatòriament cada columna sobre el conjunt de test (`ROC-AUC Base = 0.7755`), observem quin pes real té cada dada en la predicció:

| Posició | Variable | Caiguda de ROC-AUC | AUC sense variable |
| :---: | :--- | :---: | :---: |
| 1 | `go_terms` | **-0.0840** | 0.6915 |
| 2 | `description_gene` | **-0.0828** | 0.6927 |
| 3 | `species` | **-0.0375** | 0.7380 |
| 4 | `go_ids` | **-0.0319** | 0.7436 |
| 5 | `age` | **-0.0000** | 0.7755 |
| 6 | `sex` | **-0.0000** | 0.7755 |
| 7 | `tissue` | **-0.0000** | 0.7755 |
| 8 | `platform` | **-0.0000** | 0.7755 |
| 9 | `rna_technique` | **-0.0000** | 0.7755 |

### Direcció de l'Efecte: Top 10 Activadors vs. Silenciadors (*Input × Gradient*)
A diferència dels pesos absoluts de la primera capa, el producte `Input × Gradient` avalua com cada terme empeny la predicció final de tota la xarxa cap a l'activació (`+`) o el silenciament (`-`):

| Rànquing | Terme Activador (`YES`) | Contribució Net (`Input×Grad`) | Terme Silenciador (`NO`) | Contribució Net (`Input×Grad`) |
| :---: | :--- | :---: | :--- | :---: |
| 1 | `regulation` | `+0.04184` | `receptor` | `-0.03994` |
| 2 | `rna` | `+0.03736` | `specific` | `-0.01907` |
| 3 | `transcription` | `+0.03551` | `0005576` | `-0.01891` |
| 4 | `mitochondrial` | `+0.02867` | `immune` | `-0.01660` |
| 5 | `signaling` | `+0.02506` | `receptor` | `-0.01618` |
| 6 | `membrane` | `+0.02030` | `essential` | `-0.01372` |
| 7 | `golgi` | `+0.01970` | `polymerase` | `-0.01278` |
| 8 | `transcriptional` | `+0.01963` | `uniprotkb` | `-0.01245` |
| 9 | `degradation` | `+0.01849` | `cytoplasm` | `-0.01219` |
| 10 | `mediates` | `+0.01767` | `0004984` | `-0.01204` |

### Conclusions Biològiques i Tècniques de l'Experiment
1. **Variables més influents:** Les tres variables amb més impacte en la capacitat discriminativa de la xarxa són `go_terms`, `description_gene`, `species`.
2. **Polaritat funcional:** La xarxa distingeix patrons moleculars que promouen l'expressió constitutiva d'aquells associats a gens reprimits o altament específics de teixit.
3. **Gràfica associada:** `nn_interpretability_q_4869b9b5.png`
