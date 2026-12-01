import time
import joblib
import numpy as np
import matplotlib.pyplot as plt
from sklearn.model_selection import GroupShuffleSplit
from sklearn.metrics import accuracy_score, f1_score, roc_auc_score, classification_report, roc_curve, confusion_matrix, ConfusionMatrixDisplay
import torch
import torch.nn as nn
from torch.utils.data import TensorDataset, DataLoader
from datetime import datetime
import os
import pandas as pd

# Importem la configuració única
from config_nn import CatchGeneClassifier, carregar_dades_i_preprocessor, SQL_QUERY, QUERY_ID

# 0. REPRODUCTIBILITAT
np.random.seed(42)
torch.manual_seed(42)
if torch.cuda.is_available():
    torch.cuda.manual_seed_all(42)

# 1. CÀRREGA AUTOMÀTICA DES DE config_nn.py
t0 = time.time()
print("[1/4] Carregant dades des de MySQL i preparant columnes...")
df, y, preprocessor, feature_cols = carregar_dades_i_preprocessor(max_files=200000)
print(f"      -> {len(df):,} files carregades en {time.time() - t0:.1f}s | Features: {len(feature_cols)}")
print(f"      -> Expressats (YES): {int(y.sum()):,} ({y.mean()*100:.1f}%)")

gss = GroupShuffleSplit(n_splits=1, test_size=0.2, random_state=42)
train_idx, test_idx = next(gss.split(df, y, groups=df['pk_id_gene']))

# 2. TRANSFORMACIÓ DE MATRIUS
print("[2/4] Transformant columnes i vectoritzant text...")
t1 = time.time()
X_train = preprocessor.fit_transform(df.iloc[train_idx]).toarray().astype(np.float32)
X_test = preprocessor.transform(df.iloc[test_idx]).toarray().astype(np.float32)
y_train, y_test = y[train_idx], y[test_idx]
print(f"      -> Matriu creada ({X_train.shape} files x {X_train.shape[-1]} columnes) en {time.time() - t1:.1f}s")

train_loader = DataLoader(TensorDataset(torch.tensor(X_train), torch.tensor(y_train)), batch_size=512, shuffle=True)
test_loader = DataLoader(TensorDataset(torch.tensor(X_test), torch.tensor(y_test)), batch_size=512)

# 3. ENTRENAMENT
device = torch.device('cuda' if torch.cuda.is_available() else 'cpu')
model = CatchGeneClassifier(X_train.shape[-1]).to(device)

num_neg = (y_train == 0).sum()
num_pos = (y_train == 1).sum()
pos_weight = torch.tensor([num_neg / num_pos], dtype=torch.float32).to(device)

criterion = nn.BCEWithLogitsLoss(pos_weight=pos_weight)
optimizer = torch.optim.Adam(model.parameters(), lr=1e-3, weight_decay=1e-4)

print(f"[3/4] Entrenant xarxa neuronal a {device} ({len(train_loader)} batches/època)...")
epochs = 12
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
    print(f"Època {epoch+1:02d}/{epochs} | Loss: {train_loss/len(X_train):.4f} | Temps: {time.time() - t_ep:.1f}s")

# 4. AVALUACIÓ EN TEST
print("[4/4] Avaluant en test...")
model.eval()
all_probs, all_targets = [], []
with torch.no_grad():
    for batch_x, batch_y in test_loader:
        probs = torch.sigmoid(model(batch_x.to(device)))
        all_probs.extend(probs.cpu().numpy())
        all_targets.extend(batch_y.numpy())

all_probs = np.array(all_probs)
all_preds = (all_probs >= 0.5).astype(int)
all_targets = np.array(all_targets).astype(int)

acc = accuracy_score(all_targets, all_preds)
f1 = f1_score(all_targets, all_preds, zero_division=0)
auc = roc_auc_score(all_targets, all_probs)

print("\n--- RESULTATS EN TEST ---")
print(f"Accuracy: {acc*100:.2f}% | F1-Score: {f1:.4f} | ROC-AUC: {auc:.4f}\n")
print(classification_report(all_targets, all_preds, target_names=['NO (Inactive)', 'YES (Expressed)'], zero_division=0))

# Crear carpeta 'runs' si no existeix
os.makedirs("runs", exist_ok=True)

model_path = f"runs/catchgene_classifier_{QUERY_ID}.pth"
prep_path = f"runs/catchgene_preprocessor_{QUERY_ID}.joblib"
plot_path = f"runs/resultats_catchgene_nn_{QUERY_ID}.png"
report_path = f"runs/report_catchgene_{QUERY_ID}.md"

torch.save(model.state_dict(), model_path)
joblib.dump(preprocessor, prep_path)

#to plot AUC and matrices

fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(12, 5), dpi=300)
fpr, tpr, _ = roc_curve(all_targets, all_probs)
diagonal = np.linspace(0.0, 1.0, 100)
ax1.plot(fpr, tpr, color="#2563eb", lw=2.5, label=f"CatchGeneNet (AUC = {auc:.4f})")
ax1.plot(diagonal, diagonal, color="#94a3b8", lw=1.5, linestyle="--", label="Random Classifier (AUC = 0.5000)")
ax1.set_xlim([0.0, 1.0])
ax1.set_ylim([0.0, 1.05])
ax1.set_xlabel("False Positive Rate (1 - Specificity)", fontsize=10)
ax1.set_ylabel("True Positive Rate (Sensitivity)", fontsize=10)
ax1.set_title("ROC Curve - Gene Expression Prediction", fontsize=12, fontweight="bold")
ax1.legend(loc="lower right", frameon=True)
ax1.grid(alpha=0.3)

cm = confusion_matrix(all_targets, all_preds, normalize="true")
disp = ConfusionMatrixDisplay(confusion_matrix=cm, display_labels=["NO (Inactive)", "YES (Expressed)"])
disp.plot(ax=ax2, cmap="Blues", values_format=".1%", colorbar=False)
ax2.set_title("Normalized Confusion Matrix (Test Set)", fontsize=12, fontweight="bold")
ax2.set_xlabel("Predicted Label", fontsize=10)
ax2.set_ylabel("True Label (DB Trigger)", fontsize=10)

plt.tight_layout()
plt.savefig(plot_path, bbox_inches="tight")
print(f"Artefactes guardats sense sobreescriure a la carpeta 'runs/' amb marca de temps: {QUERY_ID}")

# 6. GENERAR REPORT AUTOMÀTIC AMB LA QUERY I EXPLICACIÓ DE L'EXECUCIÓ

# Detectem el tipus de cada columna per explicar-ho al report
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
* **Accuracy:** `{acc*100:.2f}%`
* **F1-Score:** `{f1:.4f}`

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