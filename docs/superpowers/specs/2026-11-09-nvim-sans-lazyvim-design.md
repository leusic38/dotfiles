# Config Neovim sans LazyVim — conception

Date : 2026-11-09
Config actuelle : `~/dotfiles/nvim/.config/nvim` (LazyVim, dépôt git propre, branche `with-lazyvim`)

## Intention

Manu veut **maîtriser sa config et savoir ce qui se passe**. Aujourd'hui, une
grande partie du comportement vient de LazyVim sans avoir été écrite par lui :
une centaine de raccourcis, des options, des autocmds, des extras de langage.
Cela produit des conflits difficiles à diagnostiquer, par exemple :

- l'extra fzf de LazyVim reprenait `<leader>gd` (Diffview) dès le chargement de
  fzf-lua (contourné dans `lua/plugins/fzf.lua`) ;
- le `gd` Symfony a dû passer par le registre de raccourcis de Snacks, parce que
  LazyVim réapplique son `gd` à chaque `LspAttach`.

**Réussite** = chaque raccourci, option, autocmd et plugin actif est déclaré à un
seul endroit, dans un fichier écrit par Manu, avec la raison de sa présence. Un
conflit de raccourci est visible (which-key `:checkhealth`) au lieu d'être
silencieux.

## Objectifs

- Une config autonome, sans LazyVim ni lazy.nvim, sur **Neovim 0.12** (installé : 0.12.6).
- Reprendre **tout ce qui sert vraiment** dans la config LazyVim, pas plus.
- Garder la mémoire musculaire : **mêmes touches que LazyVim, mais seulement
  celles que Manu utilise**.
- Un modèle uniforme : un fichier par langage, qui déclare serveur(s) LSP,
  formateur(s), linter(s), adaptateurs de test/debug et raccourcis.
- Documentation tenue au fil de l'eau : `KEYMAPS.md` (référence unique des
  raccourcis) et un manuel réécrit.

## Non-objectifs

- Démarrage ultra-rapide : **quelques centaines de ms sont acceptables**. La
  simplicité prime sur le chargement à la demande.
- Support Laravel dédié : pas maintenant. Le module PHP doit seulement pouvoir
  l'accueillir plus tard (détection du framework comme pour Symfony).
- Reproduire l'écran d'accueil, noice, les notifications en pop-up.

## Anti-objectifs (ce qui serait un échec même si ça marche)

- Un raccourci défini à deux endroits, ou redéfini par un plugin sans que ce
  soit écrit dans la config.
- Une couche d'abstraction maison qui recrée un « mini-LazyVim » (DSL de specs,
  imports magiques) : la config doit se lire comme du Lua exécuté dans l'ordre.
- Casser l'outil de travail quotidien pendant la migration.

## Contraintes et décisions prises avec Manu

### Socle

- **Gestionnaire de plugins : `vim.pack`** (natif 0.12), lockfile
  `nvim-pack-lock.json` commité. Pas de chargement à la demande (sauf exception
  justifiée et écrite).
- **Natif d'abord** : `vim.lsp.config` / `vim.lsp.enable` + dossier `lsp/`,
  raccourcis LSP natifs (`grn`, `gra`, `grr`, `gri`, `K`, `[d`/`]d`),
  commentaires `gc`, `vim.snippet`. Un plugin n'est ajouté que là où le natif ne
  suffit pas.
- **Raccourcis** : mêmes touches que LazyVim, uniquement celles utilisées. Un
  raccourci = une déclaration + une ligne dans `KEYMAPS.md`. Les raccourcis
  natifs qui font le travail restent tels quels.

### Priorités de langages

| Niveau | Langages / outils |
|---|---|
| **Cœur (quotidien)** | PHP (Symfony, Laravel plus tard), JS/TS/Vue, SQL/PostgreSQL, Docker |
| **À-côtés (occasionnel)** | Kotlin/Java, Terraform, Ansible, C (dusk) |

### Interface

- **Garder** : barre de statut, which-key, bufferline (liste des buffers + onglets
  de worktree dans son coin), icônes, Catppuccin avec bascule mocha/latte selon
  `~/.config/theme-mode`.
- **Diagnostics en fin de ligne** (virtual text).
- **Bordures arrondies** partout (`vim.o.winborder = "rounded"`).
- **Fenêtres flottantes** : Oil en flottant (`<leader>e`), terminal flottant,
  lazygit / lazydocker en flottant.
- **Supprimer** : écran d'accueil, noice, notifications en pop-up, neo-tree.

### IA

- **sidekick.nvim + Claude** est l'outil central, avec `lua/config/agent.lua` et
  `lua/config/worktree.lua` (un agent par worktree, sessions tmux).

### C (dusk)

Projet : `~/Repo/mySuckless/dusk` (fork de dwm ; aussi `my-st`,
`my-dmenu-flexipatch`, `my-slock-flexipatch`).

- clangd. `dusk.c` inclut `lib/include.c` (unité de compilation unique), donc
  les `lib/*.c` ne compilent pas seuls : il faut un `compile_commands.json`
  (`bear -- make`, bear à installer) et probablement un `.clangd` pour les
  fichiers de `lib/`.
- **Pas de formatage à la sauvegarde sauf si le projet a un `.clang-format`**
  (style suckless à préserver), même règle que Prettier et Twig-CS-Fixer.
- `make` depuis Neovim avec erreurs dans la quickfix ; debug via codelldb.

## Inventaire de départ (config LazyVim)

### À reprendre presque tel quel (écrit par Manu)

| Fichier | Dépendance LazyVim / Snacks à retirer |
|---|---|
| `lsp/symfony_lsp.lua`, `lsp/twiggy_language_server.lua`, `bin/twiggy-php` | aucune |
| `lua/config/symfony-goto.lua` | enregistrement de `gd` via le registre Snacks → simple `vim.keymap.set` buffer-local |
| `lua/config/dbeaver.lua`, `lua/config/agent.lua` | aucune |
| `lua/config/worktree.lua` | `Snacks.picker.pick` → fzf-lua |
| `lua/config/*-keymaps.lua` | à vérifier fichier par fichier |
| `lua/config/autocmds.lua` (filtres Intelephense, chargement des keymaps par ft) | aucune |
| `lua/plugins/javascript.lua` | `LazyVim.lsp.action` / `LazyVim.lsp.execute` (5 appels) → `vim.lsp.buf.code_action` / `client:exec_cmd` |
| `lua/plugins/docker.lua` | `Snacks.terminal`, `LazyVim.root` |

Les fichiers `lua/plugins/*.lua` contiennent la configuration métier (serveurs,
formateurs, linters, adaptateurs) à transposer ; leur forme (specs lazy.nvim,
`opts` fusionnées avec celles de LazyVim) disparaît.

### Fourni en silence par LazyVim (à refaire ou abandonner)

- Options, autocmds par défaut, ~100 raccourcis.
- Branchement Mason ↔ LSP, formatage à la sauvegarde avec bascule `<leader>uf`.
- Extras de langage : php (intelephense via `vim.g.lazyvim_php_lsp`), typescript
  (vtsls), vue (vue_ls), java (jdtls), kotlin, json + SchemaStore, yaml, sql,
  markdown, ansible, docker, git, dap.core.
- Plugins d'édition : blink.cmp + friendly-snippets, flash, mini.ai, mini.pairs,
  ts-comments, todo-comments, trouble, grug-far, persistence, gitsigns.

### Redondances / code mort à ne pas reprendre

- Trois sélecteurs (fzf-lua, Telescope via dépendances, Snacks picker).
- Deux explorateurs (Oil, neo-tree).
- Trois outils IA (codeium, claude-ai.nvim, sidekick).
- Dans `terraform.lua` : `nvim-cmp` déclaré alors que la complétion est blink,
  `syntastic` en dépendance, `yaml-companion` configuré mais non installé.
- `tokyonight` installé mais inutilisé.

## Emplacement et versionnement (décidé avec Manu)

- La nouvelle config est une **branche orpheline `sans-lazyvim`** du dépôt
  `nvim-config` (`git@github.com:leusic38/nvim-config.git`, aujourd'hui sous-module
  `nvim/.config/nvim` des dotfiles), sortie via **`git worktree`** dans
  `~/dotfiles/neovimanu/.config/neovimanu` et lancée avec
  `NVIM_APPNAME=neovimanu` (+ alias shell).
- Côté dotfiles : l'ancienne tentative `neovimanu/` est retirée du suivi (elle
  reste dans l'historique) et le dossier est ignoré, puisque c'est `nvim-config`
  qui le versionne. Le lien stow `~/.config/neovimanu` est à vérifier/créer.
- **Bascule** : `main` de `nvim-config` passe sur `sans-lazyvim`, `with-lazyvim`
  reste en archive. `~/.config/nvim` et le sous-module ne bougent pas.
  `stdpath("data")` passe de `neovimanu` à `nvim` : Mason à réinstaller, requêtes
  dadbod sauvegardées et points d'arrêt persistants à copier une fois.
- Aucun chemin `~/.config/nvim` en dur dans la nouvelle config : passer par
  `vim.fn.stdpath("config")` (ex. `PRETTIER_DEFAULT_CONFIG` de `javascript.lua`).

## Méthode de migration

1. **Tri** (avant tout code) : extraire de la config actuelle la liste de tous
   les raccourcis actifs (`nvim_get_keymap`, avec provenance LazyVim / plugin /
   perso) et des plugins, dans une checklist markdown du dépôt ; Manu coche ce
   qu'il garde. Les raccourcis natifs 0.12 (`grr`, `gra`, `grn`, `gri`…)
   existent de toute façon ; les raccourcis LazyVim cochés (`<leader>ca`, `gr`,
   `gd`…) s'y ajoutent en pointant vers la même action.
2. **Socle** : options, `vim.pack`, LSP natif + Mason, Treesitter, complétion,
   sélecteur, Oil, Git, terminal, formatage/lint, interface, which-key — avec
   les raccourcis cochés.
3. **PHP / Symfony** (Intelephense, symfony_lsp, twiggy, lemminx, yaml-ls,
   php-cs-fixer, PHPStan, twig-cs-fixer, PHPUnit/Pest, Xdebug, phpactor).
4. **JS / TS / Vue** (vtsls, vue_ls, ESLint LSP, Prettier conditionnel, Jest/Vitest).
5. **SQL** (dadbod, dadbod-ui, completion, sqlfluff postgres, DBeaver).
6. **Docker** (lazydocker `<leader>od`, dockerls, compose LS, hadolint).
7. **Bascule** : la nouvelle config devient la config par défaut, une fois
   passée la condition ci-dessous.
8. **À-côtés**, au fil de l'eau : Kotlin/Java, Terraform, Ansible, C (dusk),
   Laravel le moment venu.

La config actuelle reste l'outil de travail jusqu'à l'étape 7 ; la nouvelle se
lance en parallèle via `NVIM_APPNAME`.

Règles tenues à chaque étape : chaque plugin a sa raison d'être en commentaire
dans son fichier ; chaque raccourci est déclaré une fois et ajouté à
`KEYMAPS.md` ; le manuel est mis à jour.

**Condition de bascule** : une semaine d'usage quotidien sur lama avec
`neovimanu`, et une checklist validée — projet Symfony dockerisé (LSP, `gd`
config→classe, twiggy), projet Vue (vtsls/vue_ls, ESLint, Prettier), requête SQL
via une connexion DBeaver, session Xdebug, lazydocker, agent sidekick dans un
worktree.

## Formatage PHP

PHP CS Fixer suit la même règle que Prettier : il utilise le
`.php-cs-fixer.php` / `.php-cs-fixer.dist.php` du projet s'il existe, sinon il ne
formate pas. Le chemin en dur vers la config de lama disparaît (lama a sa
propre config, rien ne change pour lui).

## Choix faits par Claude (Manu peut les contester)

- **Ordre** : le tri passe avant le socle. **Condition de bascule** : celle
  décrite plus haut.
- **`nvimtrainer`** (plugin local) et la config markdown passent par le tri.
- Les fichiers non commités de la config actuelle (`agent.lua`, `worktree.lua`,
  `sidekick.lua`, `docker.lua`) sont repris tels qu'ils sont sur disque.

- **Sélecteur unique : fzf-lua** (déjà configuré, autonome). Telescope et Snacks
  disparaissent ; lazygit/lazydocker passent par toggleterm.
- **claude-ai.nvim et codeium abandonnés**, sidekick couvrant le besoin IA.
- **Outils repris par défaut puis soumis au tri de l'étape 2** : lazygit,
  diffview, gitsigns, nvim-dap (+ ui, virtual text, persistent-breakpoints),
  neotest (phpunit, pest, jest, vitest), dadbod, kulala, flash, grug-far,
  trouble, todo-comments, mini.ai, mini.pairs, refactoring.nvim, package-info.
- **Lancement en parallèle** via `NVIM_APPNAME` et un alias shell.

## Laissé au constructeur

- Arborescence exacte des fichiers (tant que : un fichier par langage, socle
  séparé, `lsp/` pour les surcharges de serveurs).
- Barre de statut : lualine ou `statusline` native, selon ce qui reste le plus
  lisible.
- Icônes : nvim-web-devicons ou mini.icons, un seul des deux.
- Complétion : blink.cmp ou complétion LSP native, en vérifiant que dadbod et
  les snippets restent couverts.
- Gestion des étapes de build des plugins (Treesitter, blink) via `PackChanged`.
