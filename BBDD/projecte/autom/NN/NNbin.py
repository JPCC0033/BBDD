import time
import joblib
import numpy as np
import matplotlib.pyplot as plt
from sklearn.model_selection import GroupShuffleSplit
from sklearn.metrics import (
    accuracy_score, f1_score, roc_auc_score, classification_report, 
    roc_curve, confusion_matrix, ConfusionMatrixDisplay,
    precision_recall_curve, average_precision_score
)
import torch
import torch.nn as nn
from torch.utils.data import TensorDataset, DataLoader
from datetime import datetime
import os
import pandas as pd
import copy

from config_nn import CatchGeneClassifier, carregar_dades_i_preprocessor, SQL_QUERY, QUERY_ID

np.random.seed(42)
torch.manual_seed(42)
if torch.cuda.is_available():
    torch.cuda.manual_seed_all(42)

t0 = time.time()
print("[1/4] Carregant dades des de MySQL i preparant columnes...")
df, y, preprocessor, feature_cols = carregar_dades_i_preprocessor(max_files=200000)
print(f"      -> {len(df):,} files carregades en {time.time() - t0:.1f}s | Features: {len(feature_cols)}")
print(f"      -> Expressats (YES): {int(y.sum()):,} ({y.mean()*100:.1f}%)")

gss = GroupShuffleSplit(n_splits=1, test_size=0.2, random_state=42)
train_idx, test_idx = next(gss.split(df, y, groups=df['pk_id_gene']))

print("[2/4] Transformant columnes i vectoritzant text...")
t1 = time.time()
X_train = preprocessor.fit_transform(df.iloc[train_idx]).toarray().astype(np.float32)
X_test = preprocessor.transform(df.iloc[test_idx]).toarray().astype(np.float32)
y_train, y_test = y[train_idx], y[test_idx]
print(f"      -> Matriu creada ({X_train.shape} files x {X_train.shape[-1]} columnes) en {time.time() - t1:.1f}s")

train_loader = DataLoader(TensorDataset(torch.tensor(X_train), torch.tensor(y_train)), batch_size=512, shuffle=True)
test_loader = DataLoader(TensorDataset(torch.tensor(X_test), torch.tensor(y_test)), batch_size=512)

device = torch.device('cuda' if torch.cuda.is_available() else 'cpu')
model = CatchGeneClassifier(X_train.shape[-1]).to(device)

num_neg = (y_train == 0).sum()
num_pos = (y_train == 1).sum()
pos_weight = torch.tensor([num_neg / num_pos], dtype=torch.float32).to(device)

criterion = nn.BCEWithLogitsLoss(pos_weight=pos_weight)
optimizer = torch.optim.Adam(model.parameters(), lr=3e-4, weight_decay=1e-3)

print(f"[3/4] Entrenant xarxa neuronal a {device} ({len(train_loader)} batches/època)...")
epochs = 12
history = {"train_loss": [], "val_loss": [], "val_auc": []}
best_val_auc = 0.0
best_epoch = 1
best_model_wts = copy.deepcopy(model.state_dict())
best_probs = None

for epoch in range(epochs):
    t_ep = time.time()
    model.train()
    train_loss = 0.0
    for batch_x, batch_y in train_loader:
        batch_x, batch_y = batch_x.to(device), batch_y.to(device)
        optimizer.zero_grad()
        loss = criterion(model(batch_x), batch_y)
        loss.backward()
        optimizer.step()
        train_loss += loss.item() * len(batch_y)
    
    model.eval()
    val_loss = 0.0
    ep_probs, ep_targets = [], []
    with torch.no_grad():
        for batch_x, batch_y in test_loader:
            batch_x, batch_y = batch_x.to(device), batch_y.to(device)
            logits = model(batch_x)
            val_loss += criterion(logits, batch_y).item() * len(batch_y)
            ep_probs.extend(torch.sigmoid(logits).cpu().numpy())
            ep_targets.extend(batch_y.cpu().numpy())
            
    avg_train_loss = train_loss / len(X_train)
    avg_val_loss = val_loss / len(X_test)
    ep_auc = roc_auc_score(ep_targets, ep_probs)
    
    history["train_loss"].append(avg_train_loss)
    history["val_loss"].append(avg_val_loss)
    history["val_auc"].append(ep_auc)

    marca_millor = ""
    if ep_auc > best_val_auc:
        best_val_auc = ep_auc
        best_epoch = epoch + 1
        best_model_wts = copy.deepcopy(model.state_dict())
        best_probs = np.array(ep_probs)
        marca_millor = " ⭐ [MILLOR MODEL]"
    
    print(f"Època {epoch+1:02d}/{epochs} | Train Loss: {avg_train_loss:.4f} | Val Loss: {avg_val_loss:.4f} | Val AUC: {ep_auc:.4f}{marca_millor} | Temps: {time.time() - t_ep:.1f}s")

# Carreguem els pesos de la millor època abans d'avaluar i guardar!
model.load_state_dict(best_model_wts)
print(f"\n[4/4] Avaluant en test amb el millor checkpoint (Època {best_epoch:02d}, AUC = {best_val_auc:.4f})...")
all_probs = best_probs
all_targets = np.array(ep_targets).astype(int)

precisions, recalls, thresholds = precision_recall_curve(all_targets, all_probs)
f1_scores = (2 * precisions * recalls) / (precisions + recalls + 1e-8)
best_idx = np.argmax(f1_scores)
best_thresh = float(thresholds[best_idx]) if best_idx < len(thresholds) else 0.5

all_preds = (all_probs >= 0.5).astype(int)
acc = accuracy_score(all_targets, all_preds)
f1 = f1_score(all_targets, all_preds, zero_division=0)
auc = roc_auc_score(all_targets, all_probs)
pr_auc = average_precision_score(all_targets, all_probs)

print("\n--- RESULTATS EN TEST (Llindar 0.50) ---")
print(f"Accuracy: {acc*100:.2f}% | F1-Score: {f1:.4f} | ROC-AUC: {auc:.4f} | PR-AUC: {pr_auc:.4f}")
print(f"Llindar òptim suggerit per F1: {best_thresh:.3f} (F1 màxim: {f1_scores[best_idx]:.4f})\n")
print(classification_report(all_targets, all_preds, target_names=['NO (Inactive)', 'YES (Expressed)'], zero_division=0))

os.makedirs("runs", exist_ok=True)
model_path = f"runs/catchgene_classifier_{QUERY_ID}.pth"
prep_path = f"runs/catchgene_preprocessor_{QUERY_ID}.joblib"
plot_path = f"runs/resultats_catchgene_nn_{QUERY_ID}.png"
report_path = f"runs/report_catchgene_{QUERY_ID}.md"

torch.save(model.state_dict(), model_path)
joblib.dump(preprocessor, prep_path)

fig, axes = plt.subplots(2, 3, figsize=(18, 10), dpi=300)
ep_range = range(1, epochs + 1)

axes[0, 0].plot(ep_range, history["train_loss"], marker="o", color="#2563eb", lw=2, label="Train Loss")
axes[0, 0].plot(ep_range, history["val_loss"], marker="s", color="#dc2626", lw=2, linestyle="--", label="Test (Val) Loss")
axes[0, 0].set_title("Learning Curve (Loss per Epoch)", fontsize=11, fontweight="bold")
axes[0, 0].set_xlabel("Epoch")
axes[0, 0].set_ylabel("BCE Weighted Loss")
axes[0, 0].legend(frameon=True)
axes[0, 0].grid(alpha=0.3)

axes[0, 1].plot(ep_range, history["val_auc"], marker="o", color="#0d9488", lw=2.5, label="Test ROC-AUC")
axes[0, 1].set_title("Generalization Progress (Test ROC-AUC)", fontsize=11, fontweight="bold")
axes[0, 1].set_xlabel("Epoch")
axes[0, 1].set_ylabel("ROC-AUC")
axes[0, 1].legend(loc="lower right", frameon=True)
axes[0, 1].grid(alpha=0.3)

axes[0, 2].hist(all_probs[all_targets == 0], bins=40, alpha=0.6, color="#64748b", density=True, label="True NO (Inactive)")
axes[0, 2].hist(all_probs[all_targets == 1], bins=40, alpha=0.6, color="#2563eb", density=True, label="True YES (Expressed)")
axes[0, 2].axvline(0.5, color="#0f172a", linestyle="--", lw=1.5, label="Default Threshold (0.50)")
axes[0, 2].axvline(best_thresh, color="#10b981", linestyle=":", lw=2, label=f"Optimal F1 Threshold ({best_thresh:.2f})")
axes[0, 2].set_title("Predicted Probability Distribution", fontsize=11, fontweight="bold")
axes[0, 2].set_xlabel("Predicted Probability P(YES)")
axes[0, 2].set_ylabel("Density")
axes[0, 2].legend(fontsize=8.5, frameon=True)
axes[0, 2].grid(alpha=0.3)

fpr, tpr, _ = roc_curve(all_targets, all_probs)
diagonal = np.linspace(0.0, 1.0, 100)
axes[1, 0].plot(fpr, tpr, color="#2563eb", lw=2.5, label=f"CatchGeneNet (AUC = {auc:.4f})")
axes[1, 0].plot(diagonal, diagonal, color="#94a3b8", lw=1.5, linestyle="--", label="Random (AUC = 0.5000)")
axes[1, 0].set_xlim([0.0, 1.0])
axes[1, 0].set_ylim([0.0, 1.05])
axes[1, 0].set_xlabel("False Positive Rate (1 - Specificity)")
axes[1, 0].set_ylabel("True Positive Rate (Sensitivity)")
axes[1, 0].set_title("ROC Curve (Test Set)", fontsize=11, fontweight="bold")
axes[1, 0].legend(loc="lower right", frameon=True)
axes[1, 0].grid(alpha=0.3)

baseline_pr = all_targets.mean()
axes[1, 1].plot(recalls, precisions, color="#10b981", lw=2.5, label=f"CatchGeneNet (PR-AUC = {pr_auc:.4f})")
axes[1, 1].axhline(baseline_pr, color="#94a3b8", lw=1.5, linestyle="--", label=f"Baseline ({baseline_pr:.2f})")
axes[1, 1].set_xlim([0.0, 1.0])
axes[1, 1].set_ylim([0.0, 1.05])
axes[1, 1].set_xlabel("Recall (Sensitivity)")
axes[1, 1].set_ylabel("Precision (PPV)")
axes[1, 1].set_title("Precision-Recall Curve (Test Set)", fontsize=11, fontweight="bold")
axes[1, 1].legend(loc="upper right", frameon=True)
axes[1, 1].grid(alpha=0.3)

cm = confusion_matrix(all_targets, all_preds, normalize="true")
disp = ConfusionMatrixDisplay(confusion_matrix=cm, display_labels=["NO (Inactive)", "YES (Expressed)"])
disp.plot(ax=axes[1, 2], cmap="Blues", values_format=".1%", colorbar=False)
axes[1, 2].set_title("Normalized Confusion Matrix (Threshold 0.50)", fontsize=11, fontweight="bold")
axes[1, 2].set_xlabel("Predicted Label")
axes[1, 2].set_ylabel("True Label (DB Trigger)")

plt.tight_layout(pad=2.0)
plt.savefig(plot_path, bbox_inches="tight")
print(f"Artefactes guardats sense sobreescriure a la carpeta 'runs/' amb marca de temps: {QUERY_ID}")

num_detectades = [c for c in feature_cols if pd.api.types.is_numeric_dtype(df[c])]
txt_detectades = [c for c in feature_cols if not pd.api.types.is_numeric_dtype(df[c]) and df[c].astype(str).str.len().mean() > 25]
cat_detectades = [c for c in feature_cols if c not in num_detectades and c not in txt_detectades]

report_content = f"""# Experiment Report: CatchGeneNet (`{QUERY_ID}`)

## 1. Resum de l'Execució i Dades
* **Data i hora:** {datetime.now().strftime("%Y-%m-%d %H:%M:%S")}
* **Total de registres processats:** {len(df):,} (Train: {len(X_train):,} | Test: {len(X_test):,})
* **Balanç de classes:** {int(y.sum()):,} Expressats (`YES`, {y.mean()*100:.1f}%) vs {len(y)-int(y.sum()):,} Inactius (`NO`, {(1-y.mean())*100:.1f}%)
* **Estratègia de partició:** `GroupShuffleSplit` agrupat per `pk_id_gene` (80% Train / 20% Test) per evitar *data leakage* entre observacions del mateix gen.

## 2. Preprocessament i Features Detectades ({len(feature_cols)} variables -> {X_train.shape[-1]} dimensions)
* **Variables Numèriques (`StandardScaler`):** {', '.join(f'`{c}`' for c in num_detectades) or 'Cap'}
* **Variables Categòriques (`OneHotEncoder`):** {', '.join(f'`{c}`' for c in cat_detectades) or 'Cap'}
* **Variables de Text / NLP (`TfidfVectorizer`):** {', '.join(f'`{c}`' for c in txt_detectades) or 'Cap'}

## 3. Arquitectura i Hiperparàmetres
* **Model:** Perceptró Multicapa (`CatchGeneClassifier`: `{X_train.shape[-1]} -> 256 -> 128 -> 1`) amb `BatchNorm1d`, `ReLU` i `Dropout(0.3 / 0.2)`.
* **Funció de pèrdua:** `BCEWithLogitsLoss` ponderada amb `pos_weight = {num_neg/num_pos:.4f}`.
* **Optimitzador:** `Adam` (`lr=1e-3`, `weight_decay=1e-4`) durant `{epochs}` èpoques (`batch_size=512`).

## 4. Resultats en Conjunt de Test (Gens no vists)
* **ROC-AUC:** `{auc:.4f}`
* **PR-AUC:** `{pr_auc:.4f}`
* **Accuracy (llindar 0.50):** `{acc*100:.2f}%`
* **F1-Score (llindar 0.50):** `{f1:.4f}` *(F1 màxim possible: `{f1_scores[best_idx]:.4f}` amb llindar `{best_thresh:.3f}`)*

```text
{classification_report(all_targets, all_preds, target_names=['NO (Inactive)', 'YES (Expressed)'], zero_division=0)}
```

## 5. Consulta SQL Utilitzada (`SQL_QUERY`)
Aquesta és la consulta exacta executada contra la base de dades `catchgene` per construir el *dataset* d'aquest experiment:

```sql
{SQL_QUERY.strip()}
```

## 6. Fitxers Associats a aquesta Execució
* **Pesos del model:** `catchgene_classifier_{QUERY_ID}.pth`
* **Preprocessador:** `catchgene_preprocessor_{QUERY_ID}.joblib`
* **Gràfica d'avaluació:** `resultats_catchgene_nn_{QUERY_ID}.png`
"""

with open(report_path, "w", encoding="utf-8") as f:
    f.write(report_content)

print(f"Report detallat generat a '{report_path}'")
