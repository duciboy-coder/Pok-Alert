# PokéAlert CH — Bot Discord 24h/24 Gratuit sur GitHub Actions

Ce guide te permet de faire tourner **PokéAlert CH 24h/24 et 7j/7 gratuitement**, même quand ton Mac est éteint ou en veille.

## Pourquoi c'est gratuit et sécurisé ?
- Sur un dépôt GitHub **Public**, GitHub Actions offre des minutes **illimitées gratuitement** (0 CHF, aucune carte bancaire).
- Ton lien Webhook Discord n'est **jamais** dans le code : il est stocké de façon chiffrée dans les **GitHub Secrets** (visible uniquement par toi).
- Le fichier `.gitignore` empêche l'envoi de ta base locale `data/pokealert.db`.

---

## Étape 1 — Créer un dépôt sur GitHub (1 minute)
1. Va sur **https://github.com** et connecte-toi (ou crée un compte gratuit).
2. Clique sur le **`+`** en haut à droite → **New repository**.
3. Nomme-le par exemple **`pokealert-ch`**.
4. Choisis **Public** (obligatoire pour les minutes gratuites illimitées 24h/24 ; aucun secret n'est présent dans les fichiers).
5. Clique sur **Create repository**.

---

## Étape 2 — Envoyer les fichiers PokéAlert CH sur GitHub (1 minute)
### Méthode A — En 4 commandes depuis le Terminal de ton Mac (recommandée)
Ouvre l'application **Terminal** sur ton Mac et colle :
```bash
cd /Users/duci/.gemini/antigravity/scratch/pokealert-ch
git init
git add .
git commit -m "PokéAlert CH 24/7 Discord bot"
git branch -M main
git remote add origin https://github.com/TON_PSEUDO/pokealert-ch.git
git push -u origin main
```
*(Remplace `TON_PSEUDO` par ton nom d'utilisateur GitHub.)*

### Méthode B — Sans Terminal (glisser-déposer sur le site GitHub)
1. Sur la page de ton nouveau dépôt GitHub, clique sur **uploading an existing file**.
2. Glisse tout le contenu du dossier `pokealert-ch` **SAUF le dossier `data/`** (en incluant bien le dossier caché `.github/` — sur Mac, appuie sur `Cmd + Shift + .` dans le Finder pour voir `.github`).
3. Clique sur **Commit changes**.

---

## Étape 3 — Ajouter ton Webhook Discord dans les Secrets GitHub (30 secondes)
1. Sur ton dépôt GitHub, clique sur l'onglet **Settings** (en haut).
2. Dans le menu à gauche : **Secrets and variables → Actions**.
3. Clique sur **New repository secret**.
4. Remplis :
   - **Name** : `DISCORD_WEBHOOK_URL`
   - **Secret** : colle ton URL Webhook Discord (`https://discord.com/api/webhooks/...`)
5. Clique sur **Add secret**.

---

## Étape 4 — Lancer le bot et tester sur Discord (30 secondes)
1. Clique sur l'onglet **Actions** en haut de ton dépôt GitHub.
2. Si GitHub affiche un bouton vert *"I understand my workflows, go ahead and enable them"*, clique dessus.
3. Clique sur **PokéAlert CH 24/7 Bot** dans le menu de gauche.
4. Clique sur **Run workflow** (à droite), coche **Envoyer une alerte de test sur Discord**, puis clique sur le bouton vert **Run workflow**.
5. Après ~30 secondes :
   - Tu reçois ton alerte de test sur Discord / iPhone !
   - Le premier scan initialise l'état des 51 magasins suisses.
   - Ensuite, GitHub lance le scan automatiquement **toutes les ~5 à 10 minutes, 24h/24 et 7j/7**, même Mac éteint !

---

## Astuces utiles
- **Ajouter des mots-clés prioritaires** : dans *Settings → Secrets and variables → Actions → onglet Variables*, ajoute une variable `WATCHLIST_KEYWORDS` avec par exemple : `Évolutions Prismatiques, 30e Anniversaire, Poings Fluides, Rivalités Destinées`.
- **Note GitHub (inactivité 60 jours)** : GitHub met en pause les crons d'un dépôt sans aucun commit au bout de 60 jours (il envoie un email). Il suffit de cliquer sur **Enable workflow** dans l'onglet *Actions* pour le réactiver en 1 clic.
