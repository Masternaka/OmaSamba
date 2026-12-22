# Audit OmaSamba 0.4

Analyse du dépôt : points forts, bugs prioritaires et améliorations proposées.

## Points forts

- Architecture claire : UI QML, cœur C++ (`Backend`, `Services`, `Theme`, `Translator`) et helpers Python séparés.
- Bonnes pratiques déjà en place : écriture atomique + `testparm`, sauvegardes, refus d'écraser un `smb.conf` externe (`helper/admin.py:99-103`), mots de passe passés par stdin, vérification du helper installé (`src/backend.cpp:37-42`), ACL avec rollback (`helper/access.py:80-120`), rendu en texte brut côté QML, tests Qt/Python présents.

## Bugs à corriger en priorité

1. **Rapport obsolète après arrêt du suivi**
   `Main.qml:95-103` appelle `backend.stopWatch()` puis `backend.clear()`, mais `clear()` ne fait rien tant que le processus tourne (`src/backend.cpp:46-51`). Le processus se termine ensuite et `finish()` conserve l'ancien rapport (`src/backend.cpp:60-69`), qui reste affiché sur la nouvelle page. Il faut différer le `clear()` ou vider le rapport/streaming dans `finish()`.

2. **`win.pending` n'est jamais remis à zéro**
   Défini dans `ask()` (`src/Main.qml:52`), il reste actif après `submit()`. Conséquence : chaque `completed` ultérieur relance les effets secondaires (`win.svc.refresh()` après un `install`, remise à zéro du formulaire de partage après un `add`, etc., `src/Main.qml:107-114`). À réinitialiser après utilisation.

3. **Sauvegardes non bornées et créées avant validation**
   `helper/admin.py:132-150` crée une entrée dans `/etc/samba/omasamba-backups` à chaque changement, y compris quand `testparm` ou le rechargement échoue ensuite (`helper/admin.py:153-166`). Prévoir une rétention (ex. 20 dernières), purger les sauvegardes inutiles et sauvegarder seulement après validation.

4. **Erreurs techniques brutes affichées à l'utilisateur**
   `helper/admin.py:257-259`, `helper/access.py:127-129` et `helper/session.py:181-183` affichent `str(exc)`. On obtient par exemple `getgrnam(): name not found`, une erreur `ipaddress` ou `[Errno 2] No such file or directory: '/usr/bin/ufw'`. Convertir les erreurs connues en messages compréhensibles (compte/groupe inconnu, outil absent, sous-réseau invalide) et garder le détail technique en journal.

5. **Validation incomplète côté UI**
   - `restore` n'exige pas de sauvegarde sélectionnée (`src/Main.qml:50`, `src/Main.qml:78`, `src/Main.qml:596-597`) : le confirm s'ouvre puis l'admin rejette.
   - `permissions`, `acl-show`, `acl-edit` sont `direct: true` ; certains champs vides partent au helper (`src/Main.qml:479-482`, `498`).
   - La validation des URI SMB est plus stricte dans `helper/session.py:17-24` que dans `src/backend.cpp:109-117` (segments `..`, encodage, etc.) : centraliser une seule validation pour `open`, `mount`, `unmount`, `login-*`.

## Sécurité et robustesse

- **Dépendance forte à Omarchy** : `src/backend.cpp:139-142` lance `/usr/share/omarchy/bin/omarchy-shell` en détaché et construit la commande avec `args.join(' ')`, puis `pkexec --disable-internal-agent`. Si le binaire Omarchy est absent ou si les arguments contiennent un jour des espaces, le flux polkit peut échouer silencieusement. Vérifier sa présence, prévoir un fallback et éviter le join de chaîne.
- **Montage GTK sans limite de durée** : `helper/mount.py` peut rester ouvert indéfiniment ; `Backend::launch()` garde alors `lock` (`src/backend.cpp:89-95`), l'application reste occupée sans moyen d'annuler. Ajouter un timeout ou un bouton d'annulation.
- **Portail de fichiers** : `Backend::choose()` (`src/backend.cpp:152-170`) ne déconnecte pas la connexion `Response` après coup et ne gère pas la course entre l'appel et l'abonnement. Stocker et libérer la connexion, et se prémunir du chemin de requête prédit.
- **Surveillance des alertes** : `helper/session.py:137-170` ne protège pas `LoadUnit`, `get_root()` ni `profiles()` dans le callback `mount-removed` ; un `mounts.json` corrompu ou un montage sans racine peut faire échouer/crasher le service. À entourer de `try`.
- **Durée du service de montage** : `RuntimeMaxSec=5min` (`share/omasamba-mounts.service.in:8`) peut être dépassé avec plusieurs profils, car chaque `gio mount` a un timeout de 20 s et il y a deux passes (`helper/session.py:109-124`). Adapter le timeout ou le calcul des tentatives.
- **Translations des notifications dupliquées** : `helper/session.py:85-95` code en dur uniquement `fr`, `da`, `ar` et `en`, en parallèle des catalogues JSON. Risque de divergence ; partager les catalogues ou un fichier de chaînes.
- **Deux copies de `session.py`** : le script est embarqué dans le binaire (`src/resources.qrc:5`) et aussi installé dans `share/omasamba` (`CMakeLists.txt:45`), utilisé par les unités systemd. Une mise à jour incomplète peut faire coexister deux versions ; clarifier le mode d'installation ou vérifier la version.

## Maintenabilité et UX

- **`src/Main.qml` monolithique (666 lignes)** : extraire les pages (Vue d'ensemble, Partages, Utilisateurs, Réseau, Sessions, Activité, Paramètres, Services) et les composants communs (`Sheet`, `Cmd`, `ServiceView`) dans des fichiers séparés. Cela simplifiera les tests QML et les évolutions.
- **Chaînes concaténées non traduisibles proprement** : `qsTr("Free space")+" / "+...`, `"At boot" + " · " + ...`, `"At login" + ...` (`src/Main.qml:407`, `545`, `579`, `232`). Utiliser des chaînes complètes avec `%1`/`%2` pour permettre un ordre différent selon la langue.
- **Couverture linguistique** : le `Translator` gère de nombreuses langues Omarchy (`src/translator.cpp:55-85`), mais seuls `en`, `fr`, `da`, `ar` sont embarqués (`src/resources.qrc:9-12`). Ajouter les catalogues manquants ou documenter le périmètre.
- **Accessibilité** : champs identifiés uniquement par leur `placeholderText` (`src/Main.qml:120-124`) ; ajouter des labels persistants ou `Accessible.name`, un bouton par défaut dans les confirmations, et vérifier le contraste de `win.muted`. Les flèches `→` ne sont pas miroitées en RTL.
- **Aide incohérente avec le README** : l'écran des raccourcis (`src/Main.qml:656-661`) omet `Échap` et `?`, contrairement au README. `docs/services.png` n'est référencé nulle part.
- **Confirmation des actions destructives** : préciser dans les libellés que retirer un partage conserve les fichiers et ne supprime aucun compte Linux, et que `allow` nécessite une vérification des règles UFW existantes.
- **Navigation pendant le suivi** : les boutons de navigation restent actifs pendant `watching` (`src/Main.qml:351`) mais les raccourcis clavier sont désactivés par `free` (`win.free` exige `!backend.busy`). Harmoniser le comportement.
- **Performance mineure** : `storage()` appelle `QStorageInfo::root().bytesAvailable()` et est réévalué à chaque émission de `Backend::changed` (`src/backend.cpp:43-45`, `src/Main.qml:407`), y compris toutes les 5 secondes pendant un suivi.

## Tests, CI et packaging

- **Tests de validation manquants** : `tests/test_admin.py:20` remplace `folder` par `Path` et `account` par `str`, ce qui court-circuite précisément les contrôles de sécurité (chemins autorisés, liens symboliques, dossiers cachés, comptes). Ajouter des tests directs de `folder()`, `account()`, `members()`, `private_net()`, ainsi que des cas pour `groups`, `join/leave`, `disconnect`, `logs`, `diagnose`, `permissions`, `allow/revoke`, la rétention des sauvegardes et les erreurs attendues.
- **Tests de `session.py` à compléter** : `monitor()`/DBus, `mount-removed`, `message()`, `mount()`, `session-status`, `mount.py` ne sont pas couverts.
- **CI** : `.github/workflows/test.yml` ne lance ni lint Python (`ruff`), ni `shellcheck`, ni `qmllint`, ni ASan/UBSan, et ne vérifie pas le packaging. Ajouter au minimum un lint et une vérification `qmllint`/`ruff` ; le build Arch est déjà bien pensé.
- **CMake** : ajouter `VERSION` au projet et réutiliser `PROJECT_VERSION` dans `src/main.cpp:20` (sinon version dupliquée avec le README) ; rendre Qt6::Test et Python optionnels via `include(CTest)`/option `BUILD_TESTING` pour un build de distribution sans dépendances de test (`CMakeLists.txt:12`, `42-55`).
- **Packaging** : le commentaire de `CMakeLists.txt:35` mentionne un paquet Arch, mais le dépôt ne contient ni `PKGBUILD`/`.SRCINFO`, ni métadonnées AppStream (`metainfo.xml`), ni documentation de désinstallation (helper, sauvegardes, unités systemd, `mounts.json`, état ACL). Ajouter ces éléments.
- **README** : ajouter une section architecture/sécurité (rôle du helper root, polkit, fichiers modifiés, limites de restauration) et les étapes de désinstallation.
