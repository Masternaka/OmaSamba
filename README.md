![Tableau de bord de démonstration](docs/overview.png)

# OmaSamba 0.1

Simulateur de gestion Samba pour Omarchy, en C++20 et Qt Quick. Le thème et la langue suivent le bureau. Les données sont fictives et disparaissent à la fermeture. L’application ne contacte aucun serveur et ne modifie ni les comptes Linux ni la configuration Samba.

## Essayer

Ouvrir **OmaSamba** depuis le lanceur. Dans **Partages**, ajouter un nom unique et un chemin absolu comme `/srv/photos-2026`. Cocher **Lecture et écriture** pour autoriser les modifications dans la simulation. Ouvrir le **Journal** pour retrouver les actions.

Les comptes, groupes et montages distants se modifient de la même manière. La liste des membres est un texte séparé par des virgules. Les chemins et adresses sont des exemples, sans vérification sur disque ou sur le réseau. L’arrêt simulé du serveur ferme les sessions de démonstration. Les paramètres permettent de relancer ce serveur.

| Touche | Action |
| --- | --- |
| 1 à 8 | Changer de section |
| Espace ou Ctrl+N | Ajouter une entrée |
| Ctrl+E | Modifier la première entrée |
| Ctrl+Z ou Ctrl+Maj+Z | Annuler ou rétablir une action validée |
| ? ou Échap | Afficher l’aide ou fermer un dialogue |
| Q | Quitter et réinitialiser la démo |

## Développement

Sur Arch Linux, prévoir base-devel, cmake, qt6-base, qt6-declarative, qt6-svg et une police système. Le script de test compile aussi le binaire.

```sh
bin/test
cmake --install build --prefix "$HOME/.local"
omasamba
```

Le modèle en mémoire se trouve dans `src/backend.cpp`, l’interface dans `src/Main.qml` et les traductions dans `src/i18n`. Les tests Qt couvrent le modèle, les traductions, le thème et les interactions clavier et souris.

## Suite prévue

Détecter Samba et lire son état, puis isoler les opérations privilégiées derrière Polkit. Avant toute écriture réelle, prévoir la sauvegarde, la validation de la configuration complète, un test d’accès et la restauration en cas d’échec.
