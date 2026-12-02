## Scripts PowerShell `practical`

Les scripts ne supposent pas que le projet utilise Django. Au premier lancement, ils demandent les zones du projet et les dossiers sources/sorties, puis enregistrent ces choix dans `config.json` à la racine du projet. La racine est repérée depuis l’emplacement des scripts. Les chemins de configuration sont relatifs à cette racine. `-` désactive un dossier ou une compilation facultative.

- `practical all` compile les zones SCSS et TypeScript configurées. Une compilation peut être désactivée en laissant sa sortie vide dans `config.json`.
- `practical --config --change` redemande toutes les informations et met à jour `config.json`.
- `practical configure` permet de modifier une zone, par exemple désactiver la compilation SCSS ou TypeScript, ou utiliser des fichiers CSS écrits directement.
- `practical create "application/exemple/test.html"` crée les fichiers configurés ayant le même nom, sans remplacer ceux qui existent. Les extensions `.html`, `.scss`, `.css`, `.ts` et `.tsx` sont prises en charge.
- `practical create "exemple/test"` demande la zone du projet, puis crée les types de fichiers configurés pour cette zone.
- `practical\create.ps1 "*"` demande une zone, parcourt ses fichiers sources et crée les compagnons manquants sans écraser les fichiers existants.
- `practical create "*" --html` ne prend que les templates HTML existants comme sources et crée leurs fichiers `.scss` et `.ts` manquants. Il ne génère pas de HTML depuis des fichiers SCSS ou TypeScript.
- `practical scss` et `practical ts` lancent chaque compilateur configuré séparément.
- `practical git` détecte le dépôt et accepte des chemins relatifs à sa racine.

La commande courte `practical` est disponible dans Windows PowerShell et PowerShell 7 après le chargement du profil. On peut aussi lancer le répartiteur directement avec `.\practical.ps1` depuis la racine du projet.
