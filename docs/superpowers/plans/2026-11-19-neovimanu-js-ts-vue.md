# neovimanu — Plan 3 : JavaScript / TypeScript / Vue

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Travailler sur le front de lama (Vue 2.7, JS, ESLint, Jest) et sur des projets TS/Vue 3 dans `nn` : LSP (vtsls + vue_ls), ESLint corrigé à l'enregistrement, Prettier seulement si le projet l'a, CSS/SCSS/HTML, tests Jest/Vitest, débogage Node, gestion de `package.json`, Markdown linté.

**Architecture:** Un fichier `lua/manu/lang/web.lua` couvre JS, TS, JSX/TSX, Vue, CSS/SCSS, HTML (ils partagent serveurs, formateur et outils ; les séparer dupliquerait la config Prettier/ESLint). Il réutilise les modules du plan 2 : `manu.test` (adaptateurs neotest), `manu.debug` (adaptateurs DAP), `manu.project` (racine `package.json`, gestionnaire de paquets) et `lang/data.lua` (JSON/YAML, auquel il ajoute Prettier). Les commandes propres à vtsls passent par `client:exec_cmd` (remplace `LazyVim.lsp.execute`) et les actions « source » par `vim.lsp.buf.code_action({ context = { only = { … } }, apply = true })` (remplace `LazyVim.lsp.action`).

**Tech Stack:** vtsls (+ plugin `@vue/typescript-plugin`), vue-language-server (vue_ls, mode hybride), eslint-lsp, Prettier, cssls/html (vscode-langservers-extracted), markdownlint-cli2, neotest-jest, neotest-vitest, js-debug-adapter, package-info.nvim (+ nui.nvim), nvim-ts-autotag (déjà dans le socle), parsers Treesitter javascript/typescript/tsx/vue/css/scss/html/jsdoc.

**Spec:** `~/dotfiles/docs/superpowers/specs/2026-11-09-nvim-sans-lazyvim-design.md` · **Prérequis :** Plan 2 (`2026-11-19-neovimanu-php-symfony.md`), Tasks 1, 5, 6, 7 au minimum (`manu.project`, `lang/data.lua`, `manu.test`, `manu.debug`).

## Global Constraints

Celles des plans 1 et 2. En plus :

- **Formatage** : la règle du socle s'applique à **tous** les types de fichiers — Prettier seulement si le projet a une config Prettier (fichier `.prettierrc*` / `prettier.config.*`, ou clé `prettier` du `package.json`). **Changement par rapport à l'ancienne config**, où JSON, YAML et Markdown étaient formatés par Prettier partout avec un `PRETTIER_DEFAULT_CONFIG` qui pointait vers un fichier inexistant (`~/.config/nvim/prettier.config.js`) — **choix de Claude, à confirmer par Manu**.
- **YAML** : toujours 2 espaces, même quand Prettier tourne (`--config-precedence cli-override --tab-width 2 --use-tabs false`), pendant du forçage `.editorconfig` du socle.
- **ESLint** : corrections appliquées à l'enregistrement (projet sans Prettier comme lama : c'est ESLint qui formate, comme PhpStorm), **en respectant `<leader>uf`/`<leader>uF`** (l'ancienne config l'appliquait toujours).
- **Pas de formatage LSP** (vtsls, vue_ls) : ils imposeraient leur style (`lsp_format = "never"`).
- **Conteneur Node** : si `.nvim/docker.lua` déclare `node = { service, container_root }`, ESLint (commande de correction), Prettier, Jest/Vitest et npm/yarn tournent dans ce conteneur (`manu.project.cmd(root, argv, "node")`), sans repli hôte s'il est arrêté (règle du plan 2). Sans entrée `node`, `manu.project` détecte Node dans le conteneur PHP (directement ou via nvm) et l'utilise : **c'est le cas de lama** (Node 23 et yarn 3.6.4 installés par nvm dans l'image `php`), vérifié par `:Projet` (« Outils node : php → /var/app/lama, via nvm »). `node = false` force l'hôte. Les serveurs LSP (vtsls, vue_ls, eslint-lsp) restent sur l'hôte et lisent `node_modules` du projet (monté dans le conteneur, donc partagé).
- **Outils du projet d'abord** : `node_modules/.bin/<outil>` (lama : `eslint`, `jest`, `prettier`), puis Mason. Jest est lancé par `node_modules/.bin/jest` directement (pas par `npm test --`, ni par un gestionnaire de paquets à deviner).
- **`gD`** : vtsls redéfinit `gD` (« source definition ») au lieu de « déclaration ». Son `LspAttach` est créé après celui de `lsp.lua`, donc il passe en second et l'emporte ; écrit en commentaire et testé.

## Review Focus

- **Vue 2.7 (lama) avec vue_ls** : Volar demande `vueCompilerOptions.target = 2.7` dans un `tsconfig.json`/`jsconfig.json` ; lama n'en a pas, et la version 3 de vue-language-server a pu réduire le support de Vue 2. Repli prévu : `manu.mason.ensure` accepte `"nom@version"` pour figer `vue-language-server` sur la dernière 2.x, décidé au contrôle sur lama → Task 2 et Task 6.
- **Alias webpack de lama** (`resolve.alias` : `TheiaXxx/…`, `lamaAlert`…) : sans `jsconfig.json` avec `compilerOptions.paths`, vtsls ne suit pas ces imports (`gd` ne mène nulle part). Proposition à Manu : un `jsconfig.json` généré depuis `webpack.config.js` (alias + `vueCompilerOptions.target = 2.7`), soit commité dans lama, soit gardé local (ignoré via `.git/info/exclude`) — rien n'est écrit dans lama sans son accord → Task 6.
- **Projet sans `node_modules`** (ESLint du projet absent) : eslint-lsp ne doit pas inonder d'erreurs ni bloquer l'enregistrement → `tests/web_spec.lua` (Task 2).
- **Prettier absent du projet** : `:write` d'un `.ts` ne reformate pas ; présent : reformate → `tests/web_format_spec.lua` (Task 3).
- **Préfixes ambigus repris tels quels** : `<leader>jc` (template composant) est aussi le début de `<leader>jcl/jce/jcw/jci` (console.*), donc `<leader>jc` attend `timeoutlen` avant de partir. Repris quand même (règle : les raccourcis perso sont gardés, on les modifiera plus tard), **signalé à Manu**.
- **`<leader>y…` JS (yarn) et `<leader>y…` du socle** (`yn`, `yp`, `yP`, `yc`) : pas de collision de touches, mais un même groupe which-key « copier » ; le groupe est renommé « copier / yarn » dans les buffers JS → vérifié par `tests/keymaps_spec.lua`.

---

## Structure des fichiers (ajouts)

```text
lua/manu/lang/web.lua        vtsls, vue_ls, eslint, cssls, html, prettier, autotag, raccourcis <leader>j… <leader>v…
lua/manu/lang/markdown.lua   (modifié) markdownlint-cli2 en lint + formatage conditionnel
lua/manu/lang/data.lua       (modifié) Prettier sur JSON/YAML, conditionnel
.markdownlint-cli2.jsonc     repris de l'ancienne config
tests/fixtures/web/          package.json, tsconfig.json, .prettierrc, src/a.ts, src/b.ts, src/App.vue, src/a.test.ts
tests/fixtures/web-noprettier/  package.json sans prettier, src/a.js
tests/web_spec.lua  tests/web_format_spec.lua  tests/web_test_debug_spec.lua
```

---

### Task 1 : TypeScript / JavaScript — vtsls, Treesitter, raccourcis

**Files:**
- Create : `lua/manu/lang/web.lua`, `tests/web_spec.lua`, `tests/fixtures/web/` (`package.json` `{ "name": "fixture", "prettier": {} }` — sans dépendance à installer —, `tsconfig.json`, `src/a.ts` exportant `greet()`, `src/b.ts` qui l'importe)
- Modify : `init.lua` (après `lang.symfony`), `KEYMAPS.md`

**Interfaces:**
- Consumes : `manu.mason.ensure`, `manu.treesitter.install`, `manu.project.root(bufnr, { "package.json" })`.
- Produces : raccourcis buffer-local posés à l'attache de vtsls : `gD` (source definition), `gR` (références du fichier), `<leader>cM` (imports manquants), `<leader>cD` (corriger tous les diagnostics), `<leader>cV` (version TS du workspace) — LazyVim, cochés ; perso `<leader>jlo` (organiser), `<leader>jls` (trier), `<leader>jlu` (retirer inutilisés), `<leader>jlg` (source definition), `<leader>jlr` (renommer le fichier → le `<leader>cR` du socle), `<leader>jla` (imports manquants).

- [ ] **Step 1 : `tests/web_spec.lua`** — `-- args: tests/fixtures/web/src/b.ts` : filetype `typescript`, parser `typescript` ; client `vtsls` attaché (60 s) ; `gd` sur `greet` ouvre `src/a.ts` ; buffer-local : `gD` a la desc « Aller à la définition source (TS) » (et non « déclaration »), `gR`, `<leader>cM`, `<leader>cD`, `<leader>cV`, `<leader>jlo/jls/jlu/jlg/jlr/jla` ; `vim.lsp.config.vtsls.settings.typescript.inlayHints.parameterNames.enabled == "literals"` et `javascript…== "all"` (réglages perso) ; `lsp_format` jamais utilisé : `require("conform").list_formatters_to_run` pour ce buffer ne contient pas de LSP.
- [ ] **Step 2 : Lancer** → FAIL.
- [ ] **Step 3 : Implémenter** — `ensure({ "vtsls" })` ; `vim.lsp.config("vtsls", …)` : réglages de l'extra LazyVim `lang.typescript` (complete_function_calls, `vtsls.enableMoveToFileCodeAction`, `autoUseWorkspaceTsdk`, `experimental.completion.enableServerSideFuzzyMatch`, `updateImportsOnFileMove = "always"`) + inlay hints perso de l'ancien `javascript.lua` (`literals` en TS, `all` en JS) ; `vim.lsp.enable("vtsls")` ; parsers `javascript`, `typescript`, `tsx`, `jsdoc`, `css`, `scss`, `html`, `vue` ; `LspAttach` filtré sur vtsls pour les raccourcis ci-dessus (`client:exec_cmd({ command = "typescript.goToSourceDefinition", arguments = { uri, position } })` + ouverture du résultat ; `typescript.findAllFileReferences` → quickfix ; `typescript.selectTypeScriptVersion`).
- [ ] **Step 4 : Lancer** → OK ; `tests/run.sh` complet OK. **Step 5 : Commit** — `git commit -m "web: vtsls, treesitter et raccourcis typescript"`

---

### Task 2 : Vue et ESLint

**Files:**
- Modify : `lua/manu/lang/web.lua`, `KEYMAPS.md`, `tests/web_spec.lua`
- Create : `tests/fixtures/web/src/App.vue`, `tests/fixtures/web-noprettier/` (`package.json` sans Prettier, `.eslintrc.json`, `src/a.js` — sans `node_modules`)

**Interfaces:**
- Produces : `vue` dans les filetypes de vtsls avec le plugin global `@vue/typescript-plugin` (chemin : paquet Mason `vue-language-server`, `/node_modules/@vue/language-server`) ; `vue_ls` activé ; eslint-lsp avec correction à l'enregistrement conditionnée par `manu.format.enabled(buf)`.

- [ ] **Step 1 : Compléter le test** — `App.vue` : filetype `vue`, parsers `vue` + injections ; clients `vue_ls` et `vtsls` attachés ; `vim.lsp.config.vtsls.settings.vtsls.tsserver.globalPlugins[1].name == "@vue/typescript-plugin"` et `location` existe sur le disque ; buffer-local Vue perso `<leader>vc`, `<leader>vr`, `<leader>vs`, `<leader>v3` ; ESLint : `vim.lsp.config.eslint.settings.workingDirectory.mode == "auto"` ; **projet sans `node_modules`** (`web-noprettier/src/a.js`) : `:write` termine sans erreur (`v:errmsg` vide) et sans bloquer (> 3 s = échec) ; `<leader>jle` existe ; avec `vim.b.autoformat = false`, l'autocmd de correction ne demande rien au serveur (espionner `client:request`).
- [ ] **Step 2 : Lancer** → FAIL.
- [ ] **Step 3 : Implémenter** — `manu.mason.ensure` accepte `"nom@version"` (installation de cette version précise ; test ajouté à `tests/project_spec.lua` avec un paquet léger) ; `ensure({ "vue-language-server", "eslint-lsp" })` ; vue_ls et vtsls comme l'extra LazyVim `lang.vue` (sans `LazyVim.extend` : table construite à la main) ; eslint : `settings = { workingDirectory = { mode = "auto" }, format = true, lint = true }`, `BufWritePre` buffer-local posé à l'attache, qui envoie `eslint.applyAllFixes` (synchrone, 1 s max) si `manu.format.enabled(buf)` ; `<leader>jle` force la correction ; raccourcis Vue perso (`<leader>vc` actions, `<leader>vr` renommer, templates `<leader>vs`, `<leader>v3`) repris tels quels.
- [ ] **Step 4 : Lancer** → OK. **Step 5 : Commit** — `git commit -m "web: vue_ls en mode hybride et eslint à l'enregistrement"`

---

### Task 3 : Prettier conditionnel, CSS/HTML, JSON/YAML, Markdown

**Files:**
- Modify : `lua/manu/lang/web.lua`, `lua/manu/lang/data.lua`, `lua/manu/lang/markdown.lua`, `KEYMAPS.md`
- Create : `.markdownlint-cli2.jsonc` (copié de l'ancienne config), `tests/web_format_spec.lua`

**Interfaces:**
- Produces : `require("manu.lang.web").has_prettier_config(dir): boolean` (fichiers `.prettierrc*`, `prettier.config.*` ou clé `prettier` du `package.json`, en remontant) — utilisé par `data.lua` et `markdown.lua`.

- [ ] **Step 1 : `tests/web_format_spec.lua`** — dans `tests/tmp/` : projet avec `.prettierrc` (`{ "semi": false }`) : `:write` d'un `.ts` avec `;` → retirés ; d'un `.json` mal indenté → reformaté ; d'un `.yaml` indenté à 4 → 2 espaces même si `.prettierrc` dit `tabWidth: 4` ; projet sans Prettier : `.ts`, `.json`, `.yaml`, `.md` inchangés ; `has_prettier_config` vrai avec la clé `prettier` du `package.json` seule ; Markdown : `markdownlint-cli2` dans `linters_by_ft.markdown` avec `--config <stdpath(config)>/.markdownlint-cli2.jsonc` ; cssls et html activés (`vim.lsp.config.cssls`, `vim.lsp.config.html` non nuls).
- [ ] **Step 2 : Lancer** → FAIL.
- [ ] **Step 3 : Implémenter** — `ensure({ "prettier", "css-lsp", "html-lsp", "markdownlint-cli2" })` ; formateur conform `prettier` surchargé : `condition = has_prettier_config(ctx.dirname)`, `args`/`range_args` repris de l'ancien `javascript.lua` (YAML en `cli-override` 2 espaces, `prefer-file` ailleurs), **sans** `PRETTIER_DEFAULT_CONFIG` ; `formatters_by_ft` : `javascript`, `typescript`, `javascriptreact`, `typescriptreact`, `vue`, `css`, `scss`, `html`, `json`, `jsonc`, `yaml`, `markdown` ; Markdown : Prettier puis `markdownlint-cli2 --fix` (formateur `stdin = false`), conditionnés comme Prettier (markdownlint seul si le projet a une config markdownlint, sinon rien) ; lint markdownlint-cli2 toujours actif avec la config de `stdpath("config")` ; raccourcis Markdown perso buffer-local `<leader>mf` (formater), `<leader>ml` (linter), `<leader>mc` (formater puis linter), `<leader>ma` (actions de code).
- [ ] **Step 4 : Lancer** → OK. **Step 5 : Commit** — `git commit -m "format: prettier conditionnel pour le web, json, yaml et markdown"`

---

### Task 4 : Tests (Jest, Vitest) et débogage Node

**Files:**
- Modify : `lua/manu/lang/web.lua`, `KEYMAPS.md`
- Create : `tests/web_test_debug_spec.lua`, `tests/fixtures/web/src/a.test.ts`

**Interfaces:**
- Consumes : `manu.test.add_adapter`, `manu.debug.add`, `manu.project.root`.
- Produces : commande Jest = `node_modules/.bin/jest` du projet (dans le conteneur Node s'il est déclaré) — l'ancienne config forçait `npm test --`, qui passait par le script `test` du `package.json`. Gestionnaire de paquets détecté (`yarn.lock` → yarn, `pnpm-lock.yaml` → pnpm, sinon npm) seulement pour les raccourcis npm/yarn de la Task 5.

- [ ] **Step 1 : Test** — adaptateurs `neotest-jest` et `neotest-vitest` enregistrés ; `jestCommand` pour la fixture = `<racine>/node_modules/.bin/jest` quand il existe (faux exécutable créé par le test), et passe par `docker compose exec -T node` quand `.nvim/docker.lua` déclare `node` ; `dap.adapters["pwa-node"].executable.args[1]` existe sous le paquet Mason `js-debug-adapter` (`t.wait`) ; `dap.configurations.typescript` contient « Launch Node.js Program », « Attach to Node.js Process », « Debug Jest Tests » ; buffer-local JS/TS/Vue : `<leader>jta/jtn/jts/jto/jtw` (tests) et `<leader>jdb/jdc/jds/jdi/jdo/jdr/jdl` (debug).
- [ ] **Step 2 : Lancer** → FAIL.
- [ ] **Step 3 : Implémenter** — repris de l'ancien `javascript.lua` et `js-keymaps.lua` : neotest-jest (`jestConfigFile` trouvé en remontant, `env = { CI = true }`, `cwd` = racine `package.json`), neotest-vitest (`filter_dir` sans `node_modules`) ; `ensure({ "js-debug-adapter" })` ; adaptateurs `pwa-node`, `pwa-chrome`, `pwa-msedge`, `node-terminal`, `pwa-extensionHost` et les 3 configurations, pour `javascript`, `typescript` et `vue`.
- [ ] **Step 4 : Lancer** → OK. **Step 5 : Commit** — `git commit -m "web: tests jest et vitest, débogage node"`

---

### Task 5 : `package.json`, npm/yarn, snippets

**Files:**
- Modify : `lua/manu/lang/web.lua`, `lua/manu/ui.lua` (groupes which-key `<leader>j`, `<leader>v`, `<leader>m`), `KEYMAPS.md`

- [ ] **Step 1 : Test (dans `web_spec.lua`)** — buffer `package.json` : package-info chargé, buffer-local `<leader>jps/jpc/jpt/jpu/jpd/jpi/jpv` ; buffer JS/TS/Vue : `<leader>jni/jnr/jnt/jnb/jnd`, `<leader>yi/yr/yt/yb/yd`, `<leader>jc/jf/ja/jtc/jti`, `<leader>jcl/jce/jcw/jci` ; les commandes npm/yarn passent par un terminal toggleterm à la racine du `package.json` (vérifier la commande construite, sans l'exécuter) ; `tests/run.sh keymaps` OK.
- [ ] **Step 2 : Lancer** → FAIL.
- [ ] **Step 3 : Implémenter** — package-info.nvim + nui.nvim (pourquoi : versions installées/dernières en ligne dans `package.json`, mise à jour sans quitter l'éditeur) avec les couleurs/icônes perso ; npm/yarn : `:!npm …` remplacé par le terminal flottant (même raison qu'au plan 2 : `:!` bloque l'éditeur) ; snippets et console.* repris tels quels (cf. Review Focus sur `<leader>jc`).
- [ ] **Step 4 : Lancer** → OK. **Step 5 : Commit** — `git commit -m "web: package-info, npm et yarn, snippets"`

---

### Task 6 : Manuel et contrôle sur lama

**Files:**
- Modify : `MANUEL.md` (section « JavaScript / TypeScript / Vue », formatage mis à jour), `KEYMAPS.md`, `README.md`

- [ ] **Step 1 : Manuel** — reprendre la section 11 de l'ancien `MANUEL.md`, tableau de formatage du socle complété (Prettier conditionnel partout, ESLint à l'enregistrement, YAML 2 espaces, Markdown).
- [ ] **Step 2 : Vérifier** — raccourcis cités présents dans `KEYMAPS.md` ; `tests/run.sh` et `tests/first_run.sh` OK.
- [ ] **Step 3 : Contrôle par Manu sur lama** (`nn ~/Projects/lama`) — checklist :
  - [ ] un `.vue` de `vue/components/` : complétion, `gd` vers un composant importé, diagnostics ESLint (sinon : `jsconfig.json` avec `vueCompilerOptions.target = 2.7`, à décider) ;
  - [ ] enregistrer un `.js`/`.vue` : corrections ESLint appliquées, pas de Prettier (lama n'en a pas) ;
  - [ ] `<leader>jtn` sur un test Jest ;
  - [ ] un projet TS/Vue 3 avec Prettier : formatage à l'enregistrement ;
  - [ ] `package.json` : versions affichées.
- [ ] **Step 4 : Commit** — `git commit -m "doc: manuel javascript, typescript et vue"`

---

## Changements de comportement à signaler à Manu

- Prettier n'est plus appliqué partout sur JSON/YAML/Markdown : seulement si le projet a une config Prettier.
- ESLint ne corrige plus à l'enregistrement quand `<leader>uf`/`<leader>uF` a coupé le formatage.
- Jest via `node_modules/.bin/jest` du projet au lieu de `npm test --`.
- Outils JS dans le conteneur Node quand le projet en déclare un (pas le cas de lama).
- npm/yarn/console Symfony dans le terminal flottant au lieu de `:!`.
