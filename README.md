# 🔗 Unisson

**Plusieurs comptes Airbnb, un seul opérateur : un moteur Customer 360 sur Azure Databricks, démontré sur Airbnb Paris.**

## 1. Introduction

Une conciergerie Airbnb peut gérer des dizaines de logements avec **plusieurs comptes hôtes**.
Unisson **retrouve l'opérateur réel derrière ces comptes**, **segmente hôtes et voyageurs** et construit une **vue client 360**,
sur **Azure Databricks** avec les données publiques **Inside Airbnb Paris**.

> **Résultat :** **3,9 % des opérateurs gèrent 28 % des annonces parisiennes**, et la part des séjours chez un professionnel
> est passée de **10 % en 2015 à 43 % en 2026**.

---

## 2. Architecture

![Architecture d'Unisson](assets/architecture-croquis.png)

Le schéma se lit dans l'ordre des sections suivantes : **①** infrastructure et automatisation (section 3), **②** ingestion (4),
**③** architecture médaillon (5), **④** analytique client (6), **⑤** restitution (7).

### La stack

| | Outil | Rôle dans Unisson | Pourquoi |
|:---:|---|---|---|
| <img src="assets/logos/terraform.svg" width="22" alt=""> | **Terraform** | Crée les 17 ressources Azure et Databricks, et les supprime | Infrastructure reproductible, destruction complète en fin de projet |
| <img src="assets/logos/azure.svg" width="22" alt=""> | **Azure · ADLS Gen2** | Stockage de toutes les tables | Les données m'appartiennent, hors du stockage géré par Databricks |
| <img src="assets/logos/databricks.svg" width="22" alt=""> | **Azure Databricks** | Notebooks, cluster, Unity Catalog, workflow, dashboard | Une seule plateforme de bout en bout |
| <img src="assets/logos/apachespark.svg" width="22" alt=""> | **PySpark** | Ingestion, Bronze, Silver, segmentation | Le même code passe à l'échelle |
| <img src="assets/logos/delta.svg" width="22" alt=""> | **Delta Lake** | Format de toutes les tables | Contraintes `CHECK`, `MERGE`, `replaceWhere` rejouable, historique |
| <img src="assets/logos/dbt.svg" width="22" alt=""> | **dbt** | Modèle Gold en étoile (5 tables, 15 tests) | SQL versionné, testé et documenté (lignage) |
| <img src="assets/logos/mlflow.svg" width="22" alt=""> | **MLflow** | Suivi des essais KMeans (k = 3, 4, 5) | Comparer les k et garder la trace du choix |
| <img src="assets/logos/python.svg" width="22" alt=""> | **Python** | Résolution d'identité (Jaro-Winkler, composantes connexes) | Règles explicites, chaque lien justifié |
| <img src="assets/logos/githubactions.svg" width="22" alt=""> | **GitHub Actions** | CI (`fmt`, `ruff`, `dbt parse`) | Code vérifié à chaque push |

---

## 3. Infrastructure et automatisation

### Terraform

**Terraform** crée les **17 ressources** Azure et Databricks (groupe `rg-unisson`, compte ADLS Gen2, workspace Premium, Unity Catalog,
cluster mono-nœud avec arrêt automatique après 20 min, alerte budgétaire) et les supprime toutes en fin de projet.

### Orchestration : le workflow Databricks

Le workflow Databricks `unisson-pipeline` enchaîne les **10 tâches**, de l'ingestion aux vues 360, avec un paramètre `batch_id`.
Il est défini dans [`databricks.yml`](databricks.yml) et déployé avec `databricks bundle deploy` (l'ancienne définition reste dans [`workflows/unisson_pipeline.json`](workflows/unisson_pipeline.json)).

![Workflow Databricks](assets/captures/14-workflow.png)

### CI : intégration continue

[`ci.yml`](.github/workflows/ci.yml) vérifie chaque push sans se connecter au cloud, en trois jobs :

| Job | Vérifie |
|---|---|
| Terraform | `terraform fmt -check` (mise en forme) et `terraform validate` (configuration valide) |
| Notebooks | `ruff check notebooks` (qualité du code Python) et JSON du workflow valide |
| dbt | `dbt parse` : le projet dbt se compile (références, YAML) |

**Ruff** est un *linter* Python très rapide : il lit le code sans l'exécuter et signale les erreurs probables.
Sa configuration est dans [`ruff.toml`](ruff.toml) :

| Réglage | Signification |
|---|---|
| `target-version = "py312"` | Le code vise Python 3.12, la version des clusters Databricks |
| `builtins = ["spark", "dbutils", "display", "displayHTML"]` | Ces objets sont fournis par Databricks sans import : Ruff ne doit pas les signaler comme « non définis » |
| `select = ["E", "F", "W", "I"]` | Règles activées : **E** et **W** style (pycodestyle), **F** erreurs réelles (Pyflakes : variable inconnue, import inutilisé…), **I** ordre des imports (isort) |
| `ignore = ["E501"]` | Pas d'erreur pour les lignes longues (requêtes SQL, chemins) |
| `line-length = 130` | Longueur de ligne de référence pour le formatage |

---

## 4. Ingestion

`ingestion/download_airbnb_sources` télécharge les 3 fichiers de l'instantané Inside Airbnb Paris (`listings`, `reviews`, `neighbourhoods`)
dans le **Volume Unity Catalog** `unisson.bronze.raw/<batch_id>/`, par blocs, et enregistre l'empreinte **SHA-256** de chaque fichier
dans la table `unisson.bronze.manifest`. Le lot est remplacé s'il est rechargé : l'exécution est **rejouable**.

| Entrée | Sortie | Paramètre |
|---|---|---|
| `data.insideairbnb.com` (HTTPS, CC BY 4.0) | `/Volumes/unisson/bronze/raw/<batch_id>/` · `unisson.bronze.manifest` | `batch_id` : date de l'instantané |

---

## 5. Architecture médaillon

Toutes les tables sont en **Delta Lake**, stockées dans mon compte **ADLS Gen2** et gouvernées par **Unity Catalog** (catalogue `unisson`).

### Bronze : le brut, tel quel

`bronze/load_raw_files` charge chaque lot **sans aucune transformation** : toutes les colonnes restent en texte,
et chaque ligne reçoit ses colonnes de traçabilité (fichier, empreinte, lot). Tables : `bronze.listings`, `bronze.reviews`, `bronze.neighbourhoods`.

### Silver : typé, dédoublonné, contrôlé

`silver/clean_listings`, `clean_reviews`, `clean_neighbourhoods` typent les colonnes utiles, suppriment les doublons et appliquent les règles de qualité.
Une ligne qui viole une règle part en **quarantaine** avec le nom de la règle, puis des contraintes Delta **`CHECK`** empêchent toute écriture invalide.

| Règle | Une ligne est rejetée si… |
|---|---|
| R1 | l'identifiant de l'annonce est absent ou illisible |
| R2 | l'identifiant de l'hôte est absent ou illisible |
| R3 | le prix est négatif, nul ou supérieur à 10 000 € |
| R4 | la disponibilité n'est pas entre 0 et 365 jours |
| R5 | les coordonnées sont hors de Paris |

| Indicateur | Valeur |
|---|---|
| Annonces chargées / valides / en quarantaine | 77 149 / 77 118 / 31 (0,04 %, règle R3 : prix > 10 000 €) |
| Annonces avec un prix | 56,4 % (le prix manquant n'est pas une erreur : annonces inactives) |
| Avis chargés → avis uniques | 2 503 875 → 2 474 769 (29 106 doublons ou sans identifiant) |
| Données personnelles | Noms et commentaires des voyageurs **jamais** au-delà de Bronze (RGPD) |

### Gold : le modèle en étoile (dbt)

**dbt** construit le schéma en étoile à partir de Silver : `dim_host`, `dim_guest`, `dim_neighbourhood`, `fact_listing`, `fact_review`,
avec **15 tests dbt**. Le workflow le lance via `gold/run_dbt`.

![Lignage dbt](assets/lignage-dbt.png)

---

## 6. Analytique client

### Résolution d'identité

`identity/resolve_host_identity` relie les comptes qui appartiennent au même opérateur :
noms normalisés, **blocage** (même arrondissement + mêmes 2 premières lettres), règles exactes et score **Jaro-Winkler**,
puis **composantes connexes**. Chaque lien est conservé avec sa raison (`gold.identity_pairs`).

**54 469 comptes → 54 445 opérateurs** : 41 comptes regroupés en 17 opérateurs (ex. *Urban Flat* : 6 comptes, ~100 annonces).
Les règles ont été resserrées en 3 itérations, en mesurant la précision sur un échantillon à chaque fois :

| Version | Comptes fusionnés | Précision (échantillon) | Erreur trouvée → correction |
|---|---|---|---|
| v1 | 2 741 | ≈ 2/20 | Un avatar générique reliait 172 comptes ; « Anne-Laure » comptait pour 2 mots → photo partagée par ≤ 10 comptes, trait d'union = 1 mot, seuil 0,95 |
| v2 | 486 | ≈ 7/20 | Avatars à initiale (« Dalida » / « Dalila ») ; « Mohamed Ali » ≈ « Mohamed Khalil » (bonus de préfixe) → photo ignorée si partagée par des prénoms différents, dernier mot ≥ 0,90 |
| v3 | 24 | ≈ 8-9/10 | — |

**Choix assumé : la précision avant le rappel.** Fusionner à tort deux hôtes fausse l'analyse ; en manquer un ne fait que sous-estimer.
Constat : sur Inside Airbnb, **la photo de profil n'identifie personne** (les photos partagées sont des avatars générés).

### Segmentation des hôtes et des voyageurs

**Hôtes** (`segmentation/segment_hosts_kmeans`) : approche **hybride**. Une règle métier isole les professionnels (≥ 3 logements),
puis **KMeans** segmente les particuliers. KMeans seul ne les isolait pas : ils ne font que 4 % des points, et Blueground (583 annonces)
finissait parmi les particuliers. Les essais k = 3, 4, 5 sont suivis dans **MLflow** ; k = 3 obtient la meilleure silhouette (0,594, contre 0,392 et 0,479).

| Segment | Opérateurs | Annonces | Profil |
|---|---|---|---|
| **Professionnel multi-logements** | 2 119 (3,9 %) | 21 750 (**28,2 %**) | 10 logements en moyenne, disponibles 173 j/an |
| Particulier (1 logement entier) | 45 402 (83,4 %) | 45 402 (58,9 %) | 85 % déclarés en mairie, 107 j/an |
| Petit multi-propriétaire (2 logements) | 3 042 (5,6 %) | 6 084 (7,9 %) | |
| Chambre chez l'habitant | 3 882 (7,1 %) | 3 882 (5,0 %) | 16 % seulement déclarés |

**Voyageurs** (`segmentation/segment_guests_rfm`) : règles **RFM** explicites (Récence, Fréquence ; le Montant, non publié par Airbnb,
est remplacé par la diversité des quartiers visités).

| Segment | Règle | Voyageurs | Séjours chez un pro |
|---|---|---|---|
| Nouveau | 1 séjour, il y a moins d'un an | 438 303 (20,1 %) | **43,0 %** |
| Fidèle actif | ≥ 2 séjours, dernier il y a moins d'un an | 74 207 (3,4 %) | 35,9 % |
| Fidèle endormi | ≥ 2 séjours, dernier il y a 1 à 3 ans | 70 006 (3,2 %) | 30,8 % |
| Occasionnel endormi | 1 séjour, il y a 1 à 3 ans | 647 970 (29,7 %) | 33,9 % |
| Perdu | dernier séjour il y a plus de 3 ans | 953 732 (43,7 %) | 26,4 % |

### Vue client 360

`segmentation/build_customer_360` rassemble tout ce que l'on sait d'un client **en une seule ligne** :
`gold.host_360` (compte → opérateur → segment → activité) et `gold.guest_360` (voyageur → segment → part de ses séjours chez un pro).
Ce sont les tables que le dashboard interroge.

---

## 7. Dashboard

*Databricks → Dashboards → **Unisson · Airbnb Paris*** · dashboard Databricks (AI/BI) sur un SQL Warehouse serverless (2X-Small, arrêt après 5 min).
Définition versionnée dans [`dashboards/unisson.lvdash.json`](dashboards/unisson.lvdash.json), déployée par le bundle (`databricks bundle deploy`).

![Dashboard Unisson](assets/captures/13-dashboard.png)

| Page | Filtres | Contenu |
|---|---|---|
| **Vue d'ensemble** | arrondissement · segment | Annonces, opérateurs, % d'annonces pro · pros par arrondissement · tendance 2015 → 2026 · annonces par segment |
| **Hôtes & opérateurs** | arrondissement · segment | Tableau des plus gros opérateurs (annonces, comptes, prix, % déclarées, disponibilité) · prix, déclaration et type de logement par segment |
| **Voyageurs** | | Voyageurs, % d'un seul séjour, % de fidèles · segments RFM · séjours chez un pro par segment · nouveaux voyageurs par année |
| **Résolution d'identité** | | Comptes → opérateurs · chaque lien avec sa règle et son score |

### Ce que montrent les données

**Airbnb Paris se professionnalise**

La part des séjours (avis) passés chez un **professionnel** passe de **10 % en 2015 à 43 % en 2026**. Un professionnel est un opérateur qui gère 3 logements ou plus après résolution d'identité.
Biais connu : les hôtes sont classés d'après l'instantané de septembre 2026, donc les avis anciens ne concernent que les hôtes encore actifs.

**Où se concentrent les professionnels**

Plus d'une annonce sur deux est gérée par un professionnel dans les arrondissements centraux et touristiques (Élysée, Bourse, Louvre),
contre une sur dix dans l'Est résidentiel (Ménilmontant, Buttes-Chaumont).

**Des voyageurs peu fidèles**

**91 %** des 2,2 millions de voyageurs n'ont séjourné qu'une fois ; 6,6 % sont fidèles. Les nouveaux voyageurs sont ceux qui logent le plus chez un professionnel (43 %).

---

## 8. Commandes

### 0. Prérequis

Un compte **Azure for Students**, et sur le PC : Azure CLI, Terraform, Databricks CLI, `uv` et `jq`.

```bash
curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash
curl -fsSL https://raw.githubusercontent.com/databricks/setup-cli/main/install.sh | sudo sh
curl -LsSf https://astral.sh/uv/install.sh | sh
```
Terraform : voir [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install).

### 1. Infrastructure

```bash
az login && az account set --subscription "Azure for Students"
az provider register --namespace Microsoft.Databricks
cd terraform
cp terraform.tfvars.example terraform.tfvars    # remplir subscription_id et alert_email
terraform init
terraform apply -target=azurerm_databricks_workspace.ws   # le workspace d'abord
terraform apply                                           # puis le reste
cd ..
```

### 2. Déployer sur Databricks (bundle)

```bash
databricks auth login --host <workspace_url> --profile unisson
databricks bundle validate -t prod -p unisson
databricks bundle deploy   -t prod -p unisson      # notebooks + dbt + workflow + dashboard
databricks bundle run unisson_pipeline -t prod -p unisson   # lance le pipeline (≈ 30 min)
```

<details>
<summary>Ancienne méthode, sans bundle (scripts)</summary>

```bash
databricks workspace import-dir notebooks /Users/<ton-email>/unisson --overwrite -p unisson
cd dbt && for f in dbt_project.yml macros/*.sql models/*.yml models/gold/*; do
  databricks workspace import "/Users/<ton-email>/unisson/dbt/$f" --file "$f" --format RAW --overwrite -p unisson
done && cd ..
./workflows/create_job.sh                       # affiche le job_id
databricks jobs run-now <job_id> -p unisson
databricks warehouses list -p unisson           # identifiant du SQL Warehouse
./dashboards/create_dashboard.sh <warehouse_id>
```
</details>

### 3. dbt en local (facultatif)

```bash
cd dbt && uv sync
cp profiles.yml.example ~/.dbt/profiles.yml     # remplir host et http_path
export DATABRICKS_TOKEN=...                     # jamais dans un fichier
uv run dbt build && uv run dbt docs generate && uv run dbt docs serve
```

### 4. Tout supprimer

```bash
databricks bundle destroy -t prod -p unisson     # workflow, dashboard et fichiers du bundle
databricks workspace export-dir /Users/<ton-email>/unisson notebooks --overwrite -p unisson
cd terraform && terraform destroy
```

---

## 9. Organisation du dépôt

```
unisson/
├── terraform/                infrastructure (main.tf, variables.tf, outputs.tf)
├── notebooks/
│   ├── ingestion/            download_airbnb_sources
│   ├── bronze/               load_raw_files
│   ├── silver/               clean_listings · clean_reviews · clean_neighbourhoods
│   ├── gold/                 run_dbt (dbt lancé par le workflow)
│   ├── identity/             resolve_host_identity
│   └── segmentation/         segment_hosts_kmeans · segment_guests_rfm · build_customer_360
├── dbt/                      modèle Gold : sources, 5 modèles, tests
├── databricks.yml            bundle : notebooks, dbt, workflow, dashboard (`bundle deploy`)
├── workflows/                définition du workflow + ancien script de création
├── dashboards/               définition du dashboard + ancien script de création
├── .github/workflows/        ci.yml (vérifications)
├── ruff.toml                 règles du linter Python, utilisées par la CI
└── assets/                   schémas, logos, captures d'écran, graphiques
```

---

## 10. Limites et pistes

- **Rappel de la résolution d'identité** volontairement faible : Splink (Fellegi-Sunter, poids appris), embeddings de `host_about`,
  proximité des `host_id` (comptes créés le même jour) permettraient de trouver plus de liens sans perdre en précision.
- **Un seul instantané** : la tendance 2015 → 2026 classe les hôtes d'après leur situation actuelle. Plusieurs instantanés
  (le `MERGE` de `silver.reviews` est déjà prêt) donneraient une mesure exacte.
- **`host_since` vide** dans Silver : la conversion de date est à corriger dans `silver/clean_listings`.
- **Assistant IA en langage naturel** (text-to-SQL avec garde-fou en lecture seule) : conçu, non développé.

---

## 11. Données

[Inside Airbnb](https://insideairbnb.com/get-the-data/), Paris, instantané du 16/09/2026, licence **CC BY 4.0**.
