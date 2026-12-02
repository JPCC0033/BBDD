# CatchGeneNet: Gene Expression Prediction via Neural Networks

This module implements an end-to-end Deep Learning pipeline built with **PyTorch**, directly connected to the **`catchgene`** relational database (MySQL). The goal is to predict whether a gene is transcriptionally active (`YES`, `TPM >= 5.0`) or silenced (`NO`) across animal species (*Metazoa*) by integrating functional annotations (*Gene Ontology* / UniProt) and biological context.

---

## Project Structure

The codebase follows a modular architecture to eliminate code duplication and ensure that any changes made to the SQL query propagate automatically across the entire workflow via SHA-256 query hashing (`QUERY_ID`):

* **`config_nn.py`**: Central configuration module. Contains the curated SQL query (`SQL_QUERY`), biological text cleaning rules, the neural network architecture (`CatchGeneClassifier`), and the dynamic preprocessor (`ColumnTransformer`).
* **`NNbin.py`**: Main training and evaluation script. Splits the dataset without data leakage (`GroupShuffleSplit`), tracks epoch-by-epoch generalization to save the best checkpoint (`.pth` and `.joblib`), generates a 6-panel diagnostic figure (`resultats_catchgene_nn_<QUERY_ID>.png`), and writes an automated Markdown report.
* **`interpret_NN.py`**: Explainable AI (XAI) script. Loads the best checkpoint, computes global feature importance via *Permutation Importance*, performs subgroup *Error Analysis* across species, and calculates signed *Input × Gradient* attributions to distinguish transcriptional activators from silencers (`nn_interpretability_<QUERY_ID>.png`).

---

## Methodology & Key Technical Decisions

### 1. Data Curation & Synthetic Noise Removal (`SQL_QUERY`)
Because `catchgene` combines 100% real experimental data from **EMBL-EBI Expression Atlas / UniProt / Gene Ontology** with simulated multi-omics TSS signals (`ENCODE` subset) and deterministic genomic coordinates (`gene_ass`), the final query enforces strict data purity:
* **Exclusion of Simulated Subsets:** Filters out synthetic `Long-read RNA-seq` / simulated multi-omics records and derived assembly metrics (`busco_score`, deterministic coordinates), training exclusively on **real RNA-seq expression measurements** from EMBL-EBI Expression Atlas.
* **GO Term Aggregation (`WITH go_agg`):** Prevents Cartesian products between `expression` (>1.2M rows) and `gene_go` by pre-concatenating `desc_GO` and `GO_number` identifiers per gene.

### 2. Biological Text Sanitization & Data Leakage Prevention
* **Removal of Documental Leakage:** UniProt descriptions frequently include curation metadata (`PubMed:XXXX` for experimentally studied genes vs. `ECO:XXXX` for automated annotations) that act as proxy shortcuts for expression levels. Regex sanitization strips all `PubMed` and `ECO` tags alongside generic biological stop words (`protein`, `cell`, `process`, `activity`, etc.), forcing the network to rely strictly on molecular function.
* **Intact GO Identifier Tokenization:** Uses a custom regex token pattern (`\b(?:GO:)?\d+\b`) so Gene Ontology identifiers (e.g., `GO:0004984`) are preserved as atomic features.
* **Gene-Grouped Splitting (`GroupShuffleSplit`):** Because the same gene appears across multiple experiments with identical functional annotations, all observations are grouped by `pk_id_gene` (80% Train / 20% Test). Evaluation metrics reflect true generalization on **completely unseen genes**.

### 3. Neural Network Architecture & Training (`CatchGeneClassifier`)
* **Architecture:** Feedforward Multi-Layer Perceptron (`input_dim -> 256 -> 128 -> 1`) with `BatchNorm1d`, `ReLU`, and regularized `Dropout(0.4 / 0.3)`.
* **Optimization & Checkpointing:** Class-weighted `BCEWithLogitsLoss` (`pos_weight` compensating for `YES`/`NO` class balance) trained with `Adam` (`lr=3e-4`, `weight_decay=1e-3`). Automatically saves the weights from the epoch achieving the highest validation `ROC-AUC` (*Best Checkpoint*) to prevent overfitting.

---

## Experimental Progression & Results

Using `QUERY_ID` experiment tracking, three iterative hypotheses were evaluated on a 200,000-record sample (~40,000 test samples from unseen genes):

| Experiment Version | Data Scope & Features | ROC-AUC | PR-AUC | F1-Score (`0.50`) | Key Takeaway |
| :--- | :--- | :---: | :---: | :---: | :--- |
| **1. Raw Baseline** | All tables + raw UniProt text | `0.7672` | `0.8144` | `0.7039` | Inflated by `PubMed`/`ECO` curation tags; early overfitting at Epoch 1. |
| **2. Multi-Omics (`INNER JOIN`)** | Subset with simulated TSS epigenetics (`~13k` rows) | `0.7400` | `0.8135` | `0.6980` | Synthetic accessibility signals and small sample size degraded generalization. |
| **3. Curated Real Data (Final)** | **100% real EMBL-EBI RNA-seq + sanitized GO/UniProt** | **`0.7755`** | **`0.8197`** | **`0.7121`** | **Best generalization (Epoch 3 checkpoint) driven purely by biological function.** |

### Detailed Test Metrics (Final Curated Model — `Best Checkpoint`)
* **ROC-AUC:** `0.7755`
* **PR-AUC:** `0.8197` (vs. `0.5800` random baseline)
* **Accuracy (Threshold 0.50):** `68.61%` (`71.6%` recall on `NO` silenced genes | `69.2%` recall on `YES` expressed genes)
* **Optimal F1-Score:** `0.7665` (at probability threshold `0.264`)

### Model Interpretability & Biological Validation (`interpret_NN.py`)
1. **Primary Predictive Drivers (*Permutation Importance*):** Functional annotations (`go_terms`: `-0.0840` AUC drop, `description_gene`: `-0.0828`, `go_ids`: `-0.0319`) and evolutionary context (`species`: `-0.0375`) account for the model's discriminative power.
2. **Cross-Species Performance (*Error Analysis*):** Achieves **`ROC-AUC > 0.80`** in well-annotated mammalian models (*Oryctolagus cuniculus*: `0.819`, *Homo sapiens*: `0.812`, *Rattus norvegicus*: `0.806`, *Bos taurus*: `0.797`), while identifying developmental dataset anomalies such as *Xenopus tropicalis* (`0.483`).
3. **Transcriptional Polarity (*Signed Input × Gradient*):**
   * **Top Expression Activators (`Push -> YES`):** Core housekeeping machinery including `rna`, `transcription`, `mitochondrial` respiration, `golgi`, and protein `degradation`.
   * **Top Expression Silencers (`Push -> NO`):** Highly tissue-restricted or specialized functions including `receptor` signaling, olfactory receptors (`GO:0004984`), `immune` response, and `extracellular region` (`GO:0005576`).

---

## Requirements & Usage

### Dependencies
```bash
pip install pandas numpy sqlalchemy pymysql scikit-learn torch joblib matplotlib
```

### Execution Order
1. Ensure the MySQL server is running with the populated `catchgene` database.
2. Train the model, save the best checkpoint, and generate diagnostic plots (`runs/resultats_catchgene_nn_<QUERY_ID>.png`):
   ```bash
   python NNbin.py
   ```
3. Compute feature importance, subgroup error analysis, and signed attributions (`runs/nn_interpretability_<QUERY_ID>.png`):
   ```bash
   python interpret_NN.py
   ```

### Visual Summary (`q_4869b9b5`)

#### Training Dynamics, Calibration & Evaluation Curves
![CatchGeneNet Training and Evaluation Results](runs/resultats_catchgene_nn_q_4869b9b5.png)

#### Explainable AI (XAI): Feature Importance, Species Error Analysis & Signed Attributions
![CatchGeneNet Interpretability Analysis](runs/nn_interpretability_q_4869b9b5.png)
