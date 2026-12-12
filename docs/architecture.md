# Comprendre Luma

## Les trois composants

| Composant | Responsabilité | Fichiers principaux |
| --- | --- | --- |
| Flutter / Dart | Compte, interface, permission, photo, son, notifications et affichage | `lib/main.dart`, `auth_service.dart`, `home_page.dart`, `games_page.dart`, `camera_panel.dart`, `play_page.dart`, `effects.dart` |
| API Python / FastAPI | Vérification de l’identité, parties, validation des objets et score | `backend/main.py`, `game.py`, `store.py` |
| Modèle préentraîné | Détection de plusieurs objets et localisation dans la photo | `backend/vision.py`, `backend/models/yolox_s.onnx` |

Firebase Authentication donne au mobile un jeton d’identité. Le client l’envoie dans l’en-tête HTTP `Authorization: Bearer <jeton>`. Le serveur utilise le SDK Admin pour identifier le joueur. Les profils, l’historique et le classement sont lus via les flux Firestore. Un rafraîchissement du jeton est tenté en cas de réponse 401.

```mermaid
sequenceDiagram
    participant F as Flutter
    participant A as Firebase Auth
    participant S as FastAPI
    participant M as YOLOX-S
    participant D as Firestore
    F->>A: Connexion
    A-->>F: Jeton Firebase
    F->>S: Jeux et partie en cours
    S->>D: Lecture du profil
    S-->>F: Catalogue et état courant
    F->>S: Trois cibles choisies
    S->>D: Création ou reprise
    F->>S: Cliché en Base64 dans JSON
    S->>M: Image en mémoire
    M-->>S: Classes, probabilités et rectangles
    S->>D: Transaction de validation
    S-->>F: État, détections, points et bonus
    D-->>F: Profil, historique et classement actualisés
```

## Interfaces HTTP

Toutes les routes de jeu sont authentifiées. La documentation interactive est disponible sur [FastAPI](http://127.0.0.1:18000/docs) lorsque le serveur tourne.

| Requête | Entrée | Résultat |
| --- | --- | --- |
| `GET /health` | Aucune | Modèle et jeu chargés |
| `GET /v1/games` | Jeton | Catalogue, illustrations, indices, barème et partie active |
| `POST /v1/rounds` | `{"gameId":"constellation","targets":["cup","bottle","bowl"]}` | Partie active ou nouvelle partie |
| `POST /v1/rounds/{id}/shots` | `{"image":"<base64>"}` | Classification, validation, étoiles, points et sauvegarde si la partie est finie |
| `POST /v1/rounds/{id}/finish` | `{}` | Clôture anticipée ou annulation à zéro essai |

Le corps est limité à 6 Mio et l’image décodée à 4 Mio, avec 12 millions de pixels maximum. La caméra fonctionne sans enregistrement audio. L’application lit le fichier du cache privé puis tente de le supprimer immédiatement. Seul un cliché confirmé est transmis. Le serveur ne stocke pas les photos. Les reçus de traitement conservent une empreinte SHA-256 par cliché et partie, les détections et la réponse. L’historique conserve les positions normalisées des étoiles.

### Une seule attribution de points

Le serveur refuse tout champ supplémentaire tel que `points` dans la requête de démarrage. Une transaction vérifie l’état, puis met à jour la partie ou clôture le jeu. Elle enregistre simultanément le résultat, la collection et les compteurs publics. Un même fichier renvoyé dans la même partie reste identifiable même après une perte de connexion. Une ancienne réponse ne peut pas écraser une progression plus récente. La détection a lieu avant la transaction pour éviter de la relancer lors d’un conflit d’écriture.

Ce jeu pédagogique n’apporte aucune preuve de présence physique de l’objet. Une photographie d’écran ou une photo réutilisée dans une autre partie peut être reconnue. Prévoir des contrôles supplémentaires avant un concours avec des récompenses réelles.

## Stockage et confidentialité

| Chemin | Contenu | Accès depuis le mobile |
| --- | --- | --- |
| `users/{uid}` | Nom, prénom, e-mail, partie active et collection | Le propriétaire crée son profil initial à trois champs et lit son document |
| `users/{uid}/history/{id}` | Date Firestore, nom du jeu, tentatives, score et étoiles | Lecture par le propriétaire |
| `users/{uid}/receipts/{id_empreinte}` | Résultat permettant un nouvel envoi sans double compte | Aucun |
| `leaderboard/{uid}` | Prénom et initiale, total, parties et victoires | Lecture par les comptes connectés |

Les règles sont dans `firestore.rules`. Le serveur Admin est responsable de toutes les écritures de progression. La version de cours lit le classement et le journal en entier. Pour un grand nombre de joueurs, prévoir la pagination et un calcul de rang côté serveur.

## Comment le modèle traite une photo

L’application utilise [YOLOX-S au format ONNX](https://github.com/Megvii-BaseDetection/YOLOX/tree/main/demo/ONNXRuntime), distribué par Megvii. Le modèle est préentraîné sur COCO et exécuté par ONNX Runtime sur le processeur du serveur. Son [fichier officiel](https://github.com/Megvii-BaseDetection/YOLOX/releases/download/0.1.1rc0/yolox_s.onnx) est inclus avec la [licence Apache 2.0](../backend/models/LICENSE). Le serveur vérifie l’empreinte SHA-256 `c5c2d13e59ae883e6af3b45daea64af4833a4951c92d116ec270d9ddbe998063` avant de démarrer.

1. Pillow lit le JPEG ou le PNG et tient compte de l’orientation EXIF.
2. L’image est réduite proportionnellement, complétée de gris puis convertie en BGR 640 × 640.
3. Le serveur décode les prédictions des trois échelles du réseau. Pour chaque prédiction, il multiplie la confiance de présence par la confiance de classe.
4. Il conserve la meilleure boîte par classe jouable à partir de 0,40. Une classe est créditée une seule fois dans une partie.
5. Les coordonnées reviennent dans l’image d’origine sous la forme `[gauche, haut, droite, bas]` entre 0 et 1. Le centre devient une étoile. Le serveur classe la géométrie des trois centres, puis Flutter affiche la figure.

| Objet | Identifiant | Indice COCO de sortie |
| --- | --- | --- |
| PC portable | laptop | 63 |
| Souris | mouse | 64 |
| Clavier | keyboard | 66 |
| Tasse | cup | 41 |
| Bouteille | bottle | 39 |
| Bol | bowl | 45 |
| Livre | book | 73 |
| Chaise | chair | 56 |
| Sac à dos | backpack | 24 |

Ces indices commencent à zéro et correspondent aux [classes de YOLOX](https://github.com/Megvii-BaseDetection/YOLOX/blob/main/yolox/data/datasets/coco_classes.py). Le seuil de 0,40 est un choix de conception, à évaluer sur des téléphones et en conditions d’éclairage variées.

## Liens avec les supports de TP

| Support | Adaptation dans Luma |
| --- | --- |
| Installation et TP1 | Projet Flutter Android, exécution USB, construction de l’APK avec Gradle |
| TP2 | Ressources `images/` déclarées dans `pubspec.yaml`, `Image.asset`, navigation par `Navigator` et `MaterialPageRoute` |
| TP3 Flutter et Java | Sons dans `sounds/`, lecteur `just_audio` libéré à la fermeture. Les effets brefs ne justifient pas de service audio permanent |
| TP4 Flutter et Java | Manifeste, permission à l’exécution, `availableCameras`, `CameraController`, `CameraPreview`, `takePicture` et cache privé |
| TP5 | `Future`, encodage Base64 dans `compute`, fichiers temporaires, inférence sur le serveur |
| TP6 et cours Android | Cycle de vie de la caméra, utilisation mémoire et énergie, protocole de profilage dans le guide de vérification |
| TP Firebase | `auth_service.dart`, `login_page.dart`, `signup_page.dart`, `reset_password.dart`, `authStateChanges`, `StreamBuilder`, `firebase_core`, `firebase_auth` et `cloud_firestore` |

La police [Manrope](https://github.com/google/fonts/tree/main/ofl/manrope) est fournie sous [licence OFL](../fonts/OFL.txt). Les trois motifs sonores originaux sont reproductibles avec `python tool/sounds.py`.

## Extension au deuxième jeu

La version livrée ne propose que `constellation`. Les cinq figures utilisent toutes le même jeu et le même barème. Pour la deuxième version, ajouter un nouveau moteur au serveur et distribuer les actions par `gameId`. Dans `GamesPage`, remplacer la sélection unique par un sélecteur de jeux. Les comptes, l’API authentifiée, la caméra, les scores et le journal peuvent rester communs.
