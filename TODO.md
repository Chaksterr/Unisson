# TODO : Unisson

> On avance **une étape à la fois** : comprendre l'étape, la faire, vérifier, puis passer à la suivante.
> Le détail de chaque étape (commandes et code) est dans [docs/2-realiser/](docs/2-realiser/README.md) (un fichier par jour).
>
> Légende : `[ ]` à faire · `[~]` en cours · `[x]` fait

🎯 **Objectif :** projet terminé en **5 jours**, pour 15 $ maximum (sur le crédit Azure for Students).

## 🌙 Routine de fin de journée : « É-V-R-S-N » (Éteins la Vieille Radio, Sauvegarde tes Notes)

| # | Étape | Commande / action |
|---|---|---|
| **É** | **Éteindre** la machine | Databricks → Compute → `cl-unisson` → **Terminate** |
| **V** | **Vérifier** qu'elle est éteinte | `databricks clusters get 1203-210335-cz9vq0mb -p unisson \| grep '"state"'` → `TERMINATED` |
| **R** | **Rapatrier** les notebooks modifiés dans Databricks | `databricks workspace export-dir /Users/<ton-email>/unisson notebooks --overwrite -p unisson` |
| **S** | **Sauvegarder** sur GitHub | `git add .` → `git status` → `git commit -m "type: résumé"` → `git push` |
| **N** | **Noter** où je m'arrête | Une ligne dans le **Journal** en bas de ce fichier |

❌ **Jamais `terraform destroy` le soir** : uniquement à la toute fin du projet (sinon toutes les données sont perdues).

**Le matin :** lire le Journal → Databricks → Compute → `cl-unisson` → **Start** (3 à 5 min).

---

## Jour 0 : prérequis
- [ ] Lire `docs/1-comprendre/01-le-projet.md` et `docs/1-comprendre/02-architecture.md`
- [x] Installer Azure CLI, Terraform (ou OpenTofu) et Databricks CLI
- [x] Activer **Azure for Students** avec l'e-mail d'école (100 $, sans carte) · région retenue : `francecentral` (toutes autorisées)
- [ ] Créer une clé API gratuite **Groq** (ou Gemini) · reporté au jour 5
- [ ] Créer le dépôt GitHub `unisson` · reporté

## Jour 1 : infrastructure + Bronze + Silver
- [x] **1.1** `az login`, noter le `subscription_id`, enregistrer `Microsoft.Databricks`
- [x] **1.2** Écrire `terraform/main.tf` : groupe de ressources, workspace **Premium** (Trial refusé), budget 15 $, cluster Single node avec arrêt après 20 min, **mon propre ADLS** + catalogue `unisson` (bronze, silver, gold, volume raw)
- [x] **1.3** `terraform init`, `plan`, `apply` (17 ressources). Vérifier le workspace et le cluster
- [x] **1.4** Notebook `ingestion/download_airbnb_sources` : fichiers Paris du 16/09/2026 dans le Volume + manifeste sha256
- [x] **1.5** Notebook `bronze/load_raw_files` : tout en texte, `_source_file`, `_source_sha256`, `_ingested_at`, `_batch_id`, `replaceWhere`
- [x] **1.6** Notebook `silver/clean_listings` : typage (`try_cast`), dédoublonnage, règles R1 à R5, **quarantaine**
- [x] **1.7** Contraintes CHECK + test d'INSERT refusé (dans `clean_listings`)
- [x] **1.8** Notebooks `silver/clean_reviews` (MERGE, **sans nom ni commentaire**) et `silver/clean_neighbourhoods`
- [x] **1.9** Noter dans le README : volumes, taux de rejet

## Jour 2 : modèle client (dbt → couche Gold)
- [x] **2.1** Installer `dbt-databricks` avec uv (Python 3.12)
- [x] **2.2** Connecter dbt au cluster (`profiles.yml`, jeton en variable d'environnement) → `dbt debug`
- [x] **2.3** Modèles `dim_host`, `dim_guest`, `dim_neighbourhood`, `fact_listing`, `fact_review` dans `unisson.gold`
- [x] **2.4** Tests `unique`, `not_null`, `relationships` → `dbt build` au vert
- [x] **2.5** `dbt docs generate` → capture du graphe de lignage
- [ ] **2.6** Routine É-V-R-S-N + commit `feat(gold): modèle client dbt`

## Jour 3 : résolution d'identité (règles + probabiliste)
- [x] **3.1** Notebook `identity/resolve_host_identity` : normaliser les noms + clé de blocage
- [x] **3.2** Règle exacte : même photo de profil (hors photos par défaut)
- [x] **3.3** Probabiliste : Jaro-Winkler ≥ 0,95 (+ dernier mot ≥ 0,90) + au moins 2 mots + nom rare + même arrondissement
- [x] **3.4** Regrouper les paires (composantes connexes) → `gold.host_identity_map` + `gold.identity_pairs` (avec la raison)
- [~] **3.5** Vérifier 20 paires à la main → noter dans le README « N comptes → M opérateurs, précision X/20 »
- [ ] **3.6** Routine É-V-R-S-N + commit `feat(identity): …`

## Jour 4 : segmentation
- [ ] **4.1** Notebook `segmentation/segment_hosts_kmeans` : variables par **hôte unifié**
- [ ] **4.2** KMeans k = 3, 4, 5 suivi dans **MLflow** (silhouette) → choisir k
- [ ] **4.3** Nommer et **expliquer** chaque segment → `gold.host_segments`
- [ ] **4.4** Notebook `segmentation/segment_guests_rfm` → `gold.guest_segments`
- [ ] **4.5** Tables `gold.host_360` et `gold.guest_360`
- [ ] **4.6** Routine É-V-R-S-N + commit `feat(segmentation): …`

## Jour 5 : assistant IA + CI + finitions
- [ ] **5.1** Clé Groq gratuite → secret Databricks `llm/groq_api_key` (CLI)
- [ ] **5.2** Notebook `assistant/ask_unisson` : schéma → LiteLLM → **garde-fou** → Spark → réponse + graphique
- [ ] **5.3** Tester 3 questions + 1 question piège refusée (capture d'écran)
- [ ] **5.4** Notebook `dashboard/unisson_dashboard` : part des pros par arrondissement, segments, avant/après identité
- [ ] **5.5** Workflow Databricks qui enchaîne tous les notebooks
- [ ] **5.6** **CI** : `.github/workflows/ci.yml` (à chaque push) → `terraform fmt -check` + `validate`, `ruff` sur les notebooks, `dbt parse` ; badge dans le README
- [ ] **5.7** README final : résultats, captures, vidéo de démo de 2 min → commit + push
- [ ] **5.8** Rapatrier les notebooks (`export-dir`), puis `terraform destroy` → vérifier le lendemain que la consommation ne bouge plus

## 📸 Captures d'écran pour le README
> À ranger dans `assets/captures/`, nommées `NN-sujet.png`. Masquer l'e-mail, les jetons et l'ID d'abonnement avant d'enregistrer.

| # | Fichier | Quoi capturer | Quand |
|---|---|---|---|
| [ ] | `01-azure-ressources.png` | Portail Azure → `rg-unisson` : la liste des ressources créées par Terraform | Jour 1 (maintenant) |
| [ ] | `02-catalogue-unity.png` | Databricks → **Catalog** → `unisson` déplié : schémas bronze / silver / gold + tables | Jour 1 (maintenant) |
| [ ] | `03-silver-quarantaine.png` | Résultat de `SELECT _rule_violated, COUNT(*) …` sur la quarantaine | Jour 1 (maintenant) |
| [ ] | `04-contrainte-check.png` | L'`INSERT` avec prix négatif **refusé** par la contrainte CHECK | Jour 1 (maintenant) |
| [ ] | `05-delta-historique.png` | `DESCRIBE HISTORY unisson.silver.listings` | Jour 1 (maintenant) |
| [ ] | `06-dbt-build.png` | Terminal : `dbt build` tout au vert (PASS) | Jour 2 |
| [x] | `07-dbt-lignage.png` | `dbt docs serve` → graphe de lignage Silver → Gold | Jour 2 |
| [ ] | `08-identite-paires.png` | Extrait de `gold.identity_pairs` (paires + raison) | Jour 3 |
| [ ] | `09-mlflow-silhouette.png` | MLflow : les runs k = 3, 4, 5 comparés (silhouette) | Jour 4 |
| [ ] | `10-segments-hotes.png` | Graphique des segments d'hôtes | Jour 4 |
| [ ] | `11-assistant-question.png` | L'assistant répond à une question en français + graphique | Jour 5 |
| [ ] | `12-assistant-refus.png` | La question piège **refusée** par le garde-fou | Jour 5 |
| [ ] | `13-dashboard.png` | Le dashboard Databricks complet | Jour 5 |
| [ ] | `14-workflow.png` | Le Workflow Databricks : toutes les tâches au vert | Jour 5 |
| [ ] | `15-ci-github.png` | GitHub Actions : la CI au vert | Jour 5 |
| [ ] | `16-cout-azure.png` | Azure → Cost Management : coût total sous les 15 $ | Fin |

## Après les 5 jours (option)
- [ ] **Embeddings** pour la résolution d'identité : `host_about` + similarité cosinus (3ᵉ méthode citée par l'offre)

## Préparation à l'entretien
- [ ] Lire les 10 fiches de `docs/3-outils/` : pour chaque outil, l'expliquer en 1 minute, redessiner son schéma, répondre aux questions
- [ ] Relire `docs/4-entretien/resume-des-outils.md` (le résumé) la veille de l'entretien
- [ ] Redessiner l'architecture de mémoire en 3 minutes
- [ ] Savoir pitcher le projet en 1 minute
- [ ] Relire `docs/4-entretien/alternatives-open-source.md`
- [ ] Ajouter la ligne au CV (texte dans `docs/4-entretien/resume-des-outils.md`, section 11)

## Ce que je sais expliquer sans l'avoir codé
> Principe : **maîtriser et savoir expliquer**, plutôt que tout construire.
> Les 5 jours couvrent le cœur de l'offre ; pour le reste, je sais **comment je le ferais**.

| Ce que cite l'offre | Ce que je réponds |
|---|---|
| Adaptateurs pour 2 plateformes | Sortir la logique dans un cœur Python, puis un adaptateur par plateforme (Spark pour Databricks, SQL pour BigQuery) ; prouver les mêmes résultats |
| Propension + explicabilité | Découpage temporel des avis → cible « revient dans 12 mois » ; régression logistique ou gradient boosting ; SHAP pour expliquer |
| SQL multi-dialecte | `sqlglot` traduit la requête vers le dialecte de chaque plateforme |
| Agents LLM (LangGraph) | Un agent en étapes : choisir les tables → générer → vérifier → corriger → graphique |
| Mapping de schéma assisté par l'IA | Le LLM propose la correspondance colonnes source → modèle canonique, avec validation humaine |
| Iceberg | Delta UniForm rend les tables Delta lisibles comme des tables Iceberg |
| Application d'administration | FastAPI (API) + Next.js (interface) |
| CD (déploiement continu) | Service principal + GitHub Secrets + `databricks workspace import-dir` à chaque merge sur `main` (pas fait : l'infrastructure est détruite à la fin du projet) |
| Packaging en plugin | Images Docker, déploiement Kubernetes, Terraform et CI/CD |
| État de l'art | CDP composable (Hightouch, Segment), Fellegi-Sunter / Splink, text-to-SQL, agents LLM |

---

## Journal

| Date | Étape | Ce qui a été fait |
|---|---|---|
| 03/12/2026 | — | Dossier, documentation, schémas et liste des étapes créés |
| 03/12/2026 | Jour 1 | `terraform apply` : `rg-unisson` créé ; workspace refusé (« Trial » interdit sur Azure for Students). Décision : **tout sur Azure Databricks Premium**, budget porté à **15 $** (`sku = premium`, `budget_amount = 15`). Workspace `dbw-unisson` créé en 3 min 26 s (groupe géré : `databricks-rg-rg-unisson`) |
| 03/12/2026 | Jour 1 | Notebooks ingestion, Bronze et Silver exécutés avec succès sur Databricks. README simple + architecture (assets/), `docs/` ignoré par Git. **Pause** : cluster arrêté, infrastructure conservée. Reprise : Jour 2 (dbt), noter d'abord les chiffres Silver dans le README |
| 03/12/2026 | Jour 0 | Azure for Students actif (rôle Owner, toutes régions autorisées). Installés : Azure CLI 2.94.0, Terraform 1.17.3, Databricks CLI 1.30.0. `az login` sur Azure for Students, Microsoft.Databricks = Registered |
