# Firebase local et Firebase cloud

## Démonstration locale

L’APK de test utilise le projet fictif `demo-luma-sem`. En l’absence de `google-services.json`, le client Flutter crée l’application Firebase **par défaut** avec `name: defaultFirebaseAppName` et `demoProjectId`. Firestore consulte cette application lors de son premier accès. Si Android a déjà initialisé une application cloud par défaut, la démo crée une instance distincte et garde les deux sessions séparées.

L’application relie Authentication et Firestore à leurs émulateurs et conserve les adresses USB sans réécriture vers `10.0.2.2`. Le serveur Python fixe les deux hôtes sur la boucle locale uniquement lorsque `LUMA_LOCAL=1`. C’est le mode de `python tool/local.py`.

La [suite d’émulation Firebase](https://firebase.google.com/docs/emulator-suite/install_and_configure) permet de tester localement la [connexion](https://firebase.google.com/docs/emulator-suite/connect_auth) et [Firestore](https://firebase.google.com/docs/emulator-suite/connect_firestore). Les liens de réinitialisation sont affichés par l’émulateur Auth dans le terminal. Utilisez uniquement des informations fictives. Les données exportées dans `.local/data` restent sur le PC. Ne partagez pas ce dossier.

## Préparer un projet Firebase de l’équipe

Aucune configuration cloud personnelle n’est incluse dans cette livraison. Procédez sur un projet dédié à Luma.

1. Dans la [console Firebase](https://console.firebase.google.com/), créez ou choisissez le projet et notez son identifiant.
2. Ajoutez l’application Android **dz.usthb.luma**. Téléchargez son fichier `google-services.json` dans `android/app/`. Le script Gradle applique le plugin Google Services dès que le fichier existe. [Configuration Android officielle](https://firebase.google.com/docs/android/setup).
3. Dans Authentication, activez [E-mail et mot de passe](https://firebase.google.com/docs/auth/flutter/password-auth). Créez la base Firestore par défaut en mode natif.
4. Comparez les [règles de sécurité](https://firebase.google.com/docs/firestore/security/get-started) du projet à `firestore.rules`. La publication remplace les règles de la base ciblée. Sur un projet partagé, fusionnez d’abord les règles nécessaires aux autres applications.
5. Une fois le projet et les règles vérifiés, exécutez les commandes suivantes depuis la racine. Remplacez `ID_DU_PROJET` par la valeur de la console.

```powershell
npx --yes firebase-tools@15.39.0 login
npx --yes firebase-tools@15.39.0 deploy --only firestore:rules --project ID_DU_PROJET
```

## Serveur de l’équipe

Déployez `backend/` avec le modèle et le fichier de versions verrouillées en gardant la racine du dépôt comme dossier de travail. Python 3.13 est la version vérifiée. Le service doit être joignable en HTTPS depuis les téléphones. Utilisez l’identité de service de l’hébergement lorsqu’elle est disponible. Accordez uniquement les droits nécessaires au serveur sur la base visée.

Pour tester sur un serveur de développement avec des [identifiants d’application par défaut](https://firebase.google.com/docs/admin/setup), stockez la clé Admin en dehors du dépôt et du dossier du téléphone. Exemple PowerShell dans un nouveau terminal, avec son chemin à adapter.

```powershell
python -m venv backend/.venv
backend\.venv\Scripts\python.exe -m pip install -r backend/requirements.lock.txt
$env:GOOGLE_APPLICATION_CREDENTIALS = 'C:\cles-privees\service-luma.json'
$env:GOOGLE_CLOUD_PROJECT = 'ID_DU_PROJET'
backend\.venv\Scripts\python.exe -m uvicorn backend.main:app --host 127.0.0.1 --port 18000
```

Le serveur précédent écoute localement. Pour un accès distant, placez-le derrière un point d’entrée HTTPS de votre hébergeur. Ne définissez aucune variable `LUMA_LOCAL`, `FIREBASE_AUTH_EMULATOR_HOST` ou `FIRESTORE_EMULATOR_HOST` dans l’environnement cloud. Le serveur vérifie les [jetons d’identité Firebase](https://firebase.google.com/docs/auth/admin/verify-id-tokens). Les clés privées ne doivent figurer ni dans les ressources Flutter ni dans les paramètres Dart.

## Client cloud

Compilez une nouvelle version après ajout de `google-services.json`. Fournissez l’URL HTTPS du serveur sans barre finale et sans suffixe `/v1`. L’exemple ci-dessous utilise un domaine réservé à remplacer.

```powershell
flutter pub get
flutter run --dart-define=LUMA_API=https://api.example.com
```

Dans Android Studio, le même argument peut être ajouté au champ **Additional run args** de la configuration Flutter. Sans `LUMA_API`, le mode debug reste local. Les modes profile et release exigent l’URL HTTPS. Le binaire de test fourni ne change pas de serveur après installation.

## Avant une mise en ligne publique

Validez un compte de test, une réinitialisation réelle, les lectures privées et le classement sur le projet cible. Protégez l’API par limitation de débit, configurez une politique de rétention des reçus et préparez une clé de signature de publication. Les tests livrés utilisent les émulateurs de développement et ne déploient rien.
