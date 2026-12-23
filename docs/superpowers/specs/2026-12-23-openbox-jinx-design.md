# Bureau Openbox « Jinx » : conception

Statut : validé. Référence visuelle : maquette HTML (non versionnée, elle contient les images de l’utilisateur), validée le 23/12/2026 avec les icônes Mignon.

## But

Un bureau Openbox (X11) complet, dans l'esprit de Serpantinum, pour un usage personnel et pour le plaisir.
Interface en anglais. Installation par un seul script sur Arch, Fedora et Debian.

**Réussi si** le vrai bureau ressemble à la maquette, si tout se règle depuis Settings, et si l'installation n'abîme pas les configs existantes.

**Hors périmètre** : Wayland, tiling, centre de notifications, liste de fenêtres et tray dans la barre, fonds vidéo, favoris et mode aléatoire des fonds, thème Firefox, lecteur de musique sur le login.

**À éviter** : casser une config sans sauvegarde, rendre l'écran inutilisable après un mauvais réglage, bloquer l'accès à la session.

## Approches comparées

| Approche | Pour | Contre |
|---|---|---|
| **Quickshell + programme Rust (choisie)** | Le plus fidèle à la maquette ; musique, son, réseau, Bluetooth, batterie et notifications déjà fournis | Deux langages |
| 100 % Rust (Slint) | Un seul programme | Barre, dock, menus et services à refaire à la main |
| Quickshell seul, installeur Rust | Moins de code Rust | Quickshell ne gère ni les fenêtres ni les bureaux d'Openbox |

## Faits vérifiés

- Quickshell sait créer sous X11 des panneaux ancrés, qui réservent leur place, au-dessus ou en dessous des fenêtres (lu dans son code source, pas encore essayé avec Openbox).
- Sa liste de fenêtres ne couvre pas Openbox : c'est au programme Rust de la fournir.
- Versions disponibles :

| | Arch | Fedora | Debian |
|---|---|---|---|
| Quickshell | dépôts, 0.3.2 | COPR `errornointernet/quickshell` | 13 : backports 0.3.0 ; 14 : 0.3.2 |
| picom (12 minimum pour les animations) | 13 | 12.5 ou 13 | 12.5 ou 13 |
| betterlockscreen, i3lock-color | AUR | absents, à compiler | absents, à compiler |

- Mignon est sous licence AGPL-3.0. On l'installe depuis son dépôt, sans copier ses fichiers dans le nôtre.

Versions minimales visées : Fedora 43, Debian 13.

## Les morceaux

1. **Interface (Quickshell, QML)** : barre, lanceur, dock, panneau rapide, menu power, réglages, carrousel, notifications, widgets lecteur / paroles / horloge. Les widgets sont des panneaux placés sous les fenêtres. Musique, son, réseau, Bluetooth, batterie et notifications utilisent les modules de Quickshell.
2. **Programme Rust `dots`** : un démon lancé avec la session, et des commandes. Il parle à l'interface par une socket locale, en lignes JSON. Il gère :
   - fenêtres ouvertes, focus, fermeture et bureaux virtuels (EWMH) ;
   - écrans (RandR) : disposition, résolution, Hz, marche/arrêt ;
   - thèmes, palettes tirées du fond d'écran et fichiers de couleurs ;
   - fond d'écran, paroles, luminosité, verrouillage, raccourcis.
3. **Openbox** : fenêtres flottantes, thème de bordures généré, `rc.xml` qui contient les raccourcis et appelle `dots`.
4. **picom** : ombres, flou, coins arrondis, animations des fenêtres.
5. **SDDM** : thème QML avec l'image néon, horloge, utilisateur, mot de passe, bouton power.
6. **Verrouillage** : betterlockscreen, image néon nette, heure et anneau en bas.
7. **`install.sh`** : installation et désinstallation.

## Comportements

**Réglages.** Un seul fichier : `~/.config/dots/config.toml`. Settings l'écrit, et l'éditer à la main marche aussi. Un fichier invalide est ignoré avec une notification, et la dernière version correcte reste active.

**Thèmes.** Palette « Jinx » par défaut, en sombre et clair. S'y ajoutent « From wallpaper » et les six palettes de la maquette. Changer de fond ne recolore que si « From wallpaper » est choisi. Couleur de barre et dock réglable à part. Les couleurs s'appliquent à l'interface, Openbox, GTK, kitty et le prompt, et à Discord (Vencord) et Spotify (Spicetify) s'ils sont installés.

**Icônes.** Applications : Mignon, version claire ou sombre selon le thème, avec repli sur Adwaita si une icône manque. Symboles système (Wi-Fi, volume, power…) : couleur du thème.

**Dock.** Épinglés au départ : kitty, fichiers, navigateur, musique, Settings. Clic : ouvre ou met au premier plan. Clic droit dans le lanceur ou le dock : épingler / retirer. Masquable ; placé au-dessus de la barre si elle est en bas.

**Lecteur et paroles.** Tout lecteur MPRIS, pochette du morceau en cours. Paroles : fichier `.lrc` local d'abord, puis lrclib. Seuls le titre, l'artiste, l'album et la durée sont envoyés à lrclib. Résultats gardés en cache. Rien trouvé : « No lyrics found ».

**Écrans.** Après « Apply », une confirmation apparaît : sans réponse sous 15 secondes, l'ancien réglage revient. Le dernier écran allumé ne peut pas être éteint. La luminosité d'un écran externe n'apparaît que s'il accepte le réglage (DDC).

**Raccourcis par défaut.** Super + Espace : lanceur. Super + W : fonds. Super + H : Settings. Super + A : fermer. Super + Échap : power. Super + L : verrouiller. Super + Entrée : kitty. Super + ←/→ : bureaux. Super + P : lecture/pause. Modifiables dans Settings, avec alerte en cas de conflit.

**Images.** Le fond et l'image néon de l'utilisateur sont installés par défaut en local. Ils sont exclus de git, car ils appartiennent à leurs auteurs. Sans eux, un fond de la maquette prend le relais.

## Installation

- Détecte la distribution et s'arrête avec un message clair si elle n'est pas gérée.
- Montre ce qui va être installé et demande confirmation avant `sudo`.
- Sauvegarde chaque config existante dans un dossier daté ; `install.sh --uninstall` la restaure.
- Peut être relancé sans dégât.
- Active SDDM seulement après une question séparée, car cela remplace l'écran de connexion actuel.

## Erreurs

- Démon arrêté : l'interface reste affichée, le relance et le signale.
- Service absent (pas de batterie, pas de Bluetooth) : l'élément est caché.
- Pas de réseau : les paroles en cache et tout le reste fonctionnent.

## Vérification

- Tests Rust : config, palettes et contraste, lecture des `.lrc`, raccourcis et conflits, retour arrière des écrans.
- Bureau lancé dans un écran virtuel avec Openbox, et captures comparées à la maquette.
- `install.sh` essayé sur chaque distribution si des conteneurs sont disponibles ; sinon, ce sera dit clairement.
- À vérifier sur le vrai PC, impossible ici : flou et fluidité sur le GPU, plusieurs écrans et Hz, luminosité, Wi-Fi, Bluetooth, SDDM au démarrage.

## Risques

1. Interface Quickshell sous Openbox : essayée en tout premier. Si un point bloque, on s'arrête pour en parler.
2. Boutons de fenêtres Openbox en une seule couleur, moins lisses que sur la maquette.
3. Écrans aux Hz différents : X11 peut provoquer des saccades sur l'un d'eux.
4. i3lock-color à compiler sur Fedora et Debian : installation plus longue.

## Ordre de construction

Tout est livré ensemble, mais construit dans cet ordre : essai Quickshell + Openbox, démon Rust, barre et thèmes, lanceur et dock, panneaux et réglages, widgets, fonds d'écran, verrouillage et SDDM, thèmes des applications, installation.
