# PokéAlert CH 🇨🇭 — Suivi des Restocks Pokémon TCG (FR) en Suisse

Application web locale (dashboard temps réel + surveillance en arrière-plan) qui recense automatiquement les **restocks** et **nouveaux produits Pokémon TCG 100 % Français (FR)** dans **51 magasins suisses** (Suisse romande, Suisse alémanique, Tessin et grandes enseignes), avec **prix par booster**, **badges MSRP**, **comparateur inter-magasins**, **suivi par produit**, **calendrier des sorties FR** et **bouclier anti-scalper**.

Compatible **macOS** et **Windows 10 / 11**.

---

## Démarrage sur Windows 10 / 11

1. **Dézippez** complètement le fichier `pokealert-ch.zip` *(clic droit → Extraire tout…)*.
2. Ouvrez le dossier `pokealert-ch` et **double-cliquez sur `start-windows.bat`**.
   - *Au tout premier lancement*, si Windows affiche SmartScreen (« Windows a protégé votre ordinateur »), cliquez sur **Informations complémentaires → Exécuter quand même**.
   - Le script installe automatiquement **Ruby**, **webrick** et **SQLite3** (via `winget`, ~30 secondes la première fois uniquement). S'il vous demande de fermer et relancer `start-windows.bat` une fois l'installation terminée, faites-le simplement.
3. Votre navigateur s'ouvre automatiquement sur **http://127.0.0.1:4577**.
4. Cliquez sur **🔔 Activer Push** en haut à droite *(et laissez la fenêtre noire ouverte tant que vous voulez recevoir les alertes)*.

---

## Démarrage sur macOS

1. **Dézippez** `pokealert-ch.zip`.
2. Faites **clic droit → Ouvrir** sur **`start.command`** *(la première fois, cliquez sur « Ouvrir » pour valider ; ensuite un simple double-clic suffit)*.
3. Votre navigateur s'ouvre automatiquement sur **http://127.0.0.1:4577**.
4. Cliquez sur **🔔 Activer Push** en haut à droite.

---

## Fonctionnalités incluses

- **100 % Pokémon TCG Français (FR)** : tous les produits étrangers (EN, DE, IT, JP, CN, KR) sont filtrés.
- **51 magasins suisses préconfigurés** (Romandie, Suisse alémanique, Tessin + grandes enseignes nationales) + ajout libre de n'importe quel autre shop ou lien produit.
- **Prix par booster & Badge MSRP suisse** (`🟢 Prix MSRP`, `🟡 Correct`, `🔴 Au-dessus MSRP`) + **bouclier 🛡️ Anti-scalper** activé par défaut.
- **Comparateur inter-magasins** : cliquez sur n'importe quel produit pour comparer son prix et son stock dans toutes les boutiques suisses.
- **Bouton « ☆ Suivre »** : suivez un produit précis (même en rupture) pour recevoir une alerte prioritaire dès son retour en stock.
- **📅 Calendrier FR** : prochaines sorties officielles 2026–2027 (dont *ME07 Poings Fluides*, *Collection Classeur 30ᵉ Anniversaire*, *Pokémon Day 2027*) reliées au stock suisse.
- **Alertes temps réel** : notifications natives Windows / macOS, Push navigateur, flux live, et intégrations optionnelles **Discord / Telegram**.
