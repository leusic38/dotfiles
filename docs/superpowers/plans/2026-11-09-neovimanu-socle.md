# neovimanu — Plan 1 : dépôt, tri et socle

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Une config Neovim 0.12 sans LazyVim, `NVIM_APPNAME=neovimanu`, utilisable au quotidien pour l'édition générale (Lua, navigation, Git, terminal, IA), où chaque raccourci est déclaré une fois, par la config, et documenté.

**Architecture:** `init.lua` charge dans l'ordre des modules `lua/manu/*.lua` ; chaque module appelle lui-même `vim.pack.add()` pour ses plugins puis les configure — pas de DSL, pas d'import magique. Un langage = un fichier `lua/manu/lang/<lang>.lua` qui active ses serveurs (`vim.lsp.enable`), ajoute ses formateurs/linters aux tables de conform/nvim-lint et installe ses outils via Mason. Des tests headless gardent deux invariants : aucun raccourci global ne vient d'ailleurs que de la config ou du runtime Neovim, et `KEYMAPS.md` correspond exactement aux raccourcis déclarés.

**Tech Stack:** Neovim 0.12.6, `vim.pack`, LSP natif + nvim-lspconfig (configs serveurs) + mason.nvim, nvim-treesitter, blink.cmp, conform.nvim, nvim-lint, fzf-lua, oil.nvim, toggleterm.nvim, gitsigns, diffview, lualine, bufferline, which-key, catppuccin, nvim-web-devicons, sidekick.nvim.

**Spec:** `~/dotfiles/docs/superpowers/specs/2026-11-09-nvim-sans-lazyvim-design.md`

**Suite (plans séparés, rédigés une fois ce socle en place) :** Plan 2 PHP/Symfony, Plan 3 JS/TS/Vue, Plan 4 SQL, Plan 5 Docker (LSP/lint), Plan 6 bascule, puis à-côtés (Kotlin/Java, Terraform, Ansible, C/dusk, Laravel).

## Global Constraints

- Neovim **0.12** ; gestionnaire **`vim.pack`** uniquement (ni lazy.nvim ni LazyVim) ; lockfile `nvim-pack-lock.json` commité.
- **Pas de chargement à la demande** ; démarrage de quelques centaines de ms accepté.
- **Natif d'abord** : `vim.lsp.config`/`vim.lsp.enable`, dossier `lsp/`, raccourcis natifs `grn`/`gra`/`grr`/`gri`/`K`/`[d`/`]d`, `gc`, `vim.snippet`.
- **Raccourcis** : mêmes touches que LazyVim, **uniquement celles cochées dans `docs/tri.md`** ; chacune déclarée une fois, avec `desc`, et listée dans `KEYMAPS.md`.
- **Formatage à la sauvegarde seulement si le projet a la config du formateur** (règle Prettier/Twig-CS-Fixer/clang-format/php-cs-fixer, étendue ici à stylua — choix de Claude).
- **Interface** : barre de statut, which-key, bufferline, icônes, Catppuccin mocha/latte selon `~/.config/theme-mode` (`dark`/`light`), diagnostics en fin de ligne, `winborder = "rounded"`, Oil et terminal en flottant. Pas d'écran d'accueil, pas de noice, pas de notifications en pop-up, pas de neo-tree.
- **Sélecteur unique : fzf-lua.** Ni Telescope ni Snacks.
- **IA : sidekick.nvim + Claude** ; ni claude-ai.nvim ni codeium.
- **Aucun chemin `~/.config/nvim` ou `~/.config/neovimanu` en dur** : `vim.fn.stdpath("config")`.
- Chaque fichier qui ajoute un plugin dit en commentaire **pourquoi** il est là.
- La config actuelle (`~/dotfiles/nvim/.config/nvim`, branche `with-lazyvim`) n'est **jamais modifiée** par ce plan.
- Messages de commit en français, à l'image de l'historique (`domaine: verbe à l'infinitif …`).

## Review Focus

- **Premier lancement sur un `stdpath("data")` vide** : tous les plugins s'installent sans question bloquante et un second lancement démarre sans erreur → test `tests/first_run.sh` (Task 4).
- **`~/.config/theme-mode` absent ou illisible** : thème mocha, pas d'erreur → assertion dans `tests/ui_spec.lua` (Task 4).
- **Fichier passé en argument (`nvim foo.lua`)** : le LSP s'attache et les raccourcis LSP du buffer existent malgré l'ordre de démarrage → `tests/lsp_spec.lua` ouvre le fichier via `argv` (Task 5).
- **Projet sans config de formateur** : la sauvegarde ne modifie pas le fichier ; formatage coupé par `<leader>uf` : idem → `tests/format_spec.lua` (Task 6).
- **Un plugin pose un raccourci global non déclaré** (par défaut, à la mise à jour) : le test d'origine échoue en nommant le plugin et la touche → `tests/keymaps_spec.lua` (Task 3), rejoué par chaque tâche suivante.

---

## Structure des fichiers (worktree `~/dotfiles/neovimanu/.config/neovimanu`)

```text
init.lua                  ordre de chargement, rien d'autre
nvim-pack-lock.json       généré par vim.pack, commité
lua/manu/options.lua      options + leader
lua/manu/autocmds.lua     autocmds généraux
lua/manu/keymaps.lua      raccourcis généraux (fenêtres, buffers, édition, toggles)
lua/manu/pack_hooks.lua   PackChanged : builds (TSUpdate…)
lua/manu/mason.lua        ensure(pkgs) : installe les outils Mason manquants
lua/manu/ui.lua           catppuccin, devicons, lualine, bufferline, which-key
lua/manu/treesitter.lua
lua/manu/lsp.lua          mason setup, diagnostics, LspAttach (raccourcis LSP)
lua/manu/completion.lua   blink.cmp
lua/manu/format.lua       conform + format à la sauvegarde + <leader>uf
lua/manu/lint.lua         nvim-lint
lua/manu/picker.lua       fzf-lua
lua/manu/files.lua        oil
lua/manu/terminal.lua     toggleterm, lazygit/lazydocker flottants
lua/manu/git.lua          gitsigns, diffview
lua/manu/editing.lua      outils d'édition cochés au tri (flash, mini.ai…)
lua/manu/ai.lua           sidekick + agent/worktree
lua/manu/agent.lua        repris de lua/config/agent.lua
lua/manu/worktree.lua     repris de lua/config/worktree.lua (fzf-lua)
lua/manu/lang/lua.lua     premier langage, modèle des suivants
tests/helpers.lua         assertions, attente, sortie avec code retour
tests/run.sh              lance tous les *_spec.lua
tests/first_run.sh        premier lancement sur data vide
tests/*_spec.lua
tools/inventaire.lua      extraction des raccourcis/plugins de l'ancienne config
docs/tri.md               checklist cochée par Manu
KEYMAPS.md  MANUEL.md  README.md
```

Le module `lua/manu/` (et non `lua/config/`) évite toute confusion avec l'ancienne config pendant la cohabitation.

---

### Task 1 : Dépôt, branche, lancement en parallèle et banc de test

**Files:**
- Modify: `~/dotfiles/.gitignore` (ajout `neovimanu/.config/neovimanu/`)
- Supprimer du suivi dotfiles : `~/dotfiles/neovimanu/.config/neovimanu/**` (reste dans l'historique)
- Create (worktree) : `init.lua`, `tests/helpers.lua`, `tests/run.sh`, `tests/smoke_spec.lua`, `README.md`, `.gitignore`
- Modify : fichier d'alias zsh des dotfiles (le trouver avec `grep -rln '^alias' ~/dotfiles/zsh`)

**Interfaces:**
- Produces : `tests/helpers.lua` → `local t = require("helpers")` (chargé via `package.path` relatif au dossier `tests/`) avec
  `t.ok(cond: boolean, msg: string)`, `t.eq(actual: any, expected: any, msg: string)`,
  `t.wait(cond: fun(): boolean, ms?: integer = 10000): boolean`,
  `t.finish()` (écrit le bilan sur stdout, quitte par `qa!` si 0 échec, sinon `cquit 1`).
- Produces : `tests/run.sh` — exécute chaque `tests/*_spec.lua` par `NVIM_APPNAME=neovimanu nvim --headless -c "luafile <spec>"`, affiche OK/FAIL par fichier, code retour ≠ 0 si un échoue. Accepte un argument optionnel (motif de nom) pour ne lancer qu'un spec. Si la première ligne d'un spec est `-- args: <fichiers>`, ces fichiers sont passés à nvim en argument (`nvim --headless <fichiers> -c "luafile <spec>"`).

- [ ] **Step 1 : Vérifier que l'ancienne tentative est dans l'historique dotfiles avant de la retirer**

Run : `git -C ~/dotfiles log --oneline -1 -- neovimanu/.config/neovimanu/init.lua`
Expected : un commit (ex. `f9ed8e9`). Si vide : s'arrêter et prévenir Manu.

- [ ] **Step 2 : Demander à Manu la confirmation de supprimer** `~/dotfiles/neovimanu/.config/neovimanu/` (fichiers suivis), ainsi que `~/.local/share/neovimanu`, `~/.local/state/neovimanu`, `~/.cache/neovimanu` (plugins lazy.nvim de l'ancienne tentative). Ne rien supprimer sans son accord.

- [ ] **Step 3 : Retirer du suivi dotfiles et ignorer**

```bash
cd ~/dotfiles
git rm -r -q neovimanu/.config/neovimanu
printf '\n# neovimanu : worktree de nvim-config (branche sans-lazyvim), versionné là-bas\nneovimanu/.config/neovimanu/\n' >> .gitignore
rm -rf ~/.local/share/neovimanu ~/.local/state/neovimanu ~/.cache/neovimanu
```

- [ ] **Step 4 : Créer la branche orpheline en worktree**

```bash
git -C ~/dotfiles/nvim/.config/nvim worktree add --orphan -b sans-lazyvim ~/dotfiles/neovimanu/.config/neovimanu
```
Vérifier : `readlink -f ~/.config/neovimanu` = `/home/manu/dotfiles/neovimanu/.config/neovimanu` (lien stow existant ; sinon `cd ~/dotfiles && stow -t ~ neovimanu`).

- [ ] **Step 5 : Écrire `tests/helpers.lua`, `tests/run.sh` et `tests/smoke_spec.lua`**

`smoke_spec.lua` : `t.eq(vim.fn.has("nvim-0.12"), 1, "nvim 0.12")`, `t.ok(vim.fn.stdpath("config"):match("neovimanu$"), "appname neovimanu")`, `t.eq(#vim.v.errmsg, 0, "aucune erreur au démarrage")`.

- [ ] **Step 6 : Lancer, vérifier l'échec**

Run : `cd ~/dotfiles/neovimanu/.config/neovimanu && tests/run.sh`
Expected : FAIL `smoke_spec.lua` (pas d'`init.lua`, mais l'appname est bon) — ou PASS partiel ; noter le résultat.

- [ ] **Step 7 : Écrire `init.lua` minimal** (commentaire d'en-tête : rôle du fichier, ordre de chargement à venir) et `.gitignore` du worktree (`/tests/tmp/`).

- [ ] **Step 8 : Relancer** — Expected : `smoke_spec.lua OK`, code retour 0.

- [ ] **Step 9 : Alias** `alias nn='NVIM_APPNAME=neovimanu nvim'` dans le fichier d'alias zsh trouvé. Vérifier : `zsh -ic 'type nn'`.

- [ ] **Step 10 : Vérifier que l'ancienne config démarre toujours** — `nvim --headless +qa; echo $?` → `0`.

- [ ] **Step 11 : README.md** — lancer (`nn`), lancer les tests (`tests/run.sh`), mettre à jour les plugins (`:lua vim.pack.update()` puis `:write`), règle « un raccourci = une déclaration + KEYMAPS.md ».

- [ ] **Step 12 : Commits**

```bash
cd ~/dotfiles/neovimanu/.config/neovimanu
git add -A && git commit -m "init: squelette neovimanu et banc de test headless"
cd ~/dotfiles && git add .gitignore neovimanu zsh && git commit -m "neovimanu: confier le dossier au worktree de nvim-config"
```
Ne pas pousser sans accord.

---

### Task 2 : Inventaire et tri (étape humaine)

**Files:**
- Create : `tools/inventaire.lua`, `docs/tri.md` (généré puis coché par Manu)

**Interfaces:**
- Consumes : l'ancienne config, lancée avec l'appname par défaut (`nvim --headless -c "luafile tools/inventaire.lua"` depuis le worktree).
- Produces : `docs/tri.md`, format consommé par toutes les tâches suivantes :

```markdown
## Raccourcis — <domaine>
| ✔ | Mode | Touche | Description | Origine |
|---|------|--------|-------------|---------|
| [ ] | n | `<leader>gg` | Lazygit (Root Dir) | LazyVim |
| [x] | n | `<leader>od` | Lazydocker (conteneurs) | perso |

## Plugins
| ✔ | Plugin | Origine | Rôle |
|---|--------|---------|------|
| [ ] | flash.nvim | LazyVim (cœur) | sauts rapides |
```
Domaines : `fenêtres`, `buffers`, `fichiers`, `recherche`, `code/LSP`, `git`, `terminal`, `ui/toggles`, `édition`, `debug/tests`, `IA`, `langages`, `autres`. Origine ∈ `LazyVim`, `LazyVim (LSP)`, `LazyVim (extra <nom>)`, `plugin <nom>`, `perso`.

- [ ] **Step 1 : Écrire `tools/inventaire.lua`**

Le script, exécuté dans l'ancienne config :
1. déclenche `User VeryLazy` (`nvim_exec_autocmds`) et attend 1,5 s (`vim.defer_fn`) que LazyVim pose ses raccourcis ;
2. parcourt `nvim_get_keymap(mode)` pour `n`, `x`, `o`, `i`, `t` ; ignore les `<Plug>` et les raccourcis du runtime Neovim ;
3. origine : `debug.getinfo(map.callback, "S").source` si callback ; sinon `nvim_exec2("verbose " .. mode .. "map " .. lhs, {output=true})` (« Last set from ») ; si la source est `lazy/core/handler/keys.lua` (stub de lazy.nvim), retrouver le plugin propriétaire dans `require("lazy.core.config").plugins[*]._.handlers.keys` ;
4. classe `perso` si la source est sous `stdpath("config")` **ou** si la touche apparaît littéralement dans un fichier de `stdpath("config") .. "/lua"` (cas des `keys = {…}` perso de lazy.nvim) ; `LazyVim` si sous `.../LazyVim/` (extra : nom du fichier sous `extras/`) ;
5. ajoute les raccourcis LSP de `require("lazyvim.plugins.lsp.keymaps").get()` avec l'origine `LazyVim (LSP)` ;
6. plugins : `require("lazy.core.config").plugins` ; origine `perso` si un fichier de `lua/plugins/` le nomme, sinon `LazyVim (cœur)` / `LazyVim (extra <nom>)` d'après `lazyvim.json` ;
7. pré-coche `[x]` les lignes `perso`, `[ ]` les autres ; écrit `docs/tri.md` à l'emplacement du worktree (chemin passé par `vim.g.inventaire_out`).

- [ ] **Step 2 : Lancer**

Run : `cd ~/dotfiles/neovimanu/.config/neovimanu && nvim --headless -c "lua vim.g.inventaire_out='$PWD/docs/tri.md'" -c "luafile tools/inventaire.lua"`

- [ ] **Step 3 : Vérifier le contenu**

```bash
grep -c '^| \[' docs/tri.md                      # ≥ 250 lignes cochables
grep -F '`<leader>gg`' docs/tri.md | grep -F 'LazyVim'
grep -F '`<leader>od`' docs/tri.md | grep -F '[x]'
grep -F '`<leader>ca`' docs/tri.md | grep -F 'LazyVim (LSP)'
grep -F '| neo-tree.nvim' docs/tri.md
```
Expected : chaque commande trouve sa ligne. Corriger le script sinon.

- [ ] **Step 4 : Commit** — `git add tools docs && git commit -m "tri: inventaire des raccourcis et plugins de la config LazyVim"`

- [ ] **Step 5 : ARRÊT — Manu coche `docs/tri.md`.** Lui signaler les doublons natifs (`gr`↔`grr`, `<leader>ca`↔`gra`, `<leader>cr`↔`grn`, `gI`↔`gri`) : les cocher les ajoute en alias, ne pas les cocher garde seulement le natif. Ne pas commencer la Task 3 avant son retour.

- [ ] **Step 6 : Commit du tri** — `git commit -am "tri: choix des raccourcis et plugins conservés"`

---

### Task 3 : Options, autocmds, raccourcis généraux et gardes-fous

**Files:**
- Create : `lua/manu/options.lua`, `lua/manu/autocmds.lua`, `lua/manu/keymaps.lua`, `KEYMAPS.md`
- Modify : `init.lua`
- Test : `tests/options_spec.lua`, `tests/keymaps_spec.lua`

**Interfaces:**
- Produces : format de `KEYMAPS.md`, lu par `keymaps_spec.lua` : tableaux `| Touche | Mode | Action | Fichier |` ; première cellule = la touche entre backticks (`` `<leader>ff` ``), mode = lettres (`n`, `nx`, `t`…) ; les sections de raccourcis **par buffer** (LSP, Oil, filetype) ont un titre se terminant par `(buffer)` et ne sont pas vérifiées contre la table globale.
- Produces : `tests/keymaps_spec.lua`, rejoué à chaque tâche : (1) chaque raccourci global en modes `n x o i t` a pour origine `stdpath("config")` ou `$VIMRUNTIME`, sauf liste blanche `ALLOWED = { ["mini.ai"] = {"o","x"} }` étendue uniquement quand une tâche l'exige et le justifie en commentaire ; (2) chaque raccourci global d'origine config a une `desc` et figure dans `KEYMAPS.md` avec ses modes ; (3) chaque ligne de `KEYMAPS.md` hors sections `(buffer)` existe.

- [ ] **Step 1 : Écrire `tests/options_spec.lua`**

Assertions : `vim.g.mapleader == " "`, `vim.g.maplocalleader == "\\"`, `vim.o.relativenumber`, `vim.o.clipboard == "unnamedplus"`, `vim.o.winborder == "rounded"`, `vim.o.laststatus == 3`, `vim.o.undofile`, `vim.o.timeoutlen == 300`, `vim.o.spell == false`, `vim.deep_equal(vim.opt.spelllang:get(), {"en","fr"})`, `vim.o.showmode == false`, `vim.o.cmdheight == 1` ; diagnostics : `vim.diagnostic.config().virtual_text` non nul, `virtual_lines` faux ; autocmds : groupes `manu_highlight_yank`, `manu_last_loc`, `manu_close_with_q`, `manu_checktime`, `manu_resize_splits`, `manu_auto_create_dir`, `manu_yaml_editorconfig` existent (`nvim_get_autocmds({group=…})` sans erreur).

- [ ] **Step 2 : Écrire `tests/keymaps_spec.lua`** selon l'interface ci-dessus ; origine des raccourcis à rhs texte via `verbose map`.

- [ ] **Step 3 : Lancer** — `tests/run.sh` → FAIL options et keymaps.

- [ ] **Step 4 : `lua/manu/options.lua`** — reprendre les valeurs de `LazyVim/lua/lazyvim/config/options.lua` (vues dans la session de conception : autowrite, clipboard unnamedplus hors SSH, completeopt, conceallevel 2, confirm, cursorline, expandtab, foldlevel 99, `foldmethod=expr` + `foldexpr=v:lua.vim.treesitter.foldexpr()`, formatoptions jcroqlnt, grepprg rg, ignorecase/smartcase, inccommand nosplit, jumpoptions view, laststatus 3, linebreak, list, mouse a, number/relativenumber, pumheight 10, scrolloff 4, shiftround, shiftwidth/tabstop 2, showmode false, sidescrolloff 8, signcolumn yes, smartindent, smoothscroll, splitbelow/right, splitkeep screen, termguicolors, timeoutlen 300, undofile, undolevels 10000, updatetime 200, virtualedit block, wildmode longest:full,full, winminwidth 5, wrap false) **sans** `statuscolumn`/`formatexpr`/`vim.g.lazyvim_*` ; ajouter `winborder = "rounded"`, `spelllang = {"en","fr"}`, `spell = false`, `vim.diagnostic.config({ virtual_text = { spacing = 4, prefix = "●" }, severity_sort = true, float = { border = "rounded" } })` ; reprendre le forçage editorconfig YAML de l'ancien `lua/config/options.lua` dans l'autocmd ou ici, tel quel.

- [ ] **Step 5 : `lua/manu/autocmds.lua`** — groupes listés au Step 1, comportement de leurs homonymes LazyVim (`LazyVim/lua/lazyvim/config/autocmds.lua`), préfixe `manu_`. `close_with_q` : `help`, `qf`, `man`, `lspinfo`, `checkhealth`, `notify`, `grug-far`, `gitsigns-blame`.

- [ ] **Step 6 : `lua/manu/keymaps.lua`** — les raccourcis cochés des domaines `fenêtres`, `buffers`, `édition`, `ui/toggles` dont l'action ne dépend d'aucun plugin (les autres vont dans la tâche du plugin). Les raccourcis perso de l'ancien `lua/config/keymaps.lua` cochés (`<leader>yp`, `<leader>yP`, `<leader>yn`, `<leader>H`, `<leader>M`…) en font partie ; `<leader>M`/`<leader>H` pointent vers le `MANUEL.md` du worktree via `stdpath("config")`.

- [ ] **Step 7 : `KEYMAPS.md`** — en-tête (règle : une déclaration + une ligne ici ; `tests/run.sh keymaps` vérifie), puis une section par domaine.

- [ ] **Step 8 : `init.lua`** — `require` de `manu.options`, `manu.autocmds`, `manu.keymaps`.

- [ ] **Step 9 : Lancer** — `tests/run.sh` → tout OK.

- [ ] **Step 10 : Commit** — `git add -A && git commit -m "socle: options, autocmds, raccourcis généraux et test d'origine des raccourcis"`

---

### Task 4 : vim.pack, Mason et interface

**Files:**
- Create : `lua/manu/pack_hooks.lua`, `lua/manu/mason.lua`, `lua/manu/ui.lua`, `tests/first_run.sh`
- Modify : `init.lua`, `KEYMAPS.md`
- Test : `tests/ui_spec.lua`

**Interfaces:**
- Produces : convention d'ajout de plugin, suivie par toutes les tâches : `vim.pack.add({ … }, { confirm = false })` en tête du module qui le configure (choix de Claude : l'installation sans question permet les tests headless ; le contrôle reste dans le lockfile et la confirmation de `vim.pack.update()`). Sources en URL complète `https://github.com/<owner>/<repo>`. Version : plage semver (`vim.version.range("1.*")`) quand le plugin publie des tags, sinon branche par défaut.
- Produces : `require("manu.mason").ensure(pkgs: string[])` — pour chaque nom de paquet Mason absent, lance son installation (async) ; ne fait rien hors ligne ou si déjà installé ; jamais bloquant au démarrage.
- Produces : `require("manu.ui").apply_theme()` — lit `vim.g.manu_theme_mode_file` (défaut `~/.config/theme-mode`), applique `catppuccin-latte` si le contenu est `light`, sinon `catppuccin-mocha` (fichier absent ou illisible compris). Appelée au démarrage ; rappelable à chaud.
- Produces : `require("manu.pack_hooks")` doit être requis **avant** le premier `vim.pack.add` (cf. `:h vim.pack-events`) ; expose `register(name: string, fn: fun(ev))` pour qu'un module déclare son hook build.

- [ ] **Step 1 : `tests/ui_spec.lua`**

Assertions : `vim.g.colors_name` commence par `catppuccin` ; `vim.g.manu_theme_mode_file` pointé sur un fichier temporaire contenant `light` puis `apply_theme()` → `vim.g.colors_name == "catppuccin-latte"` ; contenu `dark` → `catppuccin-mocha` ; fichier absent → `catppuccin-mocha` sans erreur (`pcall` vrai) ; `package.loaded["lualine"]`, `["bufferline"]`, `["which-key"]`, `["nvim-web-devicons"]` non nuls ; `vim.o.showtabline == 2` ; `vim.fn.filereadable(vim.fn.stdpath("config") .. "/nvim-pack-lock.json") == 1` ; aucun des plugins `noice.nvim`, `snacks.nvim`, `neo-tree.nvim`, `telescope.nvim`, `dashboard-nvim` dans `vim.pack.get()`.

- [ ] **Step 2 : Lancer** — FAIL.

- [ ] **Step 3 : `pack_hooks.lua`, `mason.lua`, `ui.lua`** — catppuccin (flavour selon `theme-mode`, intégrations lualine/bufferline/which-key/gitsigns/fzf/blink/mason), nvim-web-devicons, lualine (sections par défaut + diagnostics + branche), bufferline (mode buffers, diagnostics `nvim_lsp`, `separator_style = "slant"`, onglets visibles ; pas d'offset neo-tree), which-key (preset `helix` ou `modern`, groupes `<leader>b/c/f/g/o/s/u/w/x`, uniquement les groupes qui ont au moins un raccourci coché). Raccourcis cochés `buffers` liés à bufferline (`<S-h>`, `<S-l>`, `[b`, `]b`…).

- [ ] **Step 4 : `tests/first_run.sh`** — lance `nn` headless avec `XDG_DATA_HOME`, `XDG_STATE_HOME`, `XDG_CACHE_HOME` pointant sur un `mktemp -d`, deux fois de suite ; le second lancement doit sortir en 0 avec `v:errmsg` vide. Pas inclus dans `run.sh` (réseau, lent).

- [ ] **Step 5 : Lancer** — `tests/run.sh` OK (ui, keymaps, options, smoke) ; `tests/first_run.sh` OK ; `git status` montre `nvim-pack-lock.json`.

- [ ] **Step 6 : Contrôle visuel par Manu** (`nn`) : thème, barre de statut, bufferline, which-key sur `<leader>`.

- [ ] **Step 7 : Commit** — `git add -A && git commit -m "ui: vim.pack, catppuccin, lualine, bufferline et which-key"`

---

### Task 5 : Treesitter, LSP, complétion et premier langage (Lua)

**Files:**
- Create : `lua/manu/treesitter.lua`, `lua/manu/lsp.lua`, `lua/manu/completion.lua`, `lua/manu/lang/lua.lua`
- Modify : `init.lua`, `KEYMAPS.md`
- Test : `tests/lsp_spec.lua`, `tests/fixtures/sample.lua`

**Interfaces:**
- Consumes : `manu.mason.ensure`, `manu.pack_hooks.register`.
- Produces : modèle de fichier de langage, documenté en tête de `lang/lua.lua` et suivi par les plans suivants :
  `vim.pack.add` des plugins propres au langage → `require("manu.mason").ensure({...})` → `vim.lsp.config(<serveur>, {...})` si surcharge (ou fichier `lsp/<serveur>.lua`) → `vim.lsp.enable({...})` → `require("conform").formatters_by_ft[ft] = {...}` → `require("lint").linters_by_ft[ft] = {...}` → `require("nvim-treesitter").install({...})`.
- Produces : raccourcis LSP posés dans `LspAttach` (buffer-local), section `## Code / LSP (buffer)` de `KEYMAPS.md` ; `gd` y est posé **par `lsp.lua` seulement si le buffer n'a pas déjà un `gd` buffer-local** (pour que `symfony-goto` du Plan 2 puisse le définir sans course).

- [ ] **Step 1 : `tests/lsp_spec.lua`** — première ligne `-- args: tests/fixtures/sample.lua` (le fichier est ouvert par argument, comme `nvim foo.lua`) : `t.wait(function() return #vim.lsp.get_clients({bufnr=0, name="lua_ls"}) == 1 end, 20000)` ; `vim.bo.filetype == "lua"` ; `vim.treesitter.get_parser(0, "lua", {error=false}) ~= nil` ; chaque raccourci LSP coché existe en buffer-local (`nvim_buf_get_keymap(0,"n")`) ; `grn`, `gra`, `grr`, `gri` existent ; `package.loaded["blink.cmp"]` ; `vim.lsp.config.lua_ls.settings.Lua.workspace.library` contient `$VIMRUNTIME` (lua_ls connaît l'API `vim.*` — remplace lazydev) ; un diagnostic sur une variable globale inconnue de la fixture apparaît (`t.wait(#vim.diagnostic.get(0) > 0)`).

- [ ] **Step 2 : Lancer** — FAIL.

- [ ] **Step 3 : `treesitter.lua`** — nvim-treesitter (branche `main`), hook `TSUpdate` via `pack_hooks.register`, `FileType` → `vim.treesitter.start()` + `indentexpr` quand un parser existe ; parsers de base : `lua`, `vim`, `vimdoc`, `query`, `markdown`, `markdown_inline`, `bash`, `json`, `yaml`, `regex`, `diff`, `gitcommit`. Textobjects : seulement si coché au tri.

- [ ] **Step 4 : `lsp.lua`** — mason.nvim setup (bordure arrondie), nvim-lspconfig (pour ses `lsp/*.lua`), `LspAttach` : raccourcis cochés domaine `code/LSP` + inlay hints activés si supportés.

- [ ] **Step 5 : `completion.lua`** — blink.cmp (`version = vim.version.range("1.*")`, binaire précompilé), sources `lsp`, `path`, `snippets`, `buffer` ; friendly-snippets ; documentation auto, bordures arrondies.

- [ ] **Step 6 : `lang/lua.lua`** — `ensure({"lua-language-server", "stylua"})`, lua_ls avec `workspace.library = { vim.env.VIMRUNTIME }`, `runtime.version = "LuaJIT"`, `diagnostics.globals = { "vim" }`.

- [ ] **Step 7 : Lancer** — tout OK. **Step 8 : Commit** — `git commit -m "lsp: treesitter, LSP natif, blink et langage Lua"`

---

### Task 6 : Formatage et lint

**Files:**
- Create : `lua/manu/format.lua`, `lua/manu/lint.lua`
- Modify : `lua/manu/lang/lua.lua`, `init.lua`, `KEYMAPS.md`
- Test : `tests/format_spec.lua`

**Interfaces:**
- Produces : `require("manu.format").project_has(names: string[], bufnr: integer): boolean` — vrai si l'un des fichiers existe en remontant depuis le buffer jusqu'à la racine du projet (`vim.fs.root(bufnr, names)`). Utilisé par chaque formateur à config obligatoire (`condition` conform). Les plans PHP/JS/C l'appellent pour php-cs-fixer, Prettier, Twig-CS-Fixer, clang-format.
- Produces : `vim.g.autoformat` (global) et `vim.b.autoformat` (buffer) ; `<leader>uf` bascule le buffer, `<leader>uF` le global (si cochés au tri).
- Produces : `require("lint").linters_by_ft` rempli par les fichiers de langage ; lint sur `BufWritePost`, `BufReadPost`, `InsertLeave`.

- [ ] **Step 1 : `tests/format_spec.lua`** — dans `tests/tmp/` : projet A avec `stylua.toml` (`indent_type = "Spaces"`, `indent_width = 2`) et `a.lua` mal indenté → `:write` → contenu reformaté ; projet B sans `stylua.toml`, même contenu → `:write` → contenu inchangé ; projet A avec `vim.b.autoformat = false` → inchangé ; `project_has({"stylua.toml"}, buf)` vrai/faux selon le projet.

- [ ] **Step 2 : Lancer** — FAIL. **Step 3 : Implémenter** `format.lua` (conform, `format_on_save` qui respecte `vim.g/b.autoformat`, `timeout_ms = 3000`, `lsp_format = "never"`), `lint.lua`, et brancher stylua (`condition = project_has({"stylua.toml", ".stylua.toml"})`) dans `lang/lua.lua`.

- [ ] **Step 4 : Lancer** — OK. **Step 5 : Commit** — `git commit -m "format: conform conditionnel au projet et nvim-lint"`

---

### Task 7 : Recherche et fichiers (fzf-lua, Oil)

**Files:**
- Create : `lua/manu/picker.lua`, `lua/manu/files.lua`
- Modify : `init.lua`, `KEYMAPS.md`
- Test : `tests/navigation_spec.lua`

**Interfaces:**
- Produces : `vim.ui.select` routé vers fzf-lua (`require("fzf-lua").register_ui_select()`), utilisé par `worktree.lua` (Task 9).

- [ ] **Step 1 : `tests/navigation_spec.lua`** — `debug.getinfo(vim.ui.select, "S").source` contient `fzf-lua` ; `vim.g.loaded_netrwPlugin == 1` (Oil remplace netrw) ; ouvrir un dossier (`:edit tests`) → `vim.bo.filetype == "oil"` ; raccourcis cochés `fichiers`/`recherche` présents ; options fzf-lua `files.fd_opts` contient `--exclude vendor` et `--exclude node_modules`.

- [ ] **Step 2 : Lancer** — FAIL. **Step 3 : Implémenter** — fzf-lua : options reprises de l'ancien `lua/plugins/fzf.lua` (`--ignore-case`, `formatter = "path.filename_first"`, `fd_opts` tel quel), raccourcis cochés `recherche`. Oil : config reprise telle quelle de l'ancien `lua/plugins/explorer.lua` (float arrondi, `<A-v>`/`<A-h>`, `.git` caché, `-` et `<leader>e`), raccourcis Oil en section `(buffer)` de `KEYMAPS.md`.

- [ ] **Step 4 : Lancer** — OK. **Step 5 : Commit** — `git commit -m "navigation: fzf-lua et oil"`

---

### Task 8 : Terminal et Git

**Files:**
- Create : `lua/manu/terminal.lua`, `lua/manu/git.lua`
- Modify : `init.lua`, `KEYMAPS.md`
- Test : `tests/terminal_git_spec.lua`

**Interfaces:**
- Produces : `require("manu.terminal").float_cmd(cmd: string, opts?: { cwd?: string })` — terminal flottant toggleterm plein écran (bordure arrondie, 90 %) qui lance `cmd` et se ferme à sa sortie ; affiche une erreur si `cmd` n'est pas exécutable. Utilisé pour lazygit (`<leader>gg`) et lazydocker (`<leader>od`).
- Produces : `require("manu.terminal").root(bufnr?: integer): string` — racine du projet = `vim.fs.root(bufnr, { ".git", "composer.json", "package.json" })` ou `cwd` ; remplace `LazyVim.root`.

- [ ] **Step 1 : `tests/terminal_git_spec.lua`** — `<C-\>` existe en `n` et `t` ; appeler `float_cmd("lazygit")` → un buffer `term://` contenant `lazygit` apparaît (`t.wait`) ; `float_cmd("commande-inexistante")` → pas de terminal, `v:errmsg` ou notification d'erreur ; `<leader>od` existe avec desc `Lazydocker (conteneurs)` ; `package.loaded.gitsigns` ; `:DiffviewOpen` existe (`vim.fn.exists(":DiffviewOpen") == 2`) ; `root()` dans ce worktree = racine du worktree.

- [ ] **Step 2 : Lancer** — FAIL. **Step 3 : Implémenter** — toggleterm : config reprise de l'ancien `lua/plugins/terminal.lua` (flottant 80 %, `<Esc>` ferme, `<C-Space>`, `<C-h/j/k/l>`, `<C-\>`, `<leader>tf/th/tv`) ; diffview : config reprise de l'ancien `lua/plugins/git.lua` (`--untracked-files=no`, `<leader>gd/gD/gF`) ; gitsigns : raccourcis cochés `git` (`]h`, `[h`, `<leader>ghs`…). telescope-cc (`<leader>gc` en gitcommit) : remplacé par une sélection fzf-lua des types Conventional Commits (`feat fix docs style refactor perf test build ci chore revert`) insérée en début de ligne — seulement si coché.

- [ ] **Step 4 : Lancer** — OK. **Step 5 : Commit** — `git commit -m "terminal: toggleterm, lazygit, lazydocker, gitsigns et diffview"`

---

### Task 9 : Édition et IA

**Files:**
- Create : `lua/manu/editing.lua`, `lua/manu/ai.lua`, `lua/manu/agent.lua`, `lua/manu/worktree.lua`
- Modify : `init.lua`, `KEYMAPS.md`, `tests/keymaps_spec.lua` (liste blanche si mini.ai coché)
- Test : `tests/editing_ai_spec.lua`

**Interfaces:**
- Consumes : `vim.ui.select` (fzf-lua, Task 7) ; `manu.terminal.root`.
- Produces : `agent.lua` et `worktree.lua` exposent les mêmes fonctions que leurs originaux `~/dotfiles/nvim/.config/nvim/lua/config/{agent,worktree}.lua` (lire ces fichiers : ils sont non commités dans l'ancien dépôt, les prendre sur disque).

- [ ] **Step 1 : `tests/editing_ai_spec.lua`** — chaque plugin coché au tri dans le domaine `édition` est dans `vim.pack.get()` avec `active = true`, chaque plugin non coché n'y est pas ; `package.loaded.sidekick` ; `require("manu.worktree")` charge sans `Snacks` (`package.loaded.snacks == nil`) ; raccourcis cochés `IA` présents.

- [ ] **Step 2 : Lancer** — FAIL. **Step 3 : Implémenter** — `editing.lua` : seulement les plugins cochés (candidats : flash, mini.ai, mini.pairs, grug-far, trouble, todo-comments, persistence, refactoring.nvim), chacun avec son commentaire « pourquoi ». `ai.lua` : sidekick repris de l'ancien `lua/plugins/sidekick.lua` (NES désactivé, `cli.mux` tmux) ; `worktree.lua` : `Snacks.picker.pick` → `vim.ui.select` avec `format_item` reproduisant `● branche  ~/chemin`.

- [ ] **Step 4 : Lancer tous les tests** — `tests/run.sh` OK. **Step 5 : Commit** — `git commit -m "édition et IA: outils retenus au tri, sidekick et worktrees"`

---

### Task 10 : Manuel du socle et revue d'ensemble

**Files:**
- Create : `MANUEL.md`
- Modify : `README.md`

- [ ] **Step 1 : `MANUEL.md`** — même ton et même structure que l'ancien `MANUEL.md` (survivre, trouver son chemin, fichiers, fenêtres, éditer, formatage, terminal, Git, IA, entretien, dépannage), limité à ce que le socle fait. Section « Entretien » : `vim.pack.update()` + `:write`, `vim.pack.del()`, lockfile, `tests/run.sh`, `tests/first_run.sh`, règle des raccourcis. Section « Ajouter un langage » : le modèle de `lang/lua.lua`.

- [ ] **Step 2 : Vérifier les liens** — `<leader>M` ouvre ce `MANUEL.md` ; chaque raccourci cité dans le manuel existe dans `KEYMAPS.md` (`grep -o '`<[^`]*`' MANUEL.md` comparé à `KEYMAPS.md`).

- [ ] **Step 3 : Tests complets** — `tests/run.sh` et `tests/first_run.sh` OK ; mesure indicative `nn --startuptime /tmp/st.log +qa && tail -1 /tmp/st.log` notée dans le README.

- [ ] **Step 4 : Contrôle par Manu** — une session réelle de travail (édition Lua, Git, terminal, sidekick) avec `nn`.

- [ ] **Step 5 : Commit** — `git commit -m "doc: manuel du socle neovimanu"` ; pousser `sans-lazyvim` sur `origin` **seulement avec l'accord de Manu**.
