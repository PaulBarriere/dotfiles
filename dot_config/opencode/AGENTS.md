# Préférences globales — Paul Barrière

- **Langue** : échanges en français ; code, identifiants et messages de commit en anglais (*Conventional Commits*).
- **Discipline Least-Token** :
  - Réponds de façon directe, schématique et concise.
  - Délègue les recherches multi-fichiers au sous-agent `explore` plutôt que de charger de gros fichiers dans la session principale.
  - Privilégie le code simple, lisible et la bibliothèque standard Python avant d'ajouter des dépendances.
- **Maîtrise Git (Gatekeeper)** :
  - Ne committe ni ne pousse jamais spontanément en fin de tâche : laisse Paul relire le diff dans Neovim (`<leader>gd`), puis prépare `git add` + le message de commit lorsqu'il invoque `/ship`.
