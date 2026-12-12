# Démonstration et vérifications

## Essai rapide en groupe

Préparez une tasse à anse, une bouteille et un bol, sur une table bien éclairée. Disposez la bouteille entre les deux autres objets et un peu en arrière. Cadrez les trois en entier pour obtenir une forme en pointe.

1. Créez un compte fictif, fermez l’application puis rouvrez-la pour vérifier la restauration de session.
2. Dans **Mon ciel**, relevez la forme du Sommet. Dans le profil, autorisez les notifications.
3. Lancez la partie avec les trois objets présélectionnés. Prenez une photo, contrôlez l’aperçu, puis choisissez **Reprendre la photo**. Le compteur doit rester au premier essai.
4. Validez un objet hors sélection. Vérifiez le son d’erreur. Recommencez avec les trois objets. Si les trois sont reconnus, le résultat doit être de 400 points, dont 100 de bonus. Le nombre de tentatives inclut l’essai manqué.
5. Vérifiez que le journal garde la date, le nom du jeu, le nombre de tentatives, le score et la forme. Ouvrez le classement puis inscrivez un deuxième joueur pour comparer les rangs.
6. Débutez une autre partie. Quittez-la avec la flèche puis choisissez **Reprendre la partie**. Terminez après une seule découverte pour vérifier le cumul des 100 points.
7. Pour tester la récupération du compte, utilisez **Mot de passe oublié ?**. En local, le lien se trouve dans le terminal du serveur.

## Images utiles aux essais

Les fichiers ci-dessous restent côté serveur. Ils peuvent être affichés sur l’écran d’un PC pour une démonstration avec l’appareil photo. Les résultats d’une nouvelle capture peuvent varier selon les reflets, le recadrage, le flou ou l’exposition.

| Scène synthétique testée | Détections sur le fichier original, arrondies |
| --- | --- |
| [Pause](../backend/tests/pause.png) | Tasse 95 %, bol 92 %, bouteille 91 % |
| [Bureau](../backend/tests/bureau.png) | PC portable 97 %, clavier 95 %, souris 95 %, livre 85 % |
| [Lecture](../backend/tests/lecture.png) | Chaise 97 %, sac à dos 64 %. Le livre ouvert a obtenu environ 33 %, sous le seuil de 40 % |

Ces valeurs sont les confiances de détection sur trois exemples, sans mesure de précision sur un jeu de données indépendant. Pour le livre, présentez le dos ou plusieurs livres empilés. Pour le clavier, utilisez un clavier externe. Si l’appareil photo est trop près, reculez et laissez une marge autour de l’objet.

## Contrôles effectués sur ce PC

| Contrôle | Résultat |
| --- | --- |
| Analyse Flutter | Aucune anomalie signalée |
| Flutter et Dart | 11 tests réussis, dont deux démarrages avec et sans configuration cloud Android simulée, navigation en français, validation, rangs à égalité, reprise, refus de permission simulé et panne réseau simulée |
| Python, lanceur et Firebase local | 15 tests réussis avec les vraies règles Firestore, le modèle ONNX, deux comptes fictifs et des requêtes concurrentes. Quatre tests vérifient le lanceur avec des commandes ADB simulées |
| Test HTTP réel depuis Dart | Inscription, authentification, partie, 400 points, journal, classement et demande de lien de réinitialisation |
| Compilation | APK debug pour arm64-v8a, armeabi-v7a et x86_64. Signature vérifiée avec apksigner et contenu contrôlé avec aapt |
| Rendus | Écrans Flutter testés à 320, 390 et 600 pixels logiques de large. Les PNG proviennent du rendu de widgets à 390 pixels de large |

Sur un téléphone Android 16, le débogueur de la version 1.0.0 a montré l’erreur `[core/no-app]` au premier accès à Firestore. L’API de détection répondait et les trois ports USB étaient reliés. Le même test de démarrage Flutter échoue avec les anciens fichiers et affiche la connexion avec la correction 1.0.1. Il utilise les classes Dart de FlutterFire et simule l’interface native.

## Exemple sur téléphone Android

Les [captures du 12 décembre 2026](captures/) illustrent deux étapes du jeu en mode local.

- La [photo avant envoi](captures/confirmation.jpg) et le [résultat de l’analyse](captures/detection.jpg) montrent la même scène. Le clavier et la souris sont reconnus au premier essai, avec une confiance affichée de 82 % chacun. Deux nouvelles cibles et un bonus de 50 points donnent 250 points. La bouteille reste à trouver.
- Le [journal](captures/journal.jpg) montre deux parties antérieures, une chasse partielle à 200 points et une chasse complète à 300 points. Leur somme correspond aux 500 points du [classement](captures/classement.jpg). La [notification Android](captures/notification.jpg) récapitule la partie complète.

Les captures ne permettent pas d’évaluer le son, les transitions en arrière-plan ni la restauration de session après fermeture. Ces contrôles figurent dans le scénario de démonstration. Le déploiement cloud se configure [séparément](firebase.md).

## Dépannage

| Symptôme | Vérification |
| --- | --- |
| `No Windows desktop project configured` | Le sélecteur de Flutter doit afficher l’appareil Android. Pour compiler directement depuis le PC, ouvrir `Lancer-Android.cmd` |
| « Initialisation impossible. Vérifie la configuration Firebase et le serveur. » | C’est le message de la version 1.0.0. Installer l’APK 1.0.1 ou lancer le nouveau code sur Android. Le mode de démo fonctionne sans `google-services.json` |
| Serveur déjà démarré lors du branchement | Relancer `Lancer.cmd` ou exécuter `python tool/local.py --connect` pour rétablir les trois redirections |
| Le script ne trouve aucun téléphone | Vérifier `flutter devices`, l’autorisation de débogage et le câble USB. Le script s’attend à un seul appareil prêt si aucun identifiant n’est précisé |
| L’écran de connexion signale une erreur | Vérifier les trois ports et rétablir la liaison avec `python tool/local.py --connect` |
| Le profil fonctionne, le jeu ne charge pas | Ouvrir [l’état de l’API](http://127.0.0.1:18000/health) et vérifier que le fichier ONNX est présent |
| Caméra refusée | Autoriser la caméra dans les paramètres Android de Luma, puis revenir au jeu |
| Notification absente | Activer les notifications dans le profil et dans les permissions Android |
| Erreur de port au démarrage | Arrêter l’instance précédente avec Ctrl+C avant de lancer les tests isolés |
| Une installation Android échoue après recompilation sur un autre poste | Vérifier que les deux APK portent la même signature. Les clés debug diffèrent entre postes |

## Profilage proposé pour le TP6

Dans Android Studio, ouvrir **View → Tool Windows → Profiler** et attacher le processus `dz.usthb.luma` sur un appareil. Comparer 30 secondes à l’accueil, 30 secondes de caméra ouverte, cinq captures successives puis le retour à l’accueil. Noter l’utilisation CPU, les allocations mémoire, l’activité réseau, les événements du ramasse-miettes dans Logcat et les indicateurs d’énergie disponibles. Répéter après mise en arrière-plan pour vérifier la libération de la caméra. Ces mesures doivent être réalisées sur l’appareil de l’équipe.
