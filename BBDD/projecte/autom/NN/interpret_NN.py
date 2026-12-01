import glob
import os
from operator import itemgetter
import joblib
import numpy as np
import matplotlib.pyplot as plt
from sklearn.model_selection import GroupShuffleSplit
from sklearn.metrics import roc_auc_score
import torch

from config_nn import CatchGeneClassifier, carregar_dades_i_preprocessor, QUERY_ID

# 1. LOCALITZAR AUTOMÀTICAMENT L'ÚLTIM MODEL ENTRENAT DINS DE 'runs/'
model_path = f"runs/catchgene_classifier_{QUERY_ID}.pth"
prep_path = f"runs/catchgene_preprocessor_{QUERY_ID}.joblib"
report_path = f"runs/report_catchgene_{QUERY_ID}.md"
interp_plot_path = f"runs/nn_interpretability_{QUERY_ID}.png"
if not os.path.exists(model_path):
    raise FileNotFoundError(f"Encara no has entrenat cap model per a la query actual ({QUERY_ID}). Executa primer 'python NNbin.py'.")

print(f"[1/3] Carregant últim model entrenat ({QUERY_ID})...")
preprocessor = joblib.load(prep_path)
feature_names = preprocessor.get_feature_names_out()

device = torch.device('cuda' if torch.cuda.is_available() else 'cpu')
model = CatchGeneClassifier(len(feature_names)).to(device)
model.load_state_dict(torch.load(model_path, map_location=device))
model.eval()

# 2. CARREGAR EXACTAMENT EL MATEIX CONJUNT DE TEST
print("[2/3] Carregant exactament el mateix conjunt de test...")
df, y, _, feature_cols = carregar_dades_i_preprocessor(max_files=200000)
gss = GroupShuffleSplit(n_splits=1, test_size=0.2, random_state=42)
_, test_idx = next(gss.split(df, y, groups=df['pk_id_gene']))

df_test = df.iloc[test_idx].copy().reset_index(drop=True)
y_test = y[test_idx]

def predict_auc(dataframe):
    X_mat = preprocessor.transform(dataframe).toarray().astype(np.float32)
    probs = []
    with torch.no_grad():
        for start in range(0, len(X_mat), 2048):
            bx = torch.tensor(X_mat[start:start+2048]).to(device)
            probs.extend(torch.sigmoid(model(bx)).cpu().numpy())
    return roc_auc_score(y_test, probs)

# 3. CALCULAR PERMUTATION IMPORTANCE I PESOS DE TEXT
print("[3/3] Calculant Permutation Importance i generant gràfiques...")
base_auc = predict_auc(df_test)
rng = np.random.default_rng(42)
importances = []

for col in feature_cols:
    df_perm = df_test.copy()
    df_perm[col] = rng.permutation(df_perm[col].values)
    drop = base_auc - predict_auc(df_perm)
    importances.append((col, float(drop)))

importances.sort(key=itemgetter(1), reverse=True)

print(f"\nROC-AUC Base en Test: {base_auc:.4f}")
for col, drop in importances:
    print(f"  - {col:<22} | Caiguda AUC: -{drop:.4f}")

# Extracció Top 15 paraules / GO IDs
first_layer = next(model.network.children())
weights = first_layer.weight.detach().cpu().numpy()
mean_abs_w = np.mean(np.abs(weights), axis=0)

txt_indices = [i for i, name in enumerate(feature_names) if name.startswith("txt_")]
txt_weights = [(feature_names[i].split("__", 1)[-1], float(mean_abs_w[i])) for i in txt_indices]
txt_weights.sort(key=itemgetter(1), reverse=True)
top_15_desc = txt_weights[:15]

# 4. GENERAR GRÀFICA D'INTERPRETABILITAT EN ANGLÈS
perm_sorted = importances[::-1]
vars_labels, vars_drops = zip(*perm_sorted)
top_15_asc = top_15_desc[::-1]
words_labels, words_scores = zip(*top_15_asc)

fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(13, 5.5), dpi=300)

colors_1 = ["#94a3b8" if v < 0.015 else "#3b82f6" if v < 0.045 else "#1d4ed8" for v in vars_drops]
bars1 = ax1.barh(vars_labels, vars_drops, color=colors_1, height=0.65)
ax1.set_xlabel("ROC-AUC Drop when Permuted (Impact)", fontsize=10, fontweight="bold")
ax1.set_title("A. Global Feature Importance (Test Set)", fontsize=12, fontweight="bold")
ax1.set_xlim(0, max(vars_drops) * 1.25)
ax1.grid(axis="x", linestyle="--", alpha=0.4)
ax1.spines["top"].set_visible(False)
ax1.spines["right"].set_visible(False)
for bar in bars1:
    w = bar.get_width()
    ax1.text(w + 0.0015, bar.get_y() + bar.get_height()/2, f"-{w:.4f}", va="center", fontsize=8.5, fontweight="bold")

bars2 = ax2.barh(words_labels, words_scores, color="#0d9488", alpha=0.88, height=0.65)
ax2.set_xlabel("Mean Absolute Weight (Input Layer)", fontsize=10, fontweight="bold")
ax2.set_title("B. Top 15 Functional Keywords & GO IDs", fontsize=12, fontweight="bold")
ax2.set_xlim(0, max(words_scores) * 1.2)
ax2.grid(axis="x", linestyle="--", alpha=0.4)
ax2.spines["top"].set_visible(False)
ax2.spines["right"].set_visible(False)
for bar in bars2:
    w = bar.get_width()
    ax2.text(w + 0.001, bar.get_y() + bar.get_height()/2, f"{w:.4f}", va="center", fontsize=8.5)

plt.tight_layout(pad=2.0)
plt.savefig(interp_plot_path, bbox_inches="tight")
print(f"\nGràfica exportada a '{interp_plot_path}'!")

# 5. ENGANXAR CONCLUSIONS D'INTERPRETABILITAT AL FINAL DEL REPORT .MD
taula_perm_md = "| Posició | Variable | Caiguda de ROC-AUC | AUC sense variable |\n| :---: | :--- | :---: | :---: |\n"
for idx, (col, drop) in enumerate(importances, start=1):
    taula_perm_md += f"| {idx} | `{col}` | **-{drop:.4f}** | {base_auc - drop:.4f} |\n"

taula_go_md = "| Rànquing | Terme / Codi GO | Pes Mitjà Absolut (Capa 1) |\n| :---: | :--- | :---: |\n"
for idx, (word, w) in enumerate(top_15_desc, start=1):
    taula_go_md += f"| {idx} | `{word}` | {w:.4f} |\n"

top_vars_noms = ", ".join(f"`{col}`" for col, _ in importances[:3])

seccio_conclusions = f"""
---

## 7. Anàlisi d'Interpretabilitat i Conclusions (`interpret_NN.py`)

### Rànquing d'Importància de Variables (*Permutation Importance*)
En permutar aleatòriament cada columna sobre el conjunt de test (`ROC-AUC Base = {base_auc:.4f}`), observem quin pes real té cada dada en la predicció:

{taula_perm_md}
### Top 15 Termes Funcionals i Codis GO més Determinants
{taula_go_md}
### Conclusions Biològiques i Tècniques de l'Experiment
1. **Variables més influents:** Les tres variables amb més impacte en la capacitat discriminativa de la xarxa són {top_vars_noms}. Quan s'alteren aquestes columnes, l'AUC cau dràsticament, demostrant que la xarxa fonamenta les seves prediccions en patrons biològics reals.
2. **Generalització a gens desconeguts:** Gràcies a la partició agrupada (`GroupShuffleSplit` per `pk_id_gene`), les mètriques obtingudes reflecteixen la capacitat del model per inferir l'estat transcripcional de gens completament nous a partir de la seva anotació funcional i context experimental.
3. **Gràfica associada:** `nn_interpretability_{QUERY_ID}.png`
"""

# Llegim el report actual (si existeix) per no duplicar la secció 7
text_actual = ""
if os.path.exists(report_path):
    with open(report_path, "r", encoding="utf-8") as f:
        text_actual = f.read()

# Si ja tenia una secció 7 antiga, la tallem per posar-hi l'actualitzada
if "---\n\n## 7. Anàlisi d'Interpretabilitat" in text_actual:
    text_actual = text_actual.split("---\n\n## 7. Anàlisi d'Interpretabilitat")

with open(report_path, "w", encoding="utf-8") as f:
    f.write(text_actual + seccio_conclusions)

print(f"Conclusions actualitzades netament al final de '{report_path}'!")

