# TODO : Unisson

> On avance **une étape à la fois** : comprendre l'étape, la faire, vérifier, puis passer à la suivante.
> Le détail de chaque étape (commandes et code) est dans [docs/2-realiser/](docs/2-realiser/README.md) (un fichier par jour).
>
> Légende : `[ ]` à faire · `[~]` en cours · `[x]` fait

🎯 **Objectif :** projet terminé en 5 jours, pour 15 $ maximum (sur le crédit Azure for Students).

---

## Jour 0 : prérequis
- [ ] Lire `docs/1-comprendre/01-le-projet.md` et `docs/1-comprendre/02-architecture.md`
- [x] Installer Azure CLI, Terraform (ou OpenTofu) et Databricks CLI
- [x] Activer **Azure for Students** avec l'e-mail d'école (100 $, sans carte) · région retenue : `francecentral` (toutes autorisées)
- [ ] Créer une clé API gratuite **Groq** (ou Gemini) · reporté au jour 5
- [ ] Créer le dépôt GitHub `unisson` · reporté

## Jour 1 : infrastructure + Bronze + Silver
- [x] **1.1** `az login`, noter le `subscription_id`, enregistrer `Microsoft.Databricks`
- [x] **1.2** Écrire `infra/main.tf` : groupe de ressources, workspace **Premium** (Trial refusé), budget 15 $, cluster Single node avec arrêt après 20 min, **mon propre ADLS** + catalogue `unisson` (bronze, silver, gold, volume raw)
- [x] **1.3** `terraform init`, `plan`, `apply` (17 ressources). Vérifier le workspace et le cluster
- [x] **1.4** Notebook `ingestion/download_airbnb_sources` : fichiers Paris du 16/09/2026 dans le Volume + manifeste sha256
- [x] **1.5** Notebook `bronze/load_raw_files` : tout en texte, `_source_file`, `_source_sha256`, `_ingested_at`, `_batch_id`, `replaceWhere`
- [x] **1.6** Notebook `silver/clean_listings` : typage (`try_cast`), dédoublonnage, règles R1 à R5, **quarantaine**
- [x] **1.7** Contraintes CHECK + test d'INSERT refusé (dans `clean_listings`)
- [x] **1.8** Notebooks `silver/clean_reviews` (MERGE, **sans nom ni commentaire**) et `silver/clean_neighbourhoods`
- [ ] **1.9** Noter dans le README : volumes, taux de rejet

## Jour 2 : modèle canonique (dbt)
- [ ] **2.1** Installer `dbt-databricks`, configurer `profiles.yml` (token en variable d'environnement)
- [ ] **2.2** `dbt debug` → « All checks passed! »
- [ ] **2.3** Modèles `dim_host`, `dim_guest`, `dim_neighbourhood`, `fact_listing`, `fact_review`
- [ ] **2.4** Tests `unique`, `not_null`, `relationships`
- [ ] **2.5** `dbt build` sans erreur
- [ ] **2.6** `dbt docs generate` → capture du graphe de lignage

## Jour 3 : résolution d'identité
- [ ] **3.1** Normaliser les noms + colonne de blocage
- [ ] **3.2** Règle exacte : même photo de profil (en excluant les photos par défaut)
- [ ] **3.3** Score Jaro-Winkler ≥ 0,92 + au moins 2 mots + même arrondissement
- [ ] **3.4** Composantes connexes → `gold.host_identity_map` + `gold.identity_pairs` (audit)
- [ ] **3.5** Vérifier 20 paires à la main → noter la précision
- [ ] **3.6** Noter dans le README : « N comptes → M opérateurs, précision X/20 »

## Jour 4 : segmentation
- [ ] **4.1** Variables par **hôte unifié**
- [ ] **4.2** KMeans k = 3, 4, 5 avec MLflow (silhouette) → choisir k
- [ ] **4.3** Nommer et **expliquer** chaque segment → `gold.host_segments`
- [ ] **4.4** RFM voyageurs → `gold.guest_segments`
- [ ] **4.5** Tables `gold.host_360` et `gold.guest_360`

## Jour 5 : assistant IA + finitions
- [ ] **5.1** Secret Databricks `llm/groq_api_key`
- [ ] **5.2** Notebook `06_assistant` : schéma → LiteLLM → **garde-fou** → Spark → réponse + graphique
- [ ] **5.3** Tester 3 questions + 1 question piège refusée (capture d'écran)
- [ ] **5.4** Notebook `07_dashboard` : part des pros par arrondissement, carte, segments, avant/après identité
- [ ] **5.5** Workflow Databricks qui enchaîne les notebooks 01 à 05
- [ ] **5.6** Exporter les notebooks dans `notebooks/`, compléter le README (résultats, captures)
- [ ] **5.7** Vidéo de démo de 2 minutes
- [ ] **5.8** Pousser sur GitHub (toi-même)
- [ ] **5.9** `terraform destroy` → vérifier le lendemain que la consommation ne bouge plus

## Préparation à l'entretien
- [ ] Lire les 10 fiches de `docs/3-outils/` : pour chaque outil, l'expliquer en 1 minute, redessiner son schéma, répondre aux questions
- [ ] Relire `docs/4-entretien/resume-des-outils.md` (le résumé) la veille de l'entretien
- [ ] Redessiner l'architecture de mémoire en 3 minutes
- [ ] Savoir pitcher le projet en 1 minute
- [ ] Relire `docs/4-entretien/alternatives-open-source.md`
- [ ] Ajouter la ligne au CV (texte dans `docs/4-entretien/resume-des-outils.md`, section 11)

## Bonus (seulement si tout le reste est fini)
- [ ] Embeddings sur `host_about` pour la résolution d'identité
- [ ] Splink à la place du score maison
- [ ] Deuxième instantané : MERGE incrémental + évolution de schéma
- [ ] CI GitHub Actions : `terraform plan` + `dbt build`

---

## Journal

| Date | Étape | Ce qui a été fait |
|---|---|---|
| 03/12/2026 | — | Dossier, documentation, schémas et liste des étapes créés |
| 03/12/2026 | Jour 1 | `terraform apply` : `rg-unisson` créé ; workspace refusé (« Trial » interdit sur Azure for Students). Décision : **tout sur Azure Databricks Premium**, budget porté à **15 $** (`sku = premium`, `budget_amount = 15`). Workspace `dbw-unisson` créé en 3 min 26 s (groupe géré : `databricks-rg-rg-unisson`) |
| 03/12/2026 | Jour 1 | Notebooks ingestion, Bronze et Silver exécutés avec succès sur Databricks |
| 03/12/2026 | Jour 0 | Azure for Students actif (rôle Owner, toutes régions autorisées). Installés : Azure CLI 2.94.0, Terraform 1.17.3, Databricks CLI 1.30.0. `az login` sur Azure for Students, Microsoft.Databricks = Registered |
