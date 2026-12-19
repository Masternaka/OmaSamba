![État des services](docs/services.png)

# OmaSamba 0.2

OmaSamba ouvre la page **Services** (touche **9**). Elle affiche les unités systemd de cet ordinateur. Les autres pages restent des simulations indépendantes.

## Services réels

L’état est actualisé à l’ouverture de la page, au retour dans la fenêtre, après une commande et avec **F5**. Une unité active peut être désactivée au démarrage, et inversement. Démarrer, arrêter et redémarrer agissent immédiatement. Activer ou désactiver au démarrage modifie la configuration persistante du service.

Chaque action demande confirmation avant de passer par systemctl et les autorisations du système. Une interruption peut couper des connexions. Le raccourci d’annulation de la démo ne s’applique pas à ces actions.

| Unité | Fonction |
| --- | --- |
| smb.service | Serveur de fichiers autonome |
| nmb.service | Découverte NetBIOS |
| winbind.service | Comptes de domaine |
| wsdd.service ou wsdd2.service | Découverte Windows |
| avahi-daemon.service | Découverte mDNS, également utilisée par d’autres applications |

Les unités absentes ou masquées ne proposent aucune commande. Cette version n’installe aucun paquet et ne configure ni les partages ni le pare-feu. Un service actif ne garantit pas qu’un client accède au partage.

## Démonstration

![Tableau de bord de démonstration](docs/overview.png)

Ouvrir **OmaSamba** depuis le lanceur. Dans **Partages**, ajouter un nom unique et un chemin absolu comme `/srv/photos-2026`. Cocher **Lecture et écriture** pour autoriser les modifications dans la simulation. Ouvrir le **Journal** pour retrouver les actions.

Les comptes, groupes et montages distants se modifient de la même manière. La liste des membres est un texte séparé par des virgules. Les chemins et adresses sont des exemples, sans vérification sur disque ou sur le réseau. L’arrêt simulé du serveur ferme les sessions de démonstration. Les paramètres permettent de relancer ce serveur.

| Touche | Action |
| --- | --- |
| 1 à 9 | Changer de section |
| Espace ou Ctrl+N | Ajouter une entrée |
| Ctrl+E | Modifier la première entrée |
| Ctrl+Z ou Ctrl+Maj+Z | Annuler ou rétablir une action validée |
| ? ou Échap | Afficher l’aide ou fermer un dialogue |
| Q | Quitter et réinitialiser uniquement la démo |

## Développement

Sur Arch Linux, prévoir base-devel, cmake, qt6-base, qt6-declarative, qt6-svg et une police système. Le script de test compile aussi le binaire.

```sh
bin/test
cmake --install build --prefix "$HOME/.local"
omasamba
```

La gestion systemd se trouve dans `src/services.cpp`. Le modèle en mémoire se trouve dans `src/backend.cpp`, l’interface dans `src/Main.qml` et les traductions dans `src/i18n`. Les tests Qt couvrent le modèle, les traductions, le thème et les interactions clavier et souris.

## Suite prévue

Lire la configuration Samba et préparer une gestion des partages avec Polkit. Avant toute écriture réelle, prévoir la sauvegarde, la validation de la configuration complète, un test d’accès et la restauration en cas d’échec.
