"""The Control Center's pages (#217): one list for simpleos-control-center (its sidebar, "simpleos-control-center
PAGE") and simpleos-search (Super+Space: "Display settings" opens that page) – before, the search had its own copy, and
a new or renamed page would have dropped out of it without a word.

(key, page title, its name in the search, icon, search words). The texts are marked with N_ and translated where
they are shown. The search words are English, German and French – Rofi matches them as typed, so the accented
French forms are there too.
"""
from .i18n import N_

PAGES = [
    ("wifi", N_("Wi-Fi"), N_("Wi-Fi settings"), "network-wireless",
     "wifi wlan wireless network internet netzwerk réseau sans-fil"),
    ("bluetooth", N_("Bluetooth"), N_("Bluetooth settings"), "bluetooth",
     "bluetooth pair pairing headphones kopfhörer appairer casque écouteurs"),
    ("sound", N_("Sound"), N_("Sound settings"), "audio-volume-high",
     "sound audio volume speaker output microphone mikrofon ton lautstärke son haut-parleur micro"),
    ("display", N_("Display"), N_("Display settings"), "video-display",
     "display screen monitor resolution refresh rate brightness night light scale scaling bildschirm anzeige auflösung "
     "helligkeit nachtlicht skalierung écran affichage résolution luminosité éclairage nocturne échelle"),
    ("appearance", N_("Appearance"), N_("Appearance settings"), "preferences-desktop-theme",
     "appearance theme dark light mode accent color wallpaper background design aussehen hintergrund apparence thème "
     "sombre clair couleur fond d'écran"),
    ("notifications", N_("Notifications"), N_("Notification settings"), "preferences-system-notifications",
     "notifications do not disturb dnd benachrichtigungen nicht stören ne pas déranger"),
    ("input", N_("Mouse & Touchpad"), N_("Mouse & touchpad settings"), "input-mouse",
     "mouse touchpad pointer speed tap scrolling maus souris pavé tactile pointeur vitesse défilement"),
    ("keyboard", N_("Keyboard"), N_("Keyboard settings"), "input-keyboard",
     "keyboard layout shortcuts tastatur tastaturlayout clavier disposition raccourcis"),
    ("printers", N_("Printers & Scanners"), N_("Printer & scanner settings"), "printer",
     "printer printing scanner scan drucker drucken imprimante imprimer numériser"),
    ("power", N_("Power"), N_("Power settings"), "battery",
     "power battery sleep screen off lock charge limit power mode energie akku bildschirmsperre alimentation batterie "
     "veille verrouillage énergie"),
    ("apps", N_("Apps"), N_("Default & startup app settings"), "preferences-desktop-default-applications",
     "apps default applications startup autostart standard programme applications par défaut démarrage"),
    ("datetime", N_("Date & Time"), N_("Date & time settings"), "preferences-system-time",
     "date time clock time zone datum uhrzeit uhr zeitzone heure horloge fuseau horaire"),
    ("language", N_("Language & Region"), N_("Language & region settings"), "preferences-desktop-locale",
     "language region formats locale sprache region formate langue région"),
    ("storage", N_("Storage & Backups"), N_("Storage & backup settings"), "drive-harddisk",
     "storage disk space clean backup restore point speicher festplatte sicherung wiederherstellung stockage disque "
     "espace sauvegarde restauration"),
    ("security", N_("Password & Security"), N_("Password & security settings"), "security-high",
     "password security firewall passwort sicherheit mot de passe sécurité pare-feu"),
    ("users", N_("Users"), N_("User account settings"), "system-users",
     "users user accounts account add user administrator picture automatic login benutzer konto konten anmelden "
     "utilisateurs compte administrateur connexion automatique"),
    ("system", N_("System & Updates"), N_("System & update settings"), "computer",
     "system about version updates drivers hardware info über système mises à jour pilotes matériel à propos"),
]
