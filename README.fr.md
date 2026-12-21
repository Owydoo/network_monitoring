# WifiMonitor

[English](README.md) | **Français**

Petite app macOS de barre de menus qui indique en un coup d'œil si la connexion est **bonne**, **instable** ou **coupée**. Pensée pour travailler en déplacement (train) et très économe en énergie.

| Barre de menus | Panneau ouvert |
|---|---|
| ![Barre de menus](docs/screenshots/menubar.png) | <img src="docs/screenshots/popover.png" alt="Panneau ouvert" width="332"> |

## Fonctionnalités

| Pastille | Barre de menus | Signification |
|---|---|---|
| 🟢 | `42 ms` | Connexion bonne |
| 🟠 | `310 ms` | Instable : pertes ≥ 20 %, latence médiane > 250 ms ou signal faible |
| 🔴 | `Coupé 1:23` | Pas d'accès Internet ou plus de réseau, avec la durée de la coupure |

Un clic ouvre le détail : latence, pertes, signal Wi-Fi, SNR, débit du lien, canal, trafic en direct et graphe de la latence des dernières minutes.

- Détecte le cas « Wi-Fi connecté mais pas d'Internet » (Wi-Fi de train ou d'hôtel).
- Fréquence de mesure réglable (5, 10 ou 30 s).
- Interface en anglais et en français, selon la langue du système.

L'app n'a pas d'icône dans le Dock : elle apparaît uniquement dans la barre de menus.

Pour forcer une langue sans changer celle du Mac : **Réglages Système → Général → Langue et région → Applications**, ajouter WifiMonitor et choisir une langue.

## Fonctionnement

- **Sonde de latence** : ouverture d'une connexion TCP vers `1.1.1.1:443` (repli sur `8.8.8.8`) toutes les 5, 10 ou 30 s. Aucune donnée envoyée, environ 400 octets par mesure.
- **Événements système** (CoreWLAN, `NWPathMonitor`, réveil du Mac) : mesure immédiate au changement de réseau ou de borne, et plus aucune sonde quand le réseau a disparu.
- **Détails Wi-Fi** : lus chaque seconde **uniquement** quand le panneau est ouvert.
- Environ 1 % de CPU au maximum, environ 300 Ko de trafic par heure à 5 s.

Les seuils sont réglables en tête de `WifiMonitor/WifiMonitor.swift`.

## Prérequis

- macOS 14 (Sonoma) ou plus récent

## Installation

### 1. Télécharger

1. Télécharger `WifiMonitor.zip` depuis la page [Releases](https://github.com/Owydoo/network_monitoring/releases/latest).
2. Le décompresser (double-clic) et glisser `WifiMonitor.app` dans le dossier **Applications**.

### 2. Autoriser l'ouverture

L'app n'est pas notarisée par Apple : macOS la bloque au premier lancement (« Apple n'a pas pu vérifier… »). Pour l'autoriser :

1. Double-cliquer sur `WifiMonitor.app`, puis cliquer sur **OK** dans l'alerte.
2. Ouvrir **Réglages Système → Confidentialité et sécurité**.
3. Descendre jusqu'à la section **Sécurité** : à côté de « WifiMonitor a été bloquée… », cliquer sur **Ouvrir quand même**.
4. Confirmer avec **Ouvrir quand même** et le mot de passe ou Touch ID.

C'est à faire une seule fois. Ou bien, dans le Terminal :

```bash
xattr -dr com.apple.quarantine /Applications/WifiMonitor.app
```

### 3. Autoriser la localisation (pour afficher le nom du réseau)

Depuis macOS 14, les apps doivent avoir accès à la localisation pour lire le nom du réseau Wi-Fi (SSID). WifiMonitor n'utilise jamais votre position : il lit seulement le nom du réseau.

- Au premier lancement, macOS la demande : cliquer sur **Autoriser**.
- Si la demande a été refusée : **Réglages Système → Confidentialité et sécurité → Service de localisation**, et activer **WifiMonitor**.

Sans cette autorisation, tout fonctionne, mais le nom du réseau est masqué.

### 4. Lancer l'app

- La lancer depuis Spotlight (⌘ Espace, taper « WifiMonitor ») ou depuis le dossier Applications.
- La quitter avec le bouton **Quitter** du panneau.
- Pour la lancer automatiquement : **Réglages Système → Général → Ouverture**, ajouter WifiMonitor.

## Compiler depuis les sources

Nécessite Xcode 15 ou plus récent.

```bash
git clone https://github.com/Owydoo/network_monitoring.git
cd network_monitoring
xcodebuild -scheme WifiMonitor -configuration Release -derivedDataPath build
open build/Build/Products/Release/WifiMonitor.app
```

Ou ouvrir `WifiMonitor.xcodeproj` dans Xcode et lancer avec ⌘R.

Le projet Xcode est généré depuis `project.yml` avec [XcodeGen](https://github.com/yonaskolb/XcodeGen). Après une modification de `project.yml`, le régénérer avec `xcodegen generate`.

Les textes de l'interface sont dans `WifiMonitor/Localizable.xcstrings` (source en anglais, traduction française), modifiable dans Xcode.

### Captures d'écran

Lancer avec `WIFIMONITOR_SNAPSHOT=1` pour masquer le nom du réseau dans le panneau :

```bash
WIFIMONITOR_SNAPSHOT=1 build/Build/Products/Release/WifiMonitor.app/Contents/MacOS/WifiMonitor -AppleLanguages "(fr)"
```

## Désinstaller

Quitter l'app (bouton **Quitter** du panneau), puis supprimer `WifiMonitor.app`.
