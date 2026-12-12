# ✨ Luma · Chasse aux étoiles

**Luma transforme les objets du quotidien en constellations.** Choisis trois objets parmi neuf et photographie-les, ensemble ou séparément. Chaque cible reconnue devient une étoile à l’endroit où elle apparaît dans le cadre. En changeant le cadrage, tu peux dessiner une autre figure avec les mêmes objets.

**Luma 1.0.1 pour Android** · Flutter et Dart · FastAPI · YOLOX-S · Firebase<br>
[Installation](docs/installation.md) · [Architecture et API](docs/architecture.md) · [Tests et dépannage](docs/verification.md)

| Accueil | Choix des objets | Mon ciel |
| :---: | :---: | :---: |
| [<img src="docs/captures/accueil.jpg" width="240" alt="Accueil de Luma avec 500 points, la première place et une constellation sur cinq">](docs/captures/accueil.jpg) | [<img src="docs/captures/selection.jpg" width="240" alt="Neuf objets au choix, avec la tasse, la bouteille et le bol sélectionnés">](docs/captures/selection.jpg) | [<img src="docs/captures/mon-ciel.jpg" width="240" alt="Les cinq constellations et leurs indices, avec Le Phare débloqué">](docs/captures/mon-ciel.jpg) |

## Une photo, deux étoiles

La sélection peut changer à chaque partie. Pour cette chasse, le joueur a choisi un **clavier**, une **bouteille** et une **souris**. Dès le premier essai, YOLOX-S repère le clavier et la souris sur la même photo. Les deux cadres verts indiquent leur position. Il reste la bouteille à trouver.

| Cadrer | Confirmer la photo | Gagner 250 points |
| :---: | :---: | :---: |
| [<img src="docs/captures/camera.jpg" width="240" alt="Premier essai avec le clavier, la bouteille et la souris comme cibles">](docs/captures/camera.jpg) | [<img src="docs/captures/confirmation.jpg" width="240" alt="Aperçu du clavier et de la souris avant de choisir entre analyser et reprendre la photo">](docs/captures/confirmation.jpg) | [<img src="docs/captures/detection.jpg" width="240" alt="Deux cadres verts autour du clavier et de la souris, avec une confiance de 82 % pour chacun">](docs/captures/detection.jpg) |

Le clavier et la souris valent chacun **100 points**. Les retrouver ensemble rapporte **50 points de bonus**, soit **250 points** sur ce cliché. Les deux valeurs de 82 % indiquent la confiance du modèle pour chaque détection.

| Nouvelles cibles sur une même photo | Points des objets | Bonus | Total |
| :--- | ---: | ---: | ---: |
| Une | 100 | 0 | **100** |
| Deux | 200 | 50 | **250** |
| Trois | 300 | 100 | **400** |

- Une partie se termine après **trois découvertes** ou **huit essais**. Seules les photos envoyées pour analyse comptent. Un objet déjà trouvé ne rapporte plus de points.
- La flèche de retour permet de reprendre la chasse plus tard. **Terminer** enregistre les points acquis dès le premier essai.
- **Mon ciel** donne les indices pour collectionner les cinq figures du jeu. Pour dessiner **Le Sommet**, essaie de cadrer une bouteille entre une tasse et un bol, avec le centre de la bouteille au-dessus des deux autres objets.

## Compte et progression

Firebase Authentication gère l’inscription, la connexion, la restauration de session et la réinitialisation du mot de passe. Le journal conserve le résultat de chaque partie. Le classement se met à jour à la fin de la chasse et les ex æquo partagent le même rang.

| Connexion | Inscription | Journal | Classement |
| :---: | :---: | :---: | :---: |
| [<img src="docs/captures/connexion.jpg" width="174" alt="Écran de connexion avec accès à la récupération du mot de passe">](docs/captures/connexion.jpg) | [<img src="docs/captures/inscription.jpg" width="174" alt="Formulaire de création de compte avec prénom, nom, e-mail et mot de passe">](docs/captures/inscription.jpg) | [<img src="docs/captures/journal.jpg" width="174" alt="Une partie complète à 300 points en quatre essais et une partie à 200 points en huit essais">](docs/captures/journal.jpg) | [<img src="docs/captures/classement.jpg" width="174" alt="Première place avec 500 points en deux parties">](docs/captures/classement.jpg) |

Dans le journal, une première chasse rapporte **200 points** pour deux objets. La suivante complète **Le Phare** en quatre essais et ajoute **300 points**. Le classement affiche donc **500 points** pour deux parties.

Les sons et les notifications se règlent depuis le profil. Voici le résumé Android de la chasse réussie.

<p align="center">
  <a href="docs/captures/notification.jpg"><img src="docs/captures/notification.jpg" width="390" alt="Notification de Luma pour une constellation complète avec trois étoiles et 300 points"></a>
</p>

## Lancer Luma sur Android

En mode local, le téléphone communique par USB avec le PC qui héberge le serveur Python et les émulateurs Firebase. Le modèle est inclus dans le dépôt. La démo fonctionne sans compte Firebase cloud.

1. Installe Flutter avec Dart, Android Studio avec le SDK Android et ADB, Python 3.12 ou 3.13, Node.js avec npm et un JDK 21. Consulte les [versions testées](docs/installation.md).
2. Ouvre dans Android Studio le dossier qui contient [pubspec.yaml](pubspec.yaml). Active le débogage USB sur le téléphone, branche-le et autorise le PC.
3. Sous Windows, double-clique sur [Lancer-Android.cmd](Lancer-Android.cmd) ou exécute les commandes suivantes à la racine du projet.

```powershell
flutter pub get
python tool/local.py --android
```

Le lanceur compile et installe l’application, puis ouvre Luma lorsque les services sont prêts. Garde le câble branché et le terminal du serveur ouvert. Crée un compte de test et autorise la caméra au moment de jouer. Pour sauvegarder les parties locales avant l’arrêt, utilise `Ctrl+C` et attends la fin de l’export.

Pour lancer le projet avec **Run**, démarre [Lancer.cmd](Lancer.cmd), sélectionne ton **appareil Android** dans la barre d’outils et exécute [lib/main.dart](lib/main.dart).

## De la photo au classement

| Composant | Rôle | Code |
| --- | --- | --- |
| Flutter et Dart | Affichent la caméra, demandent la confirmation et envoient la photo en Base64 dans une requête HTTP JSON. | [Caméra](lib/camera_panel.dart) · [Client HTTP](lib/game_api.dart) |
| Python et FastAPI | Vérifient l’identité du joueur, valident les cibles, calculent le score et déterminent la constellation. | [API](backend/main.py) · [Règles du jeu](backend/game.py) |
| YOLOX-S et ONNX Runtime | Localisent les objets sur le serveur. Le centre de chaque cadre donne la position d’une étoile. | [Détection](backend/vision.py) · [Licence du modèle](backend/models/LICENSE) |
| Firebase Authentication et Cloud Firestore | Gèrent les comptes, les parties en cours, le journal privé et le classement partagé. | [Authentification](lib/auth_service.dart) · [Stockage](backend/store.py) · [Règles Firestore](firestore.rules) |

Le serveur analyse les images en mémoire. Il conserve une empreinte du cliché et le résultat de détection pour éviter de compter deux fois un même envoi dans une partie. Les photos ne sont pas enregistrées sur le serveur.

## Vérifier le projet

Arrête les services locaux avant de lancer les tests Python. Ils démarrent leurs propres émulateurs et utilisent des comptes fictifs.

```powershell
flutter analyze
flutter test
python tool/local.py --test
```

Le [guide d’installation](docs/installation.md) explique aussi comment [tester une partie complète](tool/live_test.dart) sans téléphone, de l’inscription à l’enregistrement des **400 points** dans Firestore.

## Documentation

- [Installation, lancement manuel et liaison USB](docs/installation.md)
- [Architecture, modèle et correspondance avec les TP](docs/architecture.md)
- [Configuration de Firebase cloud et déploiement](docs/firebase.md)
- [Captures Android](docs/captures/) · [Illustrations et scènes de test](docs/illustrations.md)

---

**USTHB · M2 IV · Systèmes mobiles (SEM) · 2026–2027**<br>
Cette version propose un jeu, *Chasse aux étoiles*. Le deuxième jeu prévu pour la remise finale reste à développer.
