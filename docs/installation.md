# Installer et lancer Luma

[Retour au README](../README.md) · [Dépannage](verification.md) · [Firebase cloud](firebase.md)

Luma s’exécute sur Android. En mode local, le PC fait tourner l’API de jeu, le modèle YOLOX-S et les émulateurs Firebase. Le lanceur configure trois redirections ADB. Le téléphone peut donc joindre ces services avec un câble USB, sans exposer les ports sur le réseau local.

## Préparer le poste

| Outil | Configuration de développement |
| --- | --- |
| Flutter et Dart | Flutter 3.47.7 et Dart 3.13.5 |
| Android Studio | Extensions Flutter et Dart, SDK Android 37, NDK 30.0.16248370, Platform-Tools avec ADB |
| Android | API minimale 24, API cible 36 |
| Serveur | Python 3.13. Le lanceur accepte également Python 3.12 pour les dépendances verrouillées |
| Émulateurs Firebase | Node.js 24 avec npm, JDK 21, Firebase CLI 15.39.0 installé par le lanceur |

Ouvre le dossier qui contient [pubspec.yaml](../pubspec.yaml). Dans un terminal à la racine, vérifie les outils puis récupère les dépendances Flutter.

```powershell
flutter doctor -v
flutter pub get
python --version
node --version
npm --version
java -version
```

Le premier démarrage nécessite une connexion Internet pour installer les dépendances et les émulateurs. Le script prépare les paquets Python dans `backend/.venv` et Firebase CLI dans `.local/firebase`. Le fichier du modèle se trouve déjà dans `backend/models/yolox_s.onnx`.

## Téléphone Android sous Windows

1. Active les options pour développeurs et le débogage USB. Connecte le téléphone déverrouillé avec un câble de données et accepte la demande d’autorisation sur l’appareil.
2. Vérifie que `flutter devices` affiche le téléphone. ADB est recherché dans le `PATH`, puis dans le SDK défini par `ANDROID_HOME` ou, à défaut, dans le dossier standard de Windows.
3. Double-clique sur [Lancer-Android.cmd](../Lancer-Android.cmd) ou exécute `python tool/local.py --android`. Le script installe la version de débogage et ouvre Luma lorsque les services sont prêts. Accepte la mise à jour sur le téléphone si Android le demande.
4. Choisis **Créer un compte** et utilise des identifiants de test. En cas d’oubli du mot de passe, le lien de réinitialisation apparaît dans le terminal de l’émulateur Authentication.
5. Pour activer les notifications ou couper le son, touche tes initiales sur l’accueil. Ouvre **Mon ciel** pour consulter les indices, puis **Jouer** pour choisir trois cibles et autoriser la caméra.

Si plusieurs appareils sont connectés, relève leur identifiant avec `flutter devices` et remplace `IDENTIFIANT_ANDROID` dans la commande suivante.

```powershell
python tool/local.py --android --serial IDENTIFIANT_ANDROID
```

### Avec Android Studio ou un APK déjà installé

Double-clique sur [Lancer.cmd](../Lancer.cmd) pour relier les ports et démarrer les services. Attends `Application startup complete`, puis ouvre l’APK installé ou exécute [lib/main.dart](../lib/main.dart) avec **Run**. Dans Android Studio, choisis le téléphone Android comme cible. Si l’installation USB échoue, le script conserve l’application existante. Un APK de débogage compilé se trouve dans `build/app/outputs/flutter-apk/app-debug.apk`.

Pour reproduire le lancement manuel, ouvre deux terminaux à la racine du projet.

**Terminal 1 · Serveur et liaison USB**

```powershell
python tool/local.py --usb
```

**Terminal 2 · Application**

```powershell
flutter devices
flutter run -d IDENTIFIANT_ANDROID
```

Avec plusieurs appareils, ajoute `--serial IDENTIFIANT_ANDROID` au premier terminal et utilise le même identifiant dans le second.

### Avec un émulateur Android Studio

Démarre l’appareil virtuel. Le lanceur accepte un émulateur Android visible par ADB. Pour utiliser directement l’adresse du PC depuis l’appareil virtuel, lance `python tool/local.py` puis `flutter run -d IDENTIFIANT_ANDROID --dart-define=LUMA_HOST=10.0.2.2` dans un second terminal.

## Services et sauvegarde

| Service | Adresse locale | Utilisation |
| --- | --- | --- |
| FastAPI | [État du serveur](http://127.0.0.1:18000/health) · [API interactive](http://127.0.0.1:18000/docs) | Détection, validation et calcul des points |
| Authentication | `127.0.0.1:19099` | Comptes et liens de test |
| Firestore | `127.0.0.1:18080` | Profils, scores et parties |

- **Câble débranché** — Reconnecte l’appareil, puis exécute `python tool/local.py --connect` dans un second terminal pour rétablir la liaison. Les services restent en cours d’exécution.
- **Arrêt normal** — Garde le terminal du serveur ouvert pendant la partie. Utilise `Ctrl+C` puis attends la fin de l’export dans `.local/data`. Le prochain lancement importe les comptes et les parties sauvegardés.
- **Partage du projet** — Conserve `.local/`, `backend/.venv/`, les fichiers de configuration cloud et les clés de signature hors du dépôt. Les comptes locaux servent uniquement aux essais.

## Compilation et tests

Pour construire l’APK sans l’installer, exécute `flutter build apk --debug`. Le fichier de débogage utilise la signature du poste de compilation. Pour changer d’environnement ou déployer le serveur en HTTPS, consulte le [guide Firebase](firebase.md).

Pour vérifier le client Dart avec une vraie requête HTTP, lance `python tool/local.py` et attends le démarrage du serveur. Exécute ensuite cette commande dans un autre terminal.

```powershell
flutter test tool/live_test.dart
```

Ce test ajoute un compte fictif et une partie locale. Il attend trois étoiles, 400 points et la constellation **Le Sommet** en un essai.

Les [captures Android du README](captures/) sont distinctes des [rendus des tests Flutter](apercus/). Pour régénérer les rendus de widgets, exécute `flutter test --dart-define=LUMA_PREVIEWS=true`. Pour recalculer les données de test de `test/fixture.json` après installation des dépendances Python, utilise `backend\.venv\Scripts\python.exe -m tool.fixture`.
