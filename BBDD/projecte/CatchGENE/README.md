# CatchGENE — Sistema de Gestió de Bases de Dades Genòmiques i Epigenòmiques

**Autor:** Joan Pau Cebrià i Costa  
**Repositori:** [JPCC0033/BBDD](https://github.com)

**CatchGENE** és una base de dades relacional dissenyada en **MySQL** per emmagatzemar, integrar i consultar dades experimentals de transcriptòmica (`RNA-seq`) i epigenètica (`ChIP-seq` d'histones i factors de transcripció, i accessibilitat a l'ADN com `ATAC-seq`/`DNase-seq`), vinculades a gens, anotacions funcionals (*Gene Ontology*), espècies animals (*Metazoa*), teixits anatòmics i assemblatges genòmics.

---

## Estructura del Projecte

### 1. Nucli de la Base de Dades (Scripts SQL)
* **`catchGENE.sql`**: Script DDL complet amb la creació de l'esquema normalitzat (24 taules), restriccions d'integritat (`PRIMARY KEY`, `FOREIGN KEY`, `UNIQUE`, `NOT NULL`, `CHECK`), camps calculats (`gene_length`) i *triggers* de negoci.
* **`inserts_catchgene.sql`**: Joc de dades inicial autocontingut amb un mínim de **15 registres per taula principal**, respectant les jerarquies d'especialització disjuntes (`experiments` i `users`) i activant l'avaluació automàtica de l'expressió gènica.
* **`consultes_catchgene.sql`**: Bateria de **15 consultes SQL** (selecció simple, múltiples `JOIN`, subconsultes/CTEs amb `WITH`, més de 10 funcions natives de MySQL i *Window Functions*) i **3 vistes de documentació** (`info_tablas`, `registros_tablas` i `estructura_bbdd`).
* **Documentació conceptual i lògica (`.docx` / Diagrama E-R):** Especificació de requisits, regles de negoci, Diagrama Entitat-Relació i Model Relacional en 3FN.

### 2. Extensions Avançades (`autom/`)
* **Pipeline ETL Automatitzat (`autom/`):** Scripts en Python per poblar la base de dades a gran escala (>1,4M de registres) integrant APIs oficials d'**EMBL-EBI Expression Atlas**, **ENCODE**, **UniProt** i **Ensembl**.
* **Predicció d'Expressió Gènica amb Deep Learning (`autom/NN/`):** Xarxa neuronal en **PyTorch** (`CatchGeneNet`) connectada directament a MySQL per predir l'estat transcripcional de gens desconeguts (`ROC-AUC = 0.7755`, `PR-AUC = 0.8197`).

---

## Regles de Negoci i Automatització Interna (*Triggers*)

1. **Avaluació Automàtica d'Expressió (`trg_threshold_signal_type`):** En inserir un valor numèric a `expression`, el sistema assigna automàticament `gene_expressed` (`'YES'` o `'NO'`) segons el llindar propi de la tècnica de l'experiment:
   * Transcripció (`exp_tr`): `>= 5.00`
   * Accessibilitat a l'ADN (`exp_da`): `>= 2.00`
   * Factors de transcripció (`exp_tf`) i Marques d'histona (`exp_hm`): `>= 1.00`
2. **Control de Dates de Seqüenciació (`check_sequencing_date`):** Bloqueja la inserció d'experiments amb `date_sequencing` posterior a la data actual.
3. **Límit Diari de Consultes (`check_max_queries_per_day`):** Controla que els usuaris lectors (`users_readers`) no superin el seu límit màxim de consultes diàries (`max_QxD`).
4. **Càlcul Genòmic Automàtic:** La longitud de cada gen en un *assembly* (`gene_length`) es calcula dinàmicament a partir de les coordenades `TSS` i `TES` (`ABS(TES - TSS)`).

---

### Funcions Definides per l'Usuari (UDFs)
1. **`fn_log2_fold_change_exp(gen, id_exp_tractament, id_exp_control)`**: Calcula l'expressió diferencial ($\log_2\text{Fold Change}$) d'un gen entre dos experiments comparables aplicant un *pseudocount* de `0.01` per evitar divisions per zero.
2. **`fn_classificar_expressio_gen(valor, tipus_experiment)`**: Categoritza qualitativament la intensitat del senyal en 4 nivells (*Sense senyal*, *Senyal baixa*, *Senyal moderada* i *Senyal alta*) adaptant-se dinàmicament al llindar base de cada tècnica (`TR`, `DA`, `TF`, `HM`).

### Procediments Emmagatzemats (Stored Procedures)
1. **`sp_registrar_i_executar_consulta(username, topic, query_text)`**: Encapsula l'accés dels usuaris lectors (`users_readers`). Resol l'ID intern a partir del `username`, bloqueja sentències que no siguin `SELECT`, dedueix el `target_topic`, autogenera el següent `query_number` (entitat feble), activa el control diari (`max_QxD`) i executa la consulta amb SQL dinàmic.
2. **`sp_comparar_experiments_fc(id_exp_tractament, id_exp_control)`**: Genera una taula comparativa completa de tots els gens compartits entre dos experiments, invocant la funció `fn_log2_fold_change_exp` i classificant biològicament cada gen com a *Sobreexpressat (Up-regulated)*, *Inhibit (Down-regulated)* o *Sense canvi significatiu*.

### Esdeveniments Programats (Events)
* **`evt_neteja_queries_antigues`**: Tasca de manteniment automàtica que s'executa mensualment (`EVERY 1 MONTH`) i elimina de la taula `queries` els registres d'auditoria amb més d'un any d'antiguitat (`INTERVAL 1 YEAR`) per optimitzar l'emmagatzematge i el rendiment.

---

## Guia d'Execució Ràpida (Versió Autocontinguda)

Per desplegar i verificar la base de dades des de zero en **MySQL 8.0+**:

1. **Crear l'estructura i els *triggers*:**
   ```sql
   SOURCE catchGENE.sql;
   ```
2. **Carregar els registres inicials:**
   ```sql
   SOURCE inserts_catchgene.sql;
   ```
3. **Crear les vistes de documentació i executar les consultes d'auditoria:**
   ```sql
   SOURCE consultes_catchgene.sql;
   ```
4. **Verificar el recompte de registres per taula:**
   ```sql
   SELECT * FROM registros_tablas;
   ```
