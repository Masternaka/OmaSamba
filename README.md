![Vue d’ensemble](docs/overview.png)

# OmaSamba 0.4

Gestion d’un serveur de fichiers Samba autonome sur Omarchy. Les écrans agissent sur la machine locale. Le lancement seul n’installe rien et ne publie aucun dossier.

## Première configuration

1. Dans **Vue d’ensemble**, installer Samba puis le module d’administration. Le premier bouton demande à pacman d’installer le paquet Samba et ses dépendances. Le second installe le script intégré dans `/usr/local/libexec/omasamba-admin`. Une mise à jour du script nécessite de cliquer à nouveau sur ce bouton.
2. Dans **Paramètres**, choisir le groupe de travail et initialiser le serveur. Une configuration externe est accessible pour inspection avec **Valider la configuration**. OmaSamba refuse de l’écraser. L’édition est réservée aux fichiers qu’il génère et dont le contenu reste intact.
3. Dans **Utilisateurs**, saisir un identifiant Linux existant et un mot de passe Samba de 12 caractères minimum. Le module transmet les mots de passe à smbpasswd par l’entrée standard. Il ne crée et ne supprime aucun compte Linux.
4. Dans **Groupes**, créer au besoin un groupe Linux tel que `smb-studio` et ajouter ses membres. Les opérations de groupe modifient réellement les groupes locaux portant ce préfixe.
5. Dans **Partages**, sélectionner un sous-dossier existant de /srv, /home, /mnt, /media ou /run/media. Indiquer les lecteurs et les rédacteurs, par exemple `alex, @smb-studio`. L’accès invité est désactivé. Laisser le sous-réseau vide permet la connexion depuis tout réseau joignable sous réserve des contrôles d’accès. **Vérifier les droits** affiche les droits Linux et les ACL sans les modifier.
6. Dans **Services**, démarrer smb.service et, si souhaité, activer son démarrage automatique. Dans **Paramètres**, la règle UFW facultative vise uniquement TCP 445 pour un sous-réseau IPv4 privé de préfixe /16 ou plus spécifique. Elle ne met pas UFW en marche. Vérifier les autres règles existantes avant toute ouverture.
7. Depuis un autre poste, tester la lecture puis l’écriture avec les comptes concernés. La validation de la configuration ne garantit pas l’accès réel aux fichiers.

## Maintenance

**Charger les partages** actualise la liste et affiche la configuration effective. Le sélecteur permet de modifier ou retirer un partage. Retirer un partage conserve les fichiers. Un changement ne ferme pas automatiquement les sessions existantes.

Les changements passent par un fichier temporaire et testparm. Les copies précédentes sont conservées dans `/etc/samba/omasamba-backups`. Le service actif est rechargé après remplacement du fichier. En cas d’échec de cette commande, le module remet le fichier précédent. Dans **Paramètres**, **Valider la configuration** recharge aussi la liste des sauvegardes. La restauration concerne seulement smb.conf. Elle ne restaure ni comptes, ni données, ni règles réseau.

**Diagnostic** rassemble la configuration, l’état du serveur, les ports TCP en écoute et l’état UFW lorsque disponible. **Connexions** affiche les sessions et verrous fournis par smbstatus. Déconnecter une IP concerne toutes les sessions associées à cette adresse. **Journal** lit les 150 dernières lignes de smb.service selon les droits et la configuration du journal système. Le suivi actualise les résultats toutes les cinq secondes pendant dix minutes au maximum par autorisation. Quitter la page interrompt le suivi.

Dans **Réseau**, saisir `smb://serveur/partage` sans identifiants. Le montage utilise GVfs et le dialogue GTK de la session utilisateur.

## Montage à la connexion

Dans **Réseau**, monter d’abord le partage manuellement avec **Monter**. Si le bureau le propose, enregistrer les identifiants dans le trousseau. Sélectionner **Ajouter à la connexion** pour enregistrer l’adresse SMB dans `~/.config/omasamba/mounts.json`. Le fichier ne contient aucun mot de passe. Les adresses avec identifiants sont refusées.

Le service utilisateur `omasamba-mounts.service` essaie les adresses au début de la session graphique et réessaie les échecs après 12 secondes. L’accès dépend de la disponibilité du réseau, du trousseau et du serveur. Pour oublier une adresse, cliquer dessus puis sur **Retirer du démarrage**. Cette action conserve le montage courant. Retirer la dernière adresse désactive le service.

## Alertes en arrière-plan

Dans **Journal**, **Activer les alertes** démarre le service utilisateur `omasamba-alerts.service` pour cette session et les suivantes. Il suit les changements d’état de smb.service et les démontages des partages enregistrés via GVfs, même après fermeture de la fenêtre. Les notifications ne contiennent aucun identifiant ou chemin. Il ne teste pas en continu la joignabilité du NAS et ne lit pas les journaux privilégiés. **Désactiver les alertes** arrête aussi le service courant.

## ACL Linux

Ouvrir **Partages → ACL Linux** et sélectionner un dossier dont on est propriétaire. L’application n’élève pas les privilèges pour cette opération. Utiliser un compte local ou un groupe précédé de `@`. **Lecture seule** applique `r-x`, **Lecture et écriture** applique `rwx` et **Retirer l’entrée ACL** supprime la règle nominative. Retirer une entrée ne garantit pas le refus d’accès si d’autres droits restent applicables.

Seule l’ACL d’accès du dossier change. Les fichiers existants, les sous-dossiers, les ACL par défaut et les règles Samba ne changent pas. Le module refuse les liens symboliques, les changements qui élargiraient les droits effectifs d’autres entrées et les modifications des entrées de base. La dernière ACL est conservée dans `~/.local/state/omasamba/acl`. L’annulation est refusée si le dossier a changé depuis, par exemple après la création d’un fichier.


## Raccourcis

| Touche | Action |
| --- | --- |
| 1 à 9 | Changer de page hors des champs de saisie |
| F5 | Actualiser les services dans l’accueil ou Services |
| Ctrl+L | Ouvrir les ACL Linux |
| Ctrl+Maj+S | Confirmer la saisie d’un partage hors des champs |
| Échap | Fermer une confirmation ou quitter un champ |
| F1 | Afficher les raccourcis |
| Ctrl+Q | Quitter hors opération en cours |

## Développement

Prévoir CMake, C++20, Qt 6 Base, Declarative, SVG et Python 3. Les fonctions du bureau utilisent Polkit, systemd, xdg-desktop-portal, python-gobject, GTK 4 et gvfs-smb. Les commandes de diagnostic utilisent notamment acl et iproute2. Les notifications utilisent notify-send fourni par libnotify. Les deux unités systemd utilisateur sont désactivées par défaut. L’interface s’exécute sans privilèges.

```sh
bin/test
cmake --install build --prefix "$HOME/.local"
omasamba
```

Pour valider aussi les fichiers de test avec Samba, exécuter `OMASAMBA_TESTPARM=/usr/bin/testparm bin/test -V`. Les essais utilisent des dossiers temporaires et des doubles pour les comptes, le pare-feu et les commandes de service. Ils ne remplacent pas un essai avec deux machines et un serveur actif.
