import os
from operator import itemgetter
import joblib
import numpy as np
import matplotlib.pyplot as plt
from sklearn.model_selection import GroupShuffleSplit
from sklearn.metrics import roc_auc_score
import torch

from config_nn import CatchGeneClassifier, carregar_dades_i_preprocessor, QUERY_ID

model_path = f"runs/catchgene_classifier_{QUERY_ID}.pth"
prep_path = f"runs/catchgene_preprocessor_{QUERY_ID}.joblib"
report_path = f"runs/report_catchgene_{QUERY_ID}.md"
interp_plot_path = f"runs/nn_interpretability_{QUERY_ID}.png"
if not os.path.exists(model_path):
    raise FileNotFoundError(f"Encara no has entrenat cap model per a la query actual ({QUERY_ID}). Executa primer 'python NNbin.py'.")

print(f"[1/4] Carregant últim model entrenat ({QUERY_ID})...")
preprocessor = joblib.load(prep_path)
feature_names = preprocessor.get_feature_names_out()

device = torch.device('cuda' if torch.cuda.is_available() else 'cpu')
model = CatchGeneClassifier(len(feature_names)).to(device)
model.load_state_dict(torch.load(model_path, map_location=device))
model.eval()

print("[2/4] Carregant exactament el mateix conjunt de test...")
df, y, _, feature_cols = carregar_dades_i_preprocessor(max_files=200000)
gss = GroupShuffleSplit(n_splits=1, test_size=0.2, random_state=42)
_, test_idx = next(gss.split(df, y, groups=df['pk_id_gene']))

df_test = df.iloc[test_idx].copy().reset_index(drop=True)
y_test = y[test_idx]
X_test_mat = preprocessor.transform(df_test).toarray().astype(np.float32)

def predict_probs(X_mat):
    probs = []
    with torch.no_grad():
        for start in range(0, len(X_mat), 2048):
            bx = torch.tensor(X_mat[start:start+2048]).to(device)
            probs.extend(torch.sigmoid(model(bx)).cpu().numpy())
    return np.array(probs)

print("[3/4] Calculant Permutation Importance i rendiment per subgrups...")
test_probs = predict_probs(X_test_mat)
base_auc = roc_auc_score(y_test, test_probs)
rng = np.random.default_rng(42)
importances = []

for col in feature_cols:
    df_perm = df_test.copy()
    df_perm[col] = rng.permutation(df_perm[col].values)
    X_perm = preprocessor.transform(df_perm).toarray().astype(np.float32)
    drop = base_auc - roc_auc_score(y_test, predict_probs(X_perm))
    importances.append((col, float(drop)))

importances.sort(key=itemgetter(1), reverse=True)

print(f"\nROC-AUC Base en Test: {base_auc:.4f}")
for col, drop in importances:
    print(f"  - {col:<22} | Caiguda AUC: -{drop:.4f}")

print("[4/4] Calculant gradients amb signe (Activadors vs Silenciadors) i generant gràfiques...")
sample_size = min(15000, len(X_test_mat))
idx_sample = rng.choice(len(X_test_mat), size=sample_size, replace=False)
X_grad_t = torch.tensor(X_test_mat[idx_sample], device=device, requires_grad=True)

logits = model(X_grad_t)
logits.sum().backward()

signed_contrib = (X_grad_t.grad * X_grad_t).detach().cpu().numpy().mean(axis=0)

txt_indices = [i for i, name in enumerate(feature_names) if name.startswith("txt_")]
txt_signed = [(feature_names[i].split("__", 1)[-1], float(signed_contrib[i])) for i in txt_indices]
txt_signed.sort(key=itemgetter(1), reverse=True)

top_activators = txt_signed[:10]
top_repressors = txt_signed[-10:][::-1]

subgroup_col = "species" if "species" in df_test.columns and df_test["species"].nunique() > 1 else (
    "tissue" if "tissue" in df_test.columns else None
)
subgroup_aucs = []
if subgroup_col:
    for val, grp in df_test.groupby(subgroup_col):
        grp_y = y_test[grp.index]
        if len(grp) >= 100 and len(np.unique(grp_y)) == 2:
            sub_auc = roc_auc_score(grp_y, test_probs[grp.index])
            subgroup_aucs.append((f"{str(val)[:22]} (n={len(grp):,})", float(sub_auc)))
    subgroup_aucs.sort(key=itemgetter(1), reverse=True)

fig, axes = plt.subplots(2, 2, figsize=(15, 11), dpi=300)

perm_sorted = importances[::-1]
vars_labels, vars_drops = zip(*perm_sorted)
colors_1 = ["#94a3b8" if v < 0.015 else "#3b82f6" if v < 0.045 else "#1d4ed8" for v in vars_drops]
bars1 = axes[0, 0].barh(vars_labels, vars_drops, color=colors_1, height=0.65)
axes[0, 0].set_xlabel("ROC-AUC Drop when Permuted (Impact)", fontsize=9.5, fontweight="bold")
axes[0, 0].set_title("A. Global Feature Importance (Test Set)", fontsize=11, fontweight="bold")
axes[0, 0].set_xlim(0, max(vars_drops) * 1.25)
axes[0, 0].grid(axis="x", linestyle="--", alpha=0.4)
axes[0, 0].spines["top"].set_visible(False)
axes[0, 0].spines["right"].set_visible(False)
for bar in bars1:
    w = bar.get_width()
    axes[0, 0].text(w + 0.001, bar.get_y() + bar.get_height()/2, f"-{w:.4f}", va="center", fontsize=8, fontweight="bold")

if subgroup_aucs:
    display_sub = subgroup_aucs if len(subgroup_aucs) <= 15 else subgroup_aucs[:8] + subgroup_aucs[-7:]
    sub_labels, sub_scores = zip(*display_sub[::-1])
    sub_colors = ["#ef4444" if s < 0.65 else "#f59e0b" if s < 0.75 else "#10b981" for s in sub_scores]
    bars_sub = axes[0, 1].barh(sub_labels, sub_scores, color=sub_colors, height=0.65)
    axes[0, 1].axvline(base_auc, color="#1e293b", linestyle="--", lw=1.2, label=f"Global AUC ({base_auc:.3f})")
    axes[0, 1].set_xlim(0.45, 1.0)
    axes[0, 1].set_xlabel("ROC-AUC Score", fontsize=9.5, fontweight="bold")
    axes[0, 1].set_title(f"B. Error Analysis by {subgroup_col.capitalize()}", fontsize=11, fontweight="bold")
    axes[0, 1].legend(loc="lower right", fontsize=8.5)
    axes[0, 1].grid(axis="x", linestyle="--", alpha=0.4)
    axes[0, 1].spines["top"].set_visible(False)
    axes[0, 1].spines["right"].set_visible(False)
    for bar in bars_sub:
        w = bar.get_width()
        axes[0, 1].text(w + 0.008, bar.get_y() + bar.get_height()/2, f"{w:.3f}", va="center", fontsize=8)
else:
    axes[0, 1].text(0.5, 0.5, "No subgroup column available", ha="center", va="center")

act_labels, act_scores = zip(*top_activators[::-1])
bars_act = axes[1, 0].barh(act_labels, act_scores, color="#0d9488", alpha=0.9, height=0.65)
axes[1, 0].set_xlabel("Mean Input × Gradient (Positive Push)", fontsize=9.5, fontweight="bold")
axes[1, 0].set_title("C. Top 10 Expression Activators (Push -> YES)", fontsize=11, fontweight="bold")
axes[1, 0].set_xlim(0, max(act_scores) * 1.25)
axes[1, 0].grid(axis="x", linestyle="--", alpha=0.4)
axes[1, 0].spines["top"].set_visible(False)
axes[1, 0].spines["right"].set_visible(False)
for bar in bars_act:
    w = bar.get_width()
    axes[1, 0].text(w + max(act_scores)*0.02, bar.get_y() + bar.get_height()/2, f"+{w:.5f}", va="center", fontsize=8)

rep_labels, rep_scores = zip(*top_repressors[::-1])
rep_abs = [abs(s) for s in rep_scores]
bars_rep = axes[1, 1].barh(rep_labels, rep_abs, color="#e11d48", alpha=0.85, height=0.65)
axes[1, 1].set_xlabel("Mean |Input × Gradient| (Negative Push)", fontsize=9.5, fontweight="bold")
axes[1, 1].set_title("D. Top 10 Expression Silencers (Push -> NO)", fontsize=11, fontweight="bold")
axes[1, 1].set_xlim(0, max(rep_abs) * 1.25)
axes[1, 1].grid(axis="x", linestyle="--", alpha=0.4)
axes[1, 1].spines["top"].set_visible(False)
axes[1, 1].spines["right"].set_visible(False)
for bar, orig_s in zip(bars_rep, rep_scores):
    w = bar.get_width()
    axes[1, 1].text(w + max(rep_abs)*0.02, bar.get_y() + bar.get_height()/2, f"{orig_s:.5f}", va="center", fontsize=8)

plt.tight_layout(pad=2.2)
plt.savefig(interp_plot_path, bbox_inches="tight")
print(f"\nGràfica exportada a '{interp_plot_path}'!")

taula_perm_md = "| Posició | Variable | Caiguda de ROC-AUC | AUC sense variable |\n| :---: | :--- | :---: | :---: |\n"
for idx, (col, drop) in enumerate(importances, start=1):
    taula_perm_md += f"| {idx} | `{col}` | **-{drop:.4f}** | {base_auc - drop:.4f} |\n"

taula_act_md = "| Rànquing | Terme Activador (`YES`) | Contribució Net (`Input×Grad`) | Terme Silenciador (`NO`) | Contribució Net (`Input×Grad`) |\n| :---: | :--- | :---: | :--- | :---: |\n"
for idx in range(10):
    act_w, act_v = top_activators[idx]
    rep_w, rep_v = top_repressors[idx]
    taula_act_md += f"| {idx+1} | `{act_w}` | `+{act_v:.5f}` | `{rep_w}` | `{rep_v:.5f}` |\n"

top_vars_noms = ", ".join(f"`{col}`" for col, _ in importances[:3])

seccio_conclusions = f"""
---

## 7. Anàlisi d'Interpretabilitat i Conclusions (`interpret_NN.py`)

### Rànquing d'Importància de Variables (*Permutation Importance*)
En permutar aleatòriament cada columna sobre el conjunt de test (`ROC-AUC Base = {base_auc:.4f}`), observem quin pes real té cada dada en la predicció:

{taula_perm_md}
### Direcció de l'Efecte: Top 10 Activadors vs. Silenciadors (*Input × Gradient*)
A diferència dels pesos absoluts de la primera capa, el producte `Input × Gradient` avalua com cada terme empeny la predicció final de tota la xarxa cap a l'activació (`+`) o el silenciament (`-`):

{taula_act_md}
### Conclusions Biològiques i Tècniques de l'Experiment
1. **Variables més influents:** Les tres variables amb més impacte en la capacitat discriminativa de la xarxa són {top_vars_noms}.
2. **Polaritat funcional:** La xarxa distingeix patrons moleculars que promouen l'expressió constitutiva d'aquells associats a gens reprimits o altament específics de teixit.
3. **Gràfica associada:** `nn_interpretability_{QUERY_ID}.png`
"""

text_actual = ""
if os.path.exists(report_path):
    with open(report_path, "r", encoding="utf-8") as f:
        text_actual = f.read()

if "---\n\n## 7. Anàlisi d'Interpretabilitat" in text_actual:
    text_actual = text_actual.split("---\n\n## 7. Anàlisi d'Interpretabilitat")[0]

with open(report_path, "w", encoding="utf-8") as f:
    f.write(text_actual + seccio_conclusions)

print(f"Conclusions actualitzades netament al final de '{report_path}'!")
