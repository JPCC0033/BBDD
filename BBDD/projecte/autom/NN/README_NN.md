# CatchGeneNet: Gene Expression Prediction via Neural Networks

This module implements an end-to-end Deep Learning pipeline built with **PyTorch**, directly connected to the **`catchgene`** relational database (MySQL). The goal is to predict whether a gene is transcriptionally active (`YES`) or inactive (`NO`) within a given experimental context by integrating genomic features, functional annotations (*Gene Ontology* / UniProt), and biosample metadata.

---

## Project Structure

The codebase follows a modular architecture to eliminate code duplication and ensure that any changes made to the SQL query propagate automatically across the entire workflow:

* **`config_nn.py`**: Central configuration module. Contains the optimized SQL query (`SQL_QUERY`), the neural network architecture (`CatchGeneClassifier`), and the dynamic data preprocessor (`ColumnTransformer`).
* **`NNbin.py`**: Main training and evaluation script. Splits the dataset without data leakage, trains the model, exports trained weights (`.pth` and `.joblib`) into the `runs/` directory, and generates performance plots (**ROC Curve** and **Confusion Matrix**).
* **`interpret_NN.py`**: Explainable AI (XAI) script. Loads the latest trained model, computes real feature importance via *Permutation Importance*, and extracts the highest-weighted functional keywords from the input layer.

---

## Methodology & Technical Decisions

### 1. Data Extraction & Flattening (`SQL_QUERY`)
To transform the normalized `catchgene` schema into a flat tabular matrix suitable for a neural network:
* **Aggregation CTEs (`WITH go_agg`, `genomic_agg`):** Prevent Cartesian products between the `expression` table (>1.4M rows) and many-to-many relationships (`gene_go` and `gene_ass`) by pre-summarizing GO terms, average gene length, and assembly *BUSCO* completeness scores per gene.
* **ISA Hierarchy Integration:** Unifies specialized experiment subtypes (`exp_tr`, `exp_da`, `exp_tf`, `exp_hm`) through `LEFT JOIN` and `CASE`/`COALESCE` statements to capture both the experimental modality and technical details (antibody, RNA extraction kit, or accessibility assay).
* **Target Variable (`gene_expressed`):** Leverages the binary label dynamically assigned by the database trigger based on technique-specific signal thresholds (`TR >= 5`, `DA >= 2`, `TF/HM >= 1`), allowing heterogeneous experimental scales to be modeled together.

### 2. Automated Preprocessing & Data Leakage Prevention
* **Dynamic Feature Detection:** Automatically inspects data types returned by MySQL and applies:
  * `StandardScaler` + median imputation for numerical features.
  * `OneHotEncoder` for categorical features.
  * Independent `TfidfVectorizer` pipelines for free-text fields (UniProt descriptions, GO descriptions, and `GO:XXXX` identifiers).
* **Gene-Grouped Splitting (`GroupShuffleSplit`):** Because the same gene appears across multiple experiments with identical functional descriptions, a standard random split would allow the network to memorize specific genes (*Data Leakage*). The 80% Train / 20% Test split groups all observations by `pk_id_gene`, evaluating true generalization on **completely unseen genes**.

### 3. Neural Network Architecture (`CatchGeneClassifier`)
A Feedforward Multi-Layer Perceptron (MLP) implemented in PyTorch:
* **Hidden Layer 1:** `Linear(input_dim -> 256)` + `BatchNorm1d` + `ReLU` + `Dropout(0.3)`
* **Hidden Layer 2:** `Linear(256 -> 128)` + `BatchNorm1d` + `ReLU` + `Dropout(0.2)`
* **Output Layer:** `Linear(128 -> 1)` (raw logits output).
* **Loss Function & Optimizer:** Class-weighted `BCEWithLogitsLoss` (`pos_weight` compensating for `YES`/`NO` class imbalance) optimized with `Adam` (`lr=1e-3`, `weight_decay=1e-4`).

---

## Results (Test Set)

Evaluated on a stratified random sample of **200,000 records** (40,198 test samples belonging to genes completely unseen during training):

| Metric | Score | Interpretation |
| :--- | :---: | :--- |
| **ROC-AUC** | **0.7553** | Strong discriminative power on unseen genes. |
| **Accuracy** | **67.88%** | Balanced overall classification accuracy across both classes. |
| **F1-Score (YES)** | **0.7039** | **77% precision** when predicting active gene expression. |
| **Recall (NO)** | **72.00%** | Effective detection of transcriptionally silenced genes. |

### Model Interpretability (*Permutation Importance*)
Impact analysis on test `ROC-AUC` confirms that predictions are driven by biological function rather than technical artifacts:
1. **Functional Annotations (`description_gene`, `go_terms`, `go_ids`):** Primary drivers of model predictions (permuting each field drops AUC by `-0.0207` to `-0.0611`), highlighting core housekeeping processes such as translation, membrane transport, and ubiquitination.
2. **Genomic & Evolutionary Context (`num_assemblies`, `species`):** Secondary decision tier (`-0.0488` and `-0.0473` AUC drop).
3. **Experimental Metadata (`technique_detail`, `avg_gene_length`, `platform`, `tissue`):** Provide fine-grained calibration based on cellular and instrumental context.

---

## Requirements & Usage

### Dependencies
```bash
pip install pandas numpy sqlalchemy pymysql scikit-learn torch joblib matplotlib
```

### Execution Order
1. Ensure the MySQL server is running with the populated `catchgene` database.
2. Train the model and generate performance figures:
   ```bash
   python NNbin.py
   ```
3. Run feature importance analysis and generate interpretability plots:
   ```bash
   python interpret_NN.py
   ```
