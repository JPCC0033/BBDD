# CatchGENE — Sistema de Gestió de Bases de Dades Genòmiques i Epigenòmiques

**Autor:** Joan Pau Cebrià i Costa  
**Repositori:** [JPCC0033/BBDD/projecte/CatchGENE](https://github.com/JPCC0033/BBDD/tree/main/BBDD/projecte/CatchGENE/)

**CatchGENE** és una base de dades relacional dissenyada en **MySQL** per emmagatzemar, integrar i consultar dades experimentals de transcriptòmica (`RNA-seq`) i epigenètica (`ChIP-seq` d'histones i factors de transcripció, i accessibilitat a l'ADN com `ATAC-seq`/`DNase-seq`), vinculades a gens, anotacions funcionals (*Gene Ontology*), espècies animals (*Metazoa*), teixits anatòmics i assemblatges genòmics.

---

## Estructura del Projecte

### 1. Nucli de la Base de Dades (Scripts SQL)
* **`catchGENE.sql`**: Script DDL complet amb la creació de l'esquema normalitzat (**25 taules**, incloent-hi les entitats febles `queries` i `audit_log`), restriccions d'integritat (`PRIMARY KEY`, `FOREIGN KEY`, `UNIQUE`, `NOT NULL`, `CHECK`), camps calculats (`gene_length`), funcions, procediments científics i *triggers* de negoci.
* **`usuaris_catchGENE.sql`**: Script de seguretat, control d'accés i traçabilitat. Defineix els rols de MySQL (`rol_catchgene_reader` i `rol_catchgene_creator`), l'alta i sincronització d'usuaris, el control de propietat sobre experiments i els *triggers* d'auditoria sobre les taules científiques.
* **`inserts_catchgene.sql`**: Joc de dades inicial autocontingut amb un mínim de **15 registres per taula principal**, respectant les jerarquies d'especialització (`experiments` i `users`), activant l'avaluació automàtica de l'expressió gènica i sincronitzant els comptes d'usuari al servidor MySQL.
* **`consultes_catchgene.sql`**: Bateria de **15 consultes SQL** (selecció simple, múltiples `JOIN`, subconsultes/CTEs amb `WITH`, més de 10 funcions natives de MySQL i *Window Functions*) i **3 vistes de documentació** (`info_tablas`, `registros_tablas` i `estructura_bbdd`).
* **Documentació conceptual i lògica (`.docx` / Diagrama E-R):** Especificació de requisits, regles de negoci, Diagrama Entitat-Relació i Model Relacional en 3FN.

### 2. Extensions Avançades (`autom/`)
* **Pipeline ETL Automatitzat (`autom/`):** Scripts en Python per poblar la base de dades a gran escala (>1,4M de registres) integrant APIs oficials d'**EMBL-EBI Expression Atlas**, **ENCODE**, **UniProt** i **Ensembl**.
* **Predicció d'Expressió Gènica amb Deep Learning (`autom/NN/`):** Xarxa neuronal en **PyTorch** (`CatchGeneNet`) connectada directament a MySQL per predir l'estat transcripcional de gens desconeguts (`ROC-AUC = 0.7755`, `PR-AUC = 0.8197`).

---

## Regles de Negoci, Seguretat i Automatització (*Triggers*)

1. **Avaluació Automàtica d'Expressió (`trg_threshold_signal_type`):** En inserir un valor numèric a `expression`, el sistema assigna automàticament `gene_expressed` (`'YES'` o `'NO'`) segons el llindar propi de la tècnica de l'experiment:
   * Transcripció (`exp_tr`): `>= 5.00`
   * Accessibilitat a l'ADN (`exp_da`): `>= 2.00`
   * Factors de transcripció (`exp_tf`) i Marques d'histona (`exp_hm`): `>= 1.00`
2. **Control de Dates de Seqüenciació (`check_sequencing_date`):** Bloqueja la inserció d'experiments amb `date_sequencing` posterior a la data actual.
3. **Límit Diari de Consultes (`check_max_queries_per_day`):** Controla que els usuaris lectors (`users_readers`) no superin el seu límit màxim de consultes diàries (`max_QxD`).
4. **Càlcul Genòmic Automàtic:** La longitud de cada gen en un *assembly* (`gene_length`) es calcula dinàmicament a partir de les coordenades `TSS` i `TES` (`ABS(TES - TSS)`).
5. **Control de Propietat d'Experiments (`BEFORE INSERT/UPDATE/DELETE`):** Impedeix que un investigador creador (`users_creators`) pugui crear experiments suplantant un altre company o modificar/eliminar experiments i valors d'expressió aliens.
6. **Auditoria Automàtica (`AFTER INSERT/UPDATE/DELETE` -> `audit_log`):** Totes les operacions d'escriptura sobre les 18 taules científiques queden registrades automàticament a l'entitat feble `audit_log` (vinculada a `users_creators` amb `ON DELETE CASCADE`), desant l'autor, la taula modificada, l'operació, l'ID afectat i la marca de temps.

---

## Rols, Funcions, Procediments i Esdeveniments

### Rols de Seguretat
* **`rol_catchgene_reader`**: Només permet lectura (`SELECT`) sobre les taules i execució de les funcions i procediments de consulta.
* **`rol_catchgene_creator`**: Hereta tots els permisos del lector i afegeix drets d'escriptura (`INSERT`, `UPDATE`, `DELETE`) únicament sobre les taules científiques, bloquejant l'accés directe a les taules d'administració i auditoria (`users`, `laboratories`, `queries`, `audit_log`).

### Funcions Definides per l'Usuari (UDFs)
1. **`fn_log2_fold_change_exp(gen, id_exp_tractament, id_exp_control)`**: Calcula l'expressió diferencial ($\log_2\text{Fold Change}$) d'un gen entre dos experiments comparables aplicant un *pseudocount* de `0.01` per evitar divisions per zero, i llança un avís descriptiu si falta algun valor.
2. **`fn_classificar_expressio_gen(valor, tipus_experiment)`**: Categoritza qualitativament la intensitat del senyal en 4 nivells (*Sense senyal*, *Senyal baixa*, *Senyal moderada* i *Senyal alta*) adaptant-se dinàmicament al llindar base de cada tècnica (`TR`, `DA`, `TF`, `HM`).

### Procediments Emmagatzemats (Stored Procedures)
1. **`sp_registrar_i_executar_consulta(username, topic, query_text)`**: Encapsula l'accés dels usuaris lectors (`users_readers`) amb `SQL SECURITY DEFINER`. Valida que la sentència sigui estrictament de lectura (`SELECT`), dedueix el `target_topic`, autogenera el següent `query_number` (entitat feble), activa el control diari (`max_QxD`) i executa la consulta dinàmicament.
2. **`sp_comparar_experiments_fc(id_exp_tractament, id_exp_control)`**: Genera una taula comparativa completa de tots els gens compartits entre dos experiments, invocant `fn_log2_fold_change_exp` i classificant biològicament cada gen com a *Sobreexpressat (Up-regulated)*, *Inhibit (Down-regulated)* o *Sense canvi significatiu*.
3. **`sp_assignar_permisos_creador()`**: Assigna dinàmicament mitjançant un cursor els permisos d'escriptura al `rol_catchgene_creator` excloent les taules del sistema.
4. **`sp_crear_usuari_catchgene(username, password, email, id_lab, tipus, extra)`**: Dona d'alta un nou investigador a les taules lògiques (`users` + `users_creators`/`users_readers`) i crea simultàniament el seu compte real al servidor MySQL amb el rol activat per defecte.
5. **`sp_sincronitzar_usuaris_mysql(password_defecte)`**: Sincronitza en bloc mitjançant un cursor tots els usuaris registrats a les taules inicials cap al servidor MySQL assignant-los el rol corresponent.
6. **`sp_registrar_auditoria(taula, accio, id_reg, detalls)`**: Procediment intern (`SQL SECURITY DEFINER`) invocat pels *triggers* d'auditoria per calcular el següent `log_number` del creador i registrar el canvi a `audit_log`.

### Esdeveniments Programats (Events)
* **`evt_neteja_queries_antigues`**: Tasca de manteniment automàtica que s'executa mensualment (`EVERY 1 MONTH`) i elimina de la taula `queries` els registres d'auditoria amb més d'un any d'antiguitat (`INTERVAL 1 YEAR`) per optimitzar l'emmagatzematge i el rendiment.

---

## Guia d'Execució Ràpida (Versió Autocontinguda)

Per desplegar i verificar la base de dades des de zero en **MySQL 8.0+**, respecteu estrictament aquest ordre:

1. **Crear l'estructura de les 25 taules, funcions i *triggers* de negoci:**
   ```sql
   SOURCE catchGENE.sql;
   ```
2. **Configurar els rols de seguretat, procediments d'usuaris i *triggers* d'auditoria:**
   ```sql
   SOURCE usuaris_catchGENE.sql;
   ```
3. **Carregar els registres inicials i sincronitzar els comptes al servidor MySQL:**
   ```sql
   SOURCE inserts_catchgene.sql;
   ```
4. **Crear les vistes de documentació i executar les consultes d'auditoria:**
   ```sql
   SOURCE consultes_catchgene.sql;
   ```
5. **Verificar el recompte de registres per taula:**
   ```sql
   SELECT * FROM registros_tablas;
   ```
