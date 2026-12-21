# WifiMonitor

Petite app macOS de barre de menus qui indique en un coup d'œil si la connexion est **bonne**, **instable** ou **coupée**. Pensée pour travailler en déplacement (train) et très économe en énergie.

## Aperçu

Dans la barre de menus, une pastille de couleur et la latence :

![Barre de menus](docs/screenshots/menubar.png)

| Pastille | Affichage | Signification |
|---|---|---|
| 🟢 | `42 ms` | Connexion bonne |
| 🟠 | `310 ms` | Instable : pertes ≥ 20 %, latence médiane > 250 ms ou signal faible |
| 🔴 | `Coupé 1:23` | Pas d'accès Internet ou plus de réseau, avec la durée de la coupure |

Un clic ouvre le détail :

<img src="docs/screenshots/popover.png" alt="Popover" width="320">

## Fonctionnement

- **Sonde de latence** : ouverture d'une connexion TCP vers `1.1.1.1:443` (repli sur `8.8.8.8`) toutes les 5, 10 ou 30 s. Détecte le cas « Wi-Fi connecté mais pas d'Internet ».
- **Événements système** (CoreWLAN, `NWPathMonitor`, réveil du Mac) : mesure immédiate au changement de réseau ou de borne. Plus aucune sonde quand le réseau a disparu.
- **Détails Wi-Fi** (signal, SNR, débit du lien, canal, trafic ↓/↑) : lus chaque seconde **uniquement** quand le popover est ouvert.
- **Coût** : ~1 % de CPU au maximum, environ 400 octets par mesure (~300 Ko/h à 5 s).

Les seuils sont réglables en tête de `WifiMonitor/WifiMonitor.swift`.

## Prérequis

- macOS 14 ou plus récent
- Xcode, et [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) si vous modifiez `project.yml`

## Compiler et installer

```sh
xcodegen generate   # seulement après une modification de project.yml
xcodebuild -project WifiMonitor.xcodeproj -scheme WifiMonitor \
  -configuration Release -derivedDataPath build build
cp -R build/Build/Products/Release/WifiMonitor.app ~/Applications/
```

Au premier lancement, autorisez la **localisation** : macOS l'exige pour lire le nom du réseau Wi-Fi.

## Utilisation

- Lancer : Spotlight (« WifiMonitor ») ou `open ~/Applications/WifiMonitor.app`
- Quitter : bouton « Quitter » du popover, ou `pkill -x WifiMonitor`

L'app ne démarre pas avec le Mac. Pour cela, ajoutez-la dans Réglages Système → Général → Ouverture.

## Structure

```
project.yml                     Configuration XcodeGen
WifiMonitor/
  WifiMonitorApp.swift          Barre de menus (pastille + valeur), mode capture
  WifiMonitor.swift             Sondes, verdict, lecture Wi-Fi
  ContentView.swift             Popover
docs/screenshots/               Captures du README
```

## Régénérer les captures

```sh
WIFIMONITOR_SNAPSHOT=1 build/Build/Products/Release/WifiMonitor.app/Contents/MacOS/WifiMonitor
# affiche un numéro de fenêtre ; après ~30 s :
screencapture -o -l <numéro> docs/screenshots/popover.png
```

En mode capture, le popover s'ouvre aussi dans une fenêtre normale, avec le nom du réseau masqué.
