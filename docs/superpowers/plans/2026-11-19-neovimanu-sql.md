# neovimanu — Plan 4 : SQL / PostgreSQL

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Un client de base de données « façon DBeaver » dans `nn` : les connexions de DBeaver reprises sans ressaisie ni secret sur disque, celles du projet (`.nvim/dadbod.lua`), exécution de requêtes avec complétion des tables et colonnes, résultats lisibles, SQL linté et formaté — et **aucune écriture possible par erreur sur une base de production**.

**Architecture:** `lua/manu/lang/sql.lua` (modèle de `lang/lua.lua`) : vim-dadbod (moteur), vim-dadbod-ui (panneau), vim-dadbod-completion (source blink limitée au SQL), sqlfluff (lint toujours, formatage si le projet a sa config), Treesitter `sql`. `lua/manu/dbeaver.lua` reprend tel quel le lecteur du magasin DBeaver de l'ancienne config (déchiffrement des mots de passe en mémoire via `openssl`). Connexions = projet d'abord, puis DBeaver ; rechargées à chaque `:cd`.

**Tech Stack:** vim-dadbod, vim-dadbod-ui, vim-dadbod-completion, sqlfluff (Mason), psql / sqlite3 (hôte), openssl, parser Treesitter `sql`.

**Spec :** `~/dotfiles/docs/superpowers/specs/2026-11-09-nvim-sans-lazyvim-design.md` (étape 5 : « SQL — dadbod, dadbod-ui, completion, sqlfluff postgres, DBeaver »). **Plans précédents :** 1 (socle), 2 (PHP/Symfony), 3 (JS/TS/Vue), faits.

## Global Constraints

Celles des plans 1 à 3. En plus :

- **Production protégée** : une connexion dont le nom commence par `Prod`/`prod` (règle de l'ancienne config, `dbeaver.read_only_patterns`) s'ouvre en **transactions en lecture seule** (`default_transaction_read_only=on` dans l'URL) et porte `[RO]` dans son nom. **Ajout** : un buffer de requête attaché à une telle connexion affiche un bandeau rouge « PRODUCTION — lecture seule » (winbar), pour qu'on ne la confonde pas avec `local_lama`.
- **Aucun secret écrit sur disque** : mots de passe DBeaver déchiffrés en mémoire, jamais dans un fichier de la config, du cache ou des tests. Les tests utilisent un faux magasin DBeaver chiffré à la volée.
- **Client SQL sur l'hôte** (`psql`, `sqlite3`) : il se connecte par le réseau, comme DBeaver ; pas de passage par le conteneur (la règle « conteneur d'abord » vise les outils qui exécutent le code du projet). Écrit ici pour que ce ne soit pas un oubli.
- **sqlfluff** : lint toujours (dialecte `postgres`), formatage à l'enregistrement **seulement si le projet a sa config** (`.sqlfluff`, `setup.cfg`/`pyproject.toml` avec section sqlfluff) — règle du socle ; l'ancienne config formatait partout. `<leader>cf` formate à la demande même sans config (dialecte postgres).
- **Complétion dadbod** : source blink active **seulement** dans les buffers `sql`/`mysql`/`plsql` (pas dans le PHP, où elle polluerait).

## Raccourcis (tri)

Cochés : `<leader>Du` (panneau), `<leader>Da` (ajouter une connexion), `<leader>Df` (trouver un buffer de requête), `<leader>Dr` (renommer un buffer), `<leader>Dq` (infos de la dernière requête) — perso ; `<leader>D` (LazyVim, bascule le panneau).
**`<leader>D` n'est pas repris comme raccourci** : il est le début de `<leader>Du`…, donc il n'agirait qu'après `timeoutlen` et masquerait le menu which-key. Il devient le **groupe** « base de données » (même résultat : `<leader>D` puis `u`). Signalé à Manu.
Raccourcis de dadbod-ui (posés par le plugin, buffer-local) : `<leader>S` exécuter (requête ou sélection), `<leader>W` enregistrer la requête, `<leader>E` éditer la ligne sous le curseur dans le résultat… — listés dans `KEYMAPS.md` section `(buffer)`. Pas de collision avec le groupe Symfony `<leader>S…` : celui-ci n'existe que dans les buffers `php`/`xml`/`yaml`/`twig`.

## Review Focus

- **Connexion de prod** : URL avec `default_transaction_read_only`, nom `[RO]`, bandeau sur le buffer de requête → `tests/sql_spec.lua`, sur un faux magasin DBeaver.
- **Déchiffrement DBeaver** : round-trip réel (le test chiffre un `credentials-config.json` avec la clé DBeaver et `openssl`, puis vérifie l'URL reconstruite, mot de passe encodé compris) ; `openssl` absent ou magasin illisible → connexions sans mot de passe, pas d'erreur.
- **Pas de complétion dadbod hors SQL** → test sur un buffer PHP.
- **SQL sans config sqlfluff** : l'enregistrement ne reformate pas.

---

### Task 1 : dadbod, panneau, connexions DBeaver et projet

**Files:**
- Create : `lua/manu/lang/sql.lua`, `lua/manu/dbeaver.lua` (repris de `~/dotfiles/nvim/.config/nvim/lua/config/dbeaver.lua`, chemin du magasin surchargeable par `vim.g.manu_dbeaver_workspace` pour les tests), `tests/sql_spec.lua`
- Modify : `init.lua`, `KEYMAPS.md`, `lua/manu/ui.lua` (groupe `<leader>D`)

**Interfaces:**
- Produces : `require("manu.lang.sql").load_dbs()` → remplit `vim.g.dbs` (projet `.nvim/dadbod.lua` puis DBeaver) ; appelé au premier `<leader>Du` (le déchiffrement n'a pas lieu au démarrage) et sur `DirChanged` ensuite.

- [ ] **Step 1 : Test** — faux magasin dans un dossier temporaire : `data-sources.json` avec `local_lama` (postgres, host/port/database), `Prod_x` (postgres), `t.db` (sqlite) ; `credentials-config.json` chiffré par le test (`openssl enc -aes-128-cbc -K <clé DBeaver> -iv <16 octets>`, IV en tête) avec un mot de passe contenant `@` et `%` ; `.nvim/dadbod.lua` d'un projet temporaire. Vérifier : `vim.g.dbs` contient d'abord la connexion du projet, puis `local_lama` avec `postgresql://user:p%40ss%25@host:5432/db`, `Prod_x [RO]` avec `options=-c%20default_transaction_read_only%3Don`, `t.db` en `sqlite:` ; sans `openssl` dans le `PATH` → URLs sans mot de passe, pas d'erreur ; `vim.g.db_ui_save_location` sous `stdpath("data")` ; raccourcis `<leader>Du/Da/Df/Dr/Dq` ; `:DBUI` existe ; `vim.g.dbs` n'est pas rempli au démarrage (déchiffrement paresseux).
- [ ] **Step 2 : Lancer** → FAIL. **Step 3 : Implémenter** (réglages `g:db_ui_*` repris de l'ancien `database.lua` ; fenêtre de résultats à 50 % de la hauteur, sans retour à la ligne). **Step 4 : Lancer** → OK.
- [ ] **Step 5 : Commit** — `git commit -m "sql: dadbod, panneau et connexions dbeaver et projet"`

### Task 2 : Protection de la production

**Files:** Modify `lua/manu/lang/sql.lua`, `tests/sql_spec.lua`

- [ ] **Step 1 : Test** — un buffer `sql` avec `b:db` = URL de `Prod_x [RO]` (ce que dadbod-ui pose) → winbar contenant « PRODUCTION » et surligné `DiagnosticError` ; avec `local_lama` → pas de bandeau ; la détection repose sur `default_transaction_read_only` dans l'URL **ou** le motif de nom (connexions ajoutées à la main).
- [ ] **Step 2–4** : FAIL → implémenter (autocmd `BufEnter`/`User DBUIOpened` sur `ft=sql`) → OK.
- [ ] **Step 5 : Commit** — `git commit -m "sql: bandeau production sur les requêtes en lecture seule"`

### Task 3 : Complétion, sqlfluff, Treesitter

**Files:** Modify `lua/manu/lang/sql.lua`, `lua/manu/completion.lua` (source par filetype), `tests/sql_spec.lua`

- [ ] **Step 1 : Test** — blink : `sources.per_filetype.sql` contient `dadbod` ; la config d'un buffer `php` n'en contient pas ; sqlfluff : `linters_by_ft.sql = { "sqlfluff_pg" }` (args `--dialect=postgres`) ; `:write` d'un `.sql` mal formé sans `.sqlfluff` → inchangé ; avec `.sqlfluff` (dialecte postgres) → reformaté ; `<leader>cf` formate même sans config ; parser `sql`.
- [ ] **Step 2–4** : FAIL → implémenter (`ensure({ "sqlfluff" })` ; blink `per_filetype` pour `sql`, `mysql`, `plsql` : `{ inherit_defaults = true, "dadbod" }`) → OK.
- [ ] **Step 5 : Commit** — `git commit -m "sql: complétion dadbod, sqlfluff postgres conditionnel"`

### Task 4 : Manuel et contrôle

- [ ] **Step 1** : section « Base de données (façon DBeaver) » de `MANUEL.md` (reprise de l'ancienne section 14, mise à jour : bandeau prod, formatage conditionnel, `<leader>D` groupe), `.nvim/dadbod.lua` ajouté à la section du dossier `.nvim/`, `KEYMAPS.md` (sections globale et `(buffer)` dadbod-ui).
- [ ] **Step 2** : `tests/run.sh`, `tests/first_run.sh` OK.
- [ ] **Step 3 : Contrôle par Manu** : `<leader>Du`, déplier `local_lama`, `List` sur une table, une requête `<leader>S` ; ouvrir une connexion `Prod_…` → bandeau rouge, un `UPDATE` est refusé par PostgreSQL (« cannot execute UPDATE in a read-only transaction »).
- [ ] **Step 4 : Commit** — `git commit -m "doc: manuel base de données"`
