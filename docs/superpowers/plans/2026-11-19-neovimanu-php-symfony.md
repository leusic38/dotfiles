# neovimanu — Plan 2 : PHP / Symfony

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Travailler sur lama (Symfony dockerisé) dans `nn` aussi bien que dans l'ancienne config : LSP PHP (Intelephense) avec `gd`/`gr`/`K` sur les classes, navigation Symfony config → classe/template, Twig, XML, YAML, formatage et analyse statique conditionnels au projet et exécutés dans le conteneur quand le projet est dockerisé, tests PHPUnit/Pest et débogage Xdebug.

**Architecture:** Un fichier par langage, sur le modèle de `lua/manu/lang/lua.lua` : `lang/php.lua`, `lang/symfony.lua` (twig, xml, yaml de config, navigation, console), `lang/data.lua` (JSON/YAML génériques + SchemaStore, réutilisé par le plan 3). Deux modules transverses, utilisés aussi par le plan 3 : `manu/test.lua` (neotest, les langages y enregistrent leurs adaptateurs) et `manu/debug.lua` (nvim-dap et son interface, les langages y enregistrent adaptateurs et configurations). Le lien hôte ↔ conteneur est centralisé dans `manu/project.lua` (lecture de `.nvim/docker.lua`, traduction de chemins, commande `docker compose exec`). Les surcharges de serveurs qui ne tiennent pas dans un appel `vim.lsp.config` restent dans `lsp/<serveur>.lua`, repris de l'ancienne config.

**Tech Stack:** Intelephense, symfony-lsp (Symfony Language Tools), twiggy-language-server, lemminx, yaml-language-server, json-lsp + SchemaStore.nvim, php-cs-fixer, PHPStan, Twig-CS-Fixer, phpactor (plugin Vim), neotest + neotest-phpunit + neotest-pest, nvim-dap + nvim-dap-ui + nvim-dap-virtual-text + persistent-breakpoints.nvim + php-debug-adapter, parsers Treesitter php/phpdoc/twig/html/xml/yaml/json.

**Spec:** `~/dotfiles/docs/superpowers/specs/2026-11-09-nvim-sans-lazyvim-design.md` · **Plan précédent :** `2026-11-09-neovimanu-socle.md` (fait). **Suite :** Plan 3 JS/TS/Vue (`2026-11-19-neovimanu-js-ts-vue.md`), qui consomme `manu.test`, `manu.debug`, `manu.project` et `lang/data.lua`.

## Global Constraints

Celles du plan 1 restent en vigueur (vim.pack, natif d'abord, un raccourci = une déclaration + une ligne `KEYMAPS.md`, `stdpath("config")` au lieu de chemins en dur, commentaire « pourquoi » par plugin, ancienne config jamais modifiée, commits en français). En plus :

- **Raccourcis** : ceux cochés au tri (`docs/tri.md`) — domaines `langages` (lignes `[php]`, `[twig]`, `[xml]`, `[yaml]`), `debug/tests`, et `<leader>p…`, `<leader>S…`, `<leader>C…`. Règle de Manu : un raccourci qui ne mène à rien dans la nouvelle config n'est pas repris, et ce choix est signalé.
- **Raccourcis de langage = buffer-local**, posés sur `FileType` (ou `LspAttach` quand ils dépendent du serveur), listés dans une section `(buffer)` de `KEYMAPS.md`.
- **Formatage et analyse : seulement si le projet a la config de l'outil** (`.php-cs-fixer(.dist).php`, `phpstan(.dist).neon`, `.twig-cs-fixer(.dist).php`). Le chemin en dur vers la config de lama disparaît.
- **Projet dockerisé** (`.nvim/docker.lua` à la racine : `{ service = "php", container_root = "/var/app/lama" }`) : php-cs-fixer, PHPStan, PHPUnit, symfony-lsp (runtime) et twiggy (`bin/console`) tournent **dans le conteneur**. Sans ce fichier, sur l'hôte. **Règle de Manu : le conteneur l'emporte toujours sur l'hôte quand le projet en a un.** Conteneur arrêté : **pas de repli sur l'hôte** (mauvaise version de PHP, extensions différentes) ; l'outil ne tourne pas, un avertissement une fois par session donne la commande pour démarrer le service (`docker compose up -d php`), et `:Projet` affiche « conteneur arrêté ». Le format de `.nvim/docker.lua` s'étend sans casser l'existant : `service`/`container_root` désignent le service PHP ; un champ optionnel `node = { service = "…", container_root = "…" }` fait de même pour les outils JS (plan 3). Une seule implémentation : `manu.project`.
- **Outils du projet d'abord** : dans le conteneur, l'outil du projet (`config.bin-dir` du `composer.json`, lama : `bin/`, sinon `vendor/bin/`), puis l'outil installé dans l'image ; sur l'hôte (projet sans conteneur), le dossier binaire du projet, puis Mason, puis le `PATH`. Le serveur LSP (Intelephense) reste sur l'hôte : il ne fait que lire les fichiers, il n'exécute pas le code du projet. Même principe côté JS (plan 3 : `node_modules/.bin`). La version de l'outil est ainsi celle que la CI du projet utilise.
- **Transparence** (intention de la spec : « savoir ce qui se passe ») : une commande `:Projet` affiche ce que la config a détecté pour le buffer courant — racine, framework, conteneur (et s'il tourne), outil retenu pour chaque rôle (formateur, analyseur, tests) avec son chemin et s'il tourne dans le conteneur.
- **`gd`** : posé par `lsp.lua` sauf si le buffer en a déjà un (interface du plan 1). La navigation Symfony pose le sien sur `FileType`, donc avant `LspAttach` : pas de course, pas de registre de raccourcis.
- **Laravel** : pas maintenant, mais la détection du framework (`manu.project.framework(bufnr)` → `"symfony"`, `"laravel"` ou `nil`) est écrite pour l'accueillir.

## Review Focus

- **lama range ses binaires dans `bin/`** (`config.bin-dir`), pas dans `vendor/bin` : `bin/phpstan`, `bin/php-cs-fixer`, `bin/phpunit`. Un outil cherché seulement dans `vendor/bin` tomberait sur Mason, dans une autre version → `tests/project_spec.lua` (Task 1) avec une fixture `bin-dir`.
- **`vendor/` de lama fait ~500 Mo** : Intelephense l'indexe (c'est voulu, sinon pas de `gd` vers Symfony/Doctrine) ; vérifier au contrôle que la première indexation se termine et que `maxSize` n'exclut pas de fichier utile.
- **PHPStan est lent sur un gros projet** : il ne tourne qu'à l'enregistrement, pas à l'ouverture ni en quittant l'insertion (le socle lance les linters sur ces trois événements) → `manu.lint` gagne une option par linter (Task 3), testée.
- **PHPUnit dans le conteneur et neotest** : neotest-phpunit passe un `--log-junit=/tmp/…` de l'hôte, invisible depuis le conteneur. Un petit script `bin/docker-phpunit` (même principe que `bin/twiggy-php`) traduit les chemins et recopie le rapport → Task 6, testé sans Docker en remplaçant `docker` par un faux exécutable.
- **`gd` dans un `services.xml` / `services.yaml` Symfony** : résolution PSR-4 d'abord (XML), symfony-lsp ensuite (YAML), puis `vim.lsp.buf.definition()` → `tests/symfony_spec.lua` (Task 4), sur une fixture sans conteneur.
- **Formateur ou analyseur absent du projet** : rien ne se passe (ni erreur, ni formatage) → `tests/php_format_spec.lua` (Task 3).
- **Conteneur déclaré mais arrêté** : enregistrer un PHP ne lance rien sur l'hôte, un seul avertissement par session → `tests/php_format_spec.lua` (Task 3, `container_running` remplacé par une fonction qui renvoie faux).
- **Commande dockerisée** : la commande construite pour un fichier hôte vise bien le chemin conteneur → test unitaire de `manu.project` (Task 1), sans Docker.
- **symfony-lsp ne s'attache qu'à une vraie appli Symfony** (`bin/console` ou `config/bundles.php`), pas à n'importe quel dépôt git → `tests/symfony_spec.lua`.
- **Pas de raccourci global posé par neotest, nvim-dap, phpactor** → `tests/keymaps_spec.lua`, rejoué à chaque tâche.

---

## Structure des fichiers (ajouts au worktree)

```text
lua/manu/project.lua         racine projet, framework, .nvim/docker.lua, chemins conteneur, docker exec
lua/manu/test.lua            neotest ; add_adapter(adapter) ; raccourcis <leader>t…
lua/manu/debug.lua           nvim-dap, dap-ui, virtual text, breakpoints persistants ; raccourcis <leader>d…
lua/manu/lang/data.lua       JSON (json-lsp) + YAML (yaml-language-server) + SchemaStore
lua/manu/lang/php.lua        Intelephense, filtres de diagnostics, php-cs-fixer, PHPStan, phpactor, tests, Xdebug
lua/manu/lang/symfony.lua    symfony-lsp, twiggy, lemminx, Twig-CS-Fixer, navigation gd, <leader>S…, <leader>C…
lua/manu/symfony_goto.lua    repris de lua/config/symfony-goto.lua (PSR-4, templates)
lua/manu/php_filters.lua     repris des filtres Intelephense de lua/config/autocmds.lua
lsp/symfony_lsp.lua          repris tel quel (root_dir Symfony, trust auto si .nvim/, docker)
lsp/twiggy_language_server.lua  repris tel quel (shim PHP Docker)
bin/twiggy-php               repris tel quel
tests/fixtures/symfony/      mini-appli : composer.json (PSR-4), bin/console, src/, config/, templates/
tests/php_spec.lua  tests/php_format_spec.lua  tests/symfony_spec.lua  tests/project_spec.lua
tests/test_debug_spec.lua
bin/docker-phpunit           PHPUnit/Pest dans le conteneur pour neotest (traduction de chemins, rapport JUnit)
tests/real_projects.sh       contrôle scripté sur un vrai projet (lama), hors run.sh
```

---

### Task 1 : `manu.project` — racine, framework, conteneur

**Files:**
- Create : `lua/manu/project.lua`, `tests/project_spec.lua`, `tests/fixtures/symfony/` (voir Task 2 pour le contenu ; ici : `composer.json`, `bin/console`, `.nvim/docker.lua`)

**Interfaces:**
- Produces :
  - `project.root(bufnr?): string|nil` — dossier du `composer.json` (ou `package.json` pour le plan 3 : paramètre `markers?: string[]`, défaut `{ "composer.json" }`).
  - `project.framework(bufnr?): "symfony"|"laravel"|nil` — `bin/console` ou `config/bundles.php` → symfony ; `artisan` → laravel (repris de `get_framework` de l'ancien `autocmds.lua`).
  - `project.docker(root, runtime?: "php"|"node"): { service: string, container_root: string }|nil` — lit `<root>/.nvim/docker.lua` (`dofile` protégé) ; `runtime` « php » (défaut) : champs `service`/`container_root` ; « node » : sous-table `node`. `nil` si le runtime n'est pas déclaré.
  - `project.to_container(path, root, docker): string` et `project.to_host(path, root, docker): string`.
  - `project.cmd(root, argv: string[], runtime?): string[]|nil, string?` — `argv` tel quel si le runtime n'a pas de conteneur ; `{ "docker", "compose", "exec", "-T", service, unpack(argv) }` si son conteneur tourne ; **`nil` + message** (« conteneur php arrêté : docker compose up -d php ») s'il est déclaré mais arrêté. Les appelants (formateur, linter, tests, console) ne lancent rien sur `nil` et affichent le message une fois.
  - `project.container_running(root): boolean` — `docker compose ps --status running -q <service>` non vide ; résultat mis en cache 30 s (appelé à chaque enregistrement).
  - `project.bin(root, name): string|nil` — `<root>/<bin-dir>/<name>` s'il existe (bin-dir lu dans `composer.json` `config.bin-dir`, défaut `vendor/bin`), sinon `nil`. Chemin **relatif à la racine** quand il est destiné au conteneur.
  - `:Projet` — rapport décrit dans les contraintes ; chaque fichier de langage y inscrit ses outils via `project.report(role, info)`.

- [ ] **Step 1 : `tests/project_spec.lua`** — sur la fixture : `root()` d'un fichier de `src/` = dossier de la fixture ; `framework()` = `"symfony"` ; un dossier temporaire avec `artisan` → `"laravel"` ; sans marqueur → `nil` ; `docker(root)` lit `{ service = "php", container_root = "/var/app/x" }` ; `docker()` d'un fichier invalide (`return 42`) → `nil` sans erreur ; `to_container(root .. "/src/A.php")` = `/var/app/x/src/A.php` et `to_host` l'inverse ; `cmd(root, {"vendor/bin/phpunit"})` = `{ "docker", "compose", "exec", "-T", "php", "vendor/bin/phpunit" }` quand `container_running` est vrai (fonction remplacée dans le test), **`nil` + message contenant `docker compose up -d php` quand il est arrêté** (jamais de repli hôte), `{ "vendor/bin/phpunit" }` sans `.nvim/docker.lua` ; `docker(root, "node")` → `nil` sans sous-table `node`, la sous-table sinon ; `bin()` : fixture avec `"config": { "bin-dir": "bin" }` et `bin/phpstan` → `bin/phpstan` ; sans bin-dir → `vendor/bin/phpstan` ; absent → `nil` ; `:Projet` s'exécute sans erreur et affiche la racine.
- [ ] **Step 2 : Lancer** — `tests/run.sh project` → FAIL. **Step 3 : Implémenter.** **Step 4 : Lancer** → OK.
- [ ] **Step 5 : Commit** — `git commit -m "projet: racine, framework et exécution dans le conteneur"`

---

### Task 2 : PHP — Intelephense, Treesitter, filtres de diagnostics

**Files:**
- Create : `lua/manu/lang/php.lua`, `lua/manu/php_filters.lua`, `tests/php_spec.lua`, fixture `tests/fixtures/symfony/` complète :
  `composer.json` (`autoload.psr-4 = { "App\\": "src/" }`, `autoload-dev.psr-4 = { "App\\Tests\\": "tests/" }`), `bin/console` (script vide exécutable), `config/bundles.php`, `src/Service/Greeter.php` (classe `App\Service\Greeter`), `src/Controller/HomeController.php` (utilise `Greeter`), `config/services.xml` et `config/services.yaml` (citent `App\Service\Greeter`), `templates/base.html.twig`, `templates/home/index.html.twig` (`{% extends 'base.html.twig' %}`), `phpunit.xml.dist`, `tests/GreeterTest.php`.
- Modify : `init.lua` (après `lang.markdown`), `KEYMAPS.md`

**Interfaces:**
- Consumes : `manu.mason.ensure`, `manu.treesitter.install`, `manu.project.framework`.
- Produces : `lang/php.lua` suit le modèle des 7 étapes de `lang/lua.lua`. `php_filters.setup()` : autocmd `DiagnosticChanged` qui retire les faux positifs Intelephense (Laravel : façades, helpers ; Symfony : méthodes de test, `dd/dump…`, `P1013` sur `getRepository`) — code repris tel quel de l'ancien `lua/config/autocmds.lua`, `get_framework` remplacé par `manu.project.framework`.

- [ ] **Step 1 : `tests/php_spec.lua`** — `-- args: tests/fixtures/symfony/src/Controller/HomeController.php` : filetype `php` ; parser Treesitter `php` ; `t.wait` client `intelephense` attaché (60 s, Mason peut l'installer) ; raccourcis LSP du buffer présents (`gd`, `gr`, `K`, `<leader>ca`) ; **`gd` sur `Greeter` ouvre `src/Service/Greeter.php`** (placer le curseur, appeler le callback, `t.wait` sur le nom du buffer courant) ; `php_filters` : un diagnostic fabriqué `Undefined function 'dump'` sur la fixture Symfony est retiré (appeler la fonction de filtrage exposée `php_filters._should_hide(diag, bufnr, "symfony")` → vrai).
- [ ] **Step 2 : Lancer** → FAIL.
- [ ] **Step 3 : `lang/php.lua`** —
  1. pas de `php.vim` (StanAngeloff) : Treesitter remplace la syntaxe Vim, et ses options ne servaient qu'à couper l'injection HTML/SQL de cette syntaxe (**choix de Claude, à confirmer par Manu** : coché au tri comme plugin perso) ;
  2. `ensure({ "intelephense" })` (l'hôte en a un dans `/usr/bin`, Mason garantit la même version partout) ;
  3. `vim.lsp.config("intelephense", { settings = { intelephense = { files = { maxSize = 5000000 }, environment = { phpVersion = <lu depuis composer.json "require.php", défaut 8.2> } } } })` — la licence éventuelle est lue depuis `~/intelephense/licence.txt` par le serveur lui-même ;
  4. `vim.lsp.enable({ "intelephense" })` ;
  5–6. formateur et linter : Task 3 ;
  7. `treesitter.install({ "php", "phpdoc", "html" })`.
  `php_filters.setup()` appelé ici.
- [ ] **Step 4 : Lancer** → OK. `tests/run.sh` complet OK (dont `keymaps`).
- [ ] **Step 5 : Commit** — `git commit -m "php: Intelephense, treesitter et filtres de diagnostics"`

---

### Task 3 : PHP — php-cs-fixer et PHPStan, sur l'hôte ou dans le conteneur

**Files:**
- Modify : `lua/manu/lang/php.lua`, `KEYMAPS.md`
- Create : `tests/php_format_spec.lua`

**Interfaces:**
- Consumes : `manu.format.project_has`, `manu.project.docker/cmd/to_container`.
- Produces : formateur conform `php_cs_fixer_project` et linter nvim-lint `phpstan_project` (noms propres pour ne pas surcharger ceux livrés par les plugins).

- [ ] **Step 1 : `tests/php_format_spec.lua`** — dans `tests/tmp/` : projet A avec `.php-cs-fixer.dist.php` minimal (`return (new PhpCsFixer\Config())->setRules(['@PSR12' => true]);`) et un fichier mal indenté → `:write` → reformaté (php-cs-fixer de Mason, `t.wait` exécutable) ; projet B sans config → inchangé ; **arguments dockerisés** : avec `.nvim/docker.lua` dans un projet C, la fonction `args` du formateur (appelée directement avec un `ctx` fabriqué) renvoie `compose exec -T php php-cs-fixer fix --config=/var/app/x/.php-cs-fixer.dist.php /var/app/x/src/A.php` et `command` = `docker` ; linter : `require("lint").linters_by_ft.php` contient `phpstan_project` ; sa `condition`/`cmd` dynamique renvoie l'hôte (`phpstan` ou `vendor/bin/phpstan` s'il existe) ou `docker` selon le projet ; projet sans `phpstan(.dist).neon` → linter non lancé (`try_lint` filtré).
- [ ] **Step 2 : Lancer** → FAIL.
- [ ] **Step 3 : Implémenter** —
  - **php-cs-fixer** : `condition = project_has({ ".php-cs-fixer.php", ".php-cs-fixer.dist.php" })` ; config = celle trouvée en remontant depuis le fichier ; `stdin = false` ; commande : binaire du projet (`project.bin`, lama : `bin/php-cs-fixer`), sinon Mason ; dans le conteneur : binaire du projet via `project.cmd`, chemins traduits ; les deux inscrits dans `:Projet`.
  - **PHPStan** : linter `phpstan_project` (parser JSON repris de l'ancien `php.lua`, avec en plus `col`/`end_lnum` quand présents et `source = "phpstan"`) ; lancé seulement si `phpstan.neon`, `phpstan.dist.neon` ou `phpstan.neon.dist` existe ; `--memory-limit=1G` ; **à l'enregistrement seulement** ; binaire du projet (`project.bin`), sinon Mason ; dans le conteneur via `project.cmd`, chemins de sortie retraduits vers l'hôte (`to_host`). **Changement** : l'ancienne config lançait le PHPStan de Mason sur l'hôte, pas celui de lama (`bin/phpstan`), avec sa propre version.
  - **`manu.lint`** (modifié) : `require("manu.lint").events(linter, { "BufWritePost" })` restreint un linter à certains événements ; les autres gardent ouverture + enregistrement + sortie d'insertion. Test ajouté à `php_format_spec.lua` : un `InsertLeave` ne lance pas PHPStan (espion sur `lint.try_lint`).
  - Raccourcis buffer-local perso (tri) : `<leader>plf` formater via LSP, `<leader>plc` formater via php-cs-fixer, `<leader>pll` lancer PHPStan.
- [ ] **Step 4 : Lancer** → OK. **Step 5 : Commit** — `git commit -m "php: php-cs-fixer et PHPStan conditionnels, dans le conteneur si dockerisé"`

---

### Task 4 : Symfony — symfony-lsp, navigation `gd`, console, Composer

**Files:**
- Create : `lua/manu/lang/symfony.lua`, `lua/manu/symfony_goto.lua`, `lsp/symfony_lsp.lua`, `tests/symfony_spec.lua`
- Modify : `init.lua`, `KEYMAPS.md`

**Interfaces:**
- Consumes : `manu.project.root/framework/docker` ; interface `gd` du plan 1 (`lsp.lua` ne pose pas `gd` si le buffer en a un).
- Produces : `symfony_goto` expose les mêmes fonctions que l'original (`is_symfony_config_buf`, `fqcn_under_cursor`, `resolve`, `goto_class`, `template_under_cursor`, `resolve_template`, `goto_template`) ; `require("config.symfony-goto")` → `require("manu.symfony_goto")`.

- [ ] **Step 1 : `tests/symfony_spec.lua`** — sur la fixture :
  - `lsp/symfony_lsp.lua` : la fonction `root_dir` appelle `on_dir(<fixture>)` pour un fichier de la fixture et **n'appelle pas** `on_dir` pour un fichier de ce worktree (git sans `bin/console`) ;
  - ouvrir `config/services.xml`, curseur sur `App\Service\Greeter` → `gd` (buffer-local, desc « Symfony : … ») ouvre `src/Service/Greeter.php` **sans serveur** (résolution PSR-4) ;
  - ouvrir `templates/home/index.html.twig`, curseur sur `'base.html.twig'` → `gd` ouvre `templates/base.html.twig` ;
  - un `docker-compose.yml` hors appli Symfony n'a pas ce `gd` (le `gd` du LSP ou rien) ;
  - raccourcis buffer-local présents sur `php`, `xml`, `yaml`, `twig` de l'appli : `<leader>Si`, `<leader>SR`, `<leader>SE`, `<leader>Sc`, `<leader>Sm`, `<leader>Sd`, `<leader>Sr`, `<leader>Ss`, `<leader>Se` ; Composer `<leader>Cu/Ci/Cd/Cr` sur `php` ;
  - `<leader>Sc` et consorts passent par `project.cmd` (vérifier la commande construite avec un `.nvim/docker.lua` temporaire, sans l'exécuter).
- [ ] **Step 2 : Lancer** → FAIL.
- [ ] **Step 3 : Implémenter** —
  - `lsp/symfony_lsp.lua` copié de `~/dotfiles/nvim/.config/nvim/lsp/symfony_lsp.lua` ; ses helpers Docker remplacés par `manu.project.docker` ; le reste (trust automatique si `.nvim/`, `on_init` docker, commande `editor.action.showReferences`) tel quel. `ensure({ "symfony-lsp" })`, `vim.lsp.enable("symfony_lsp")`.
  - `symfony_goto.lua` copié de `lua/config/symfony-goto.lua`, `project_root` → `manu.project.root`.
  - `lang/symfony.lua` : autocmd `FileType php,xml,yaml,twig` ; si `framework(buf) == "symfony"` : pose `gd` buffer-local (logique `goto_definition` de l'ancien `symfony-keymaps.lua`, sans le registre Snacks), les `<leader>S…` (commandes `symfony.indexStatus/refreshIndex/switchEnvironment` et console). La console passe par un terminal toggleterm à la racine (`manu.terminal`) au lieu de `:!php bin/console` : `:!` ne marche pas dans le conteneur et bloque l'éditeur. Les commandes à compléter (`<leader>Sc`, `<leader>Sm`, `<leader>Sd`) demandent la suite via `vim.ui.input` puis lancent `project.cmd(root, { "php", "bin/console", … })`.
  - Composer `<leader>Cu/Ci/Cd/Cr` (buffer-local `php`), même mécanisme (`composer` dans le conteneur si dockerisé).
- [ ] **Step 4 : Lancer** → OK. **Step 5 : Commit** — `git commit -m "symfony: symfony-lsp, gd config vers classe et template, console et composer"`

---

### Task 5 : Twig, XML, YAML, JSON

**Files:**
- Create : `lua/manu/lang/data.lua`, `lsp/twiggy_language_server.lua`, `bin/twiggy-php`
- Modify : `lua/manu/lang/symfony.lua`, `init.lua`, `KEYMAPS.md`, `tests/symfony_spec.lua`

**Interfaces:**
- Produces : `lang/data.lua` — JSON et YAML génériques (utilisés par Docker, CI, Ansible, package.json…) : json-lsp et yaml-language-server avec schémas SchemaStore. Le plan 3 y ajoute seulement Prettier.

- [ ] **Step 1 : Compléter `tests/symfony_spec.lua`** — buffer `twig` : parser `twig`, client `twiggy_language_server` configuré (`vim.lsp.config.twiggy_language_server.settings.twiggy.framework == "symfony"`) ; `twig-cs-fixer` dans `linters_by_ft.twig`, formateur conditionnel à `.twig-cs-fixer(.dist).php` (projet sans → inchangé) ; buffer `xml` : `lemminx` activé avec `downloadExternalResources` et `resolveExternalEntities = false` ; buffer `yaml` : `yamlls` attaché, `settings.yaml.schemas` non vide (SchemaStore) ; buffer `json` : `jsonls` avec `settings.json.schemas` non vide ; `bin/twiggy-php` exécutable.
- [ ] **Step 2 : Lancer** → FAIL.
- [ ] **Step 3 : Implémenter** —
  - Twig : `lsp/twiggy_language_server.lua` et `bin/twiggy-php` copiés tels quels (le shim utilise déjà `stdpath("config")`), helpers Docker → `manu.project.docker` ; `ensure({ "twiggy-language-server", "twig-cs-fixer" })` ; Twig-CS-Fixer en lint partout, en formatage seulement avec config projet ; binaire `vendor/bin/twig-cs-fixer` préféré, Mason en repli ; parsers `twig`, `html`.
  - XML : lemminx, réglages repris de l'ancien `lua/plugins/xml.lua` (validation XSD, formatage par le LSP via `<leader>cf`).
  - `lang/data.lua` : SchemaStore.nvim (pourquoi : catalogue de schémas JSON/YAML — composer.json, package.json, docker-compose, GitLab CI…) ; `jsonls` et `yamlls` avec `schemas = require("schemastore").json.schemas()` / `.yaml.schemas()`, `yaml.schemaStore.enable = false` (SchemaStore.nvim fournit) ; parsers `json`, `jsonc`, `yaml`, `xml`.
- [ ] **Step 4 : Lancer** → OK. **Step 5 : Commit** — `git commit -m "symfony: twig, xml, yaml et json avec schémas"`

---

### Task 6 : Tests (neotest) et phpactor

**Files:**
- Create : `lua/manu/test.lua`
- Modify : `lua/manu/lang/php.lua`, `init.lua`, `KEYMAPS.md`, `tests/keymaps_spec.lua` (si neotest pose des raccourcis : non attendu)
- Test : `tests/test_debug_spec.lua` (partie tests)

**Interfaces:**
- Produces : `require("manu.test").add_adapter(adapter)` (à appeler par les fichiers de langage ; `neotest.setup` est appelé une fois, à la fin du démarrage, avec tous les adaptateurs) ; raccourcis globaux LazyVim du domaine `debug/tests` cochés au tri pour les tests, et les perso buffer-local `<leader>pta/ptn/pts/pto` (PHP). **Plan 3** : `<leader>jt…`.

- [ ] **Step 1 : Test** — `package.loaded.neotest` ; adaptateurs enregistrés contiennent `neotest-phpunit` et `neotest-pest` ; dans la fixture, `require("neotest").state.adapter_ids()` non vide après ouverture de `tests/GreeterTest.php` (`t.wait`) ; la commande PHPUnit construite pour la fixture C dockerisée commence par `docker compose exec -T php` (option `phpunit_cmd` de neotest-phpunit appelée directement) ; `<leader>pta`… présents en buffer-local `php` ; phpactor : commande `:PhpactorContextMenu` existe et `<leader>pm/pn/pE/pp/pT/pi` présents en buffer-local `php`.
- [ ] **Step 2 : Lancer** → FAIL.
- [ ] **Step 3 : Implémenter** —
  - `manu/test.lua` : neotest + nvim-nio (pourquoi : lancer/afficher les tests par fichier ou au curseur, quel que soit le framework) ; `add_adapter` ; setup différé à `VimEnter` (seule exception au « pas de chargement différé » : neotest exige tous ses adaptateurs dans un seul `setup`, et chaque langage les déclare dans son fichier).
  - PHP : neotest-phpunit, `root_files = { "phpunit.xml", "phpunit.xml.dist" }`, `phpunit_cmd` = binaire du projet (`project.bin(root, "phpunit")`, lama : `bin/phpunit`) ; projet dockerisé : `phpunit_cmd` = `bin/docker-phpunit` (nouveau, dans la config), qui reçoit racine, service et dossier conteneur, traduit les chemins des arguments (fichier de test, `--filter` intact), remplace `--log-junit=<hôte>` par un fichier sous `<racine>/var/` (dossier monté), lance PHPUnit dans le conteneur puis recopie le rapport à l'emplacement attendu par neotest ; neotest-pest (coché au tri), même mécanisme.
  - Test de `bin/docker-phpunit` : `PATH` préfixé par un faux `docker` qui enregistre ses arguments et écrit un rapport JUnit minimal ; vérifier les chemins conteneur reçus et le rapport recopié.
  - phpactor : plugin `phpactor/phpactor` (pourquoi : menu contextuel de refactoring PHP — nouvelle classe, import, transformation — que ni Intelephense ni refactoring.nvim ne couvrent) ; hook `PackChanged` (`manu.pack_hooks.register("phpactor", …)`) qui lance `composer install --no-dev -o --ignore-platform-req=ext-iconv --ignore-platform-req=ext-mbstring` dans le dossier du plugin (repris de l'ancien `build`) ; raccourcis buffer-local `<leader>pm/pn/pE/pp/pT/pi`.
  - Snippets perso buffer-local (`<leader>pv`, `<leader>pc`, `<leader>pf`, `<leader>pe`, `<leader>pr`, `<leader>ps`) repris tels quels.
- [ ] **Step 4 : Lancer** → OK. **Step 5 : Commit** — `git commit -m "tests: neotest, phpunit et pest ; phpactor et snippets php"`

---

### Task 7 : Débogage (nvim-dap, Xdebug)

**Files:**
- Create : `lua/manu/debug.lua`
- Modify : `lua/manu/lang/php.lua`, `init.lua`, `KEYMAPS.md`
- Test : `tests/test_debug_spec.lua` (partie debug)

**Interfaces:**
- Produces : `require("manu.debug").add(lang, { adapter = {…}, configurations = {…} })` ; configurations par projet lues dans `<racine>/.nvim/dap.lua` (fonction `function(dap)` ou table `{ [lang] = configs }`), rechargées sur `DirChanged` (repris tel quel). Raccourcis globaux cochés : `<leader>dB db dc da dC dg di dj dk dl do dO dP dr ds dt dw du dU de`. Perso buffer-local PHP : `<leader>pdb pdB pdc pds pdi pdo pdr pdt`.

- [ ] **Step 1 : Test** — `package.loaded.dap`, `dapui`, `persistent-breakpoints` ; `require("dap").adapters.php.command == "node"` et son script existe sous `stdpath("data")/mason/packages/php-debug-adapter` (`t.wait`) ; sans `.nvim/dap.lua`, `dap.configurations.php[1].name == "Listen for Xdebug"` et `port == 9003` ; avec une fixture `.nvim/dap.lua` renvoyant `{ php = { { name = "lama" } } }` puis `:cd` dans ce dossier → `dap.configurations.php[1].name == "lama"` ; signes `DapBreakpoint` définis ; `<leader>db` pose un point d'arrêt sur la ligne (persistant : fichier sous `stdpath("data")/nvim_checkpoints` ou équivalent du plugin) ; raccourcis globaux et buffer-local présents.
- [ ] **Step 2 : Lancer** → FAIL.
- [ ] **Step 3 : Implémenter** — repris de l'ancien `lua/plugins/php.lua` et de l'extra `dap.core` : nvim-dap (pourquoi : déboguer pas à pas), nvim-dap-ui avec les 3 dispositions perso (`<leader>du` compact, `<leader>dU` complet + console) et ouverture automatique compacte au démarrage d'une session, nvim-dap-virtual-text (valeurs inline), persistent-breakpoints.nvim (points d'arrêt conservés entre deux sessions) ; signes et `DapStoppedLine` repris tels quels ; adaptateur PHP (`ensure({ "php-debug-adapter" })`) ; `pathMappings` automatique quand le projet est dockerisé (`{ [container_root] = "${workspaceFolder}" }`) — **ajout** par rapport à l'ancienne config, qui le laissait à `.nvim/dap.lua`.
- [ ] **Step 4 : Lancer** → OK. **Step 5 : Commit** — `git commit -m "debug: nvim-dap, interface, points d'arrêt persistants et xdebug"`

---

### Task 8 : Manuel et contrôle sur lama

**Files:**
- Modify : `MANUEL.md` (sections « PHP / Symfony », « Twig, XML, YAML (config Symfony) », « Tests et debug », « Config par projet : le dossier `.nvim/` » — même ton que l'ancien manuel, sections 9, 10, 16 et 19), `KEYMAPS.md`, `README.md`.

- [ ] **Step 1 : Manuel** — reprendre les sections correspondantes de l'ancien `MANUEL.md` en retirant ce qui a changé (chemin en dur php-cs-fixer, registre Snacks), en ajoutant l'exécution dans le conteneur et le dossier `.nvim/` (`docker.lua`, `dap.lua`).
- [ ] **Step 2 : Vérifier** — chaque `<…>` cité dans le manuel existe dans `KEYMAPS.md` (même commande qu'au plan 1) ; `tests/run.sh` et `tests/first_run.sh` OK.
- [ ] **Step 2 bis : `tests/real_projects.sh <dossier>`** (hors `run.sh`, ne modifie rien dans le projet) — automatise la partie mécanique de la checklist : ouvre un contrôleur et un `services.yaml` du projet, attend Intelephense et symfony-lsp, vérifie que `gd` sur un `use App\…` ouvre le fichier, affiche `:Projet`, lance PHPStan sur un fichier et compte les diagnostics, liste les tests vus par neotest. Lancé sur lama, sa sortie est jointe au compte rendu.
- [ ] **Step 3 : Contrôle par Manu sur lama** (`nn ~/Projects/lama`) — checklist :
  - [ ] `gd` / `gr` / `K` sur une classe de `src/` ; sur une classe Symfony/Doctrine (dépend de `vendor/` sur l'hôte, cf. Review Focus) ;
  - [ ] `gd` depuis un `services.xml` d'un bundle, depuis un `services.yaml`, depuis un `{% include '@…' %}` ;
  - [ ] `<leader>Si` : index Symfony « trusted », runtime OK ;
  - [ ] enregistrer un PHP → php-cs-fixer du projet appliqué dans le conteneur ; diagnostics PHPStan ;
  - [ ] enregistrer un template Twig → rien n'est réécrit si lama n'a pas de config Twig-CS-Fixer ;
  - [ ] `<leader>ptn` sur un test PHPUnit ;
  - [ ] session Xdebug : `<leader>db`, `<leader>dc`, arrêt sur le point, valeurs inline.
- [ ] **Step 4 : Commit** — `git commit -m "doc: manuel php, symfony, tests et debug"`

---

## Raccourcis du tri non repris (à signaler à Manu)

- `php.vim` (plugin) : remplacé par Treesitter (Task 2), à confirmer.
- Raccourcis dont la cible dépend de Snacks dans l'ancienne config (aucun dans ce périmètre à la rédaction) : à relever pendant l'exécution, avec la raison.
