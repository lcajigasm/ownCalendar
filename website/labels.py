LANGS = {'es':'Español','en':'English','fr':'Français','de':'Deutsch','it':'Italiano'}
GROUPS = {'basics':['start','calendar','migration','sources','meetings'],
          'services':['sync','booking','automation','extensions'],
          'reference':['shortcuts','privacy','development','performance','coverage','plan']}
TEXT = """
docs|Documentación|Documentation|Documentation|Dokumentation|Documentazione
home|Inicio|Home|Accueil|Startseite|Home
search|Buscar en la documentación|Search documentation|Rechercher dans la documentation|Dokumentation durchsuchen|Cerca nella documentazione
language|Idioma|Language|Langue|Sprache|Lingua
theme|Cambiar tema|Switch theme|Changer de thème|Design wechseln|Cambia tema
menu|Menú|Menu|Menu|Menü|Menu
skip|Ir al contenido|Skip to content|Aller au contenu|Zum Inhalt|Vai al contenuto
basics|Guía de uso|User guide|Guide d’utilisation|Benutzerhandbuch|Guida all’uso
services|Integraciones|Integrations|Intégrations|Integrationen|Integrazioni
reference|Referencia|Reference|Référence|Referenz|Riferimento
start|Primeros pasos|Getting started|Premiers pas|Erste Schritte|Primi passi
calendar|Vistas y navegación|Views and navigation|Vues et navigation|Ansichten und Navigation|Viste e navigazione
migration|Migración y copias|Migration and backups|Migration et sauvegardes|Migration und Backups|Migrazione e backup
sources|Contactos y suscripciones|Contacts and subscriptions|Contacts et abonnements|Kontakte und Abonnements|Contatti e iscrizioni
meetings|Reuniones y viajes|Meetings and travel|Réunions et trajets|Besprechungen und Anreise|Riunioni e spostamenti
sync|Sincronización|Sync|Synchronisation|Synchronisierung|Sincronizzazione
booking|Reservas y sondeos|Bookings and polls|Réservations et sondages|Buchungen und Umfragen|Prenotazioni e sondaggi
automation|Automatización y MCP|Automation and MCP|Automatisation et MCP|Automatisierung und MCP|Automazione e MCP
extensions|Widgets y extensiones|Widgets and extensions|Widgets et extensions|Widgets und Erweiterungen|Widget ed estensioni
shortcuts|Atajos y comandos|Shortcuts and commands|Raccourcis et commandes|Kurzbefehle und Befehle|Scorciatoie e comandi
privacy|Datos y privacidad|Data and privacy|Données et confidentialité|Daten und Datenschutz|Dati e privacy
development|Desarrollo y pruebas|Development and tests|Développement et tests|Entwicklung und Tests|Sviluppo e test
performance|Rendimiento|Performance|Performances|Leistung|Prestazioni
coverage|Matriz de funciones|Feature matrix|Tableau des fonctions|Funktionsübersicht|Matrice delle funzioni
plan|Plan de implementación|Roadmap|Feuille de route|Entwicklungsplan|Piano di sviluppo
welcome|Guía de|Guide to|Guide de|Handbuch für|Guida a
intro|Instala el prototipo para Mac, organiza tus calendarios y conecta tus herramientas paso a paso.|Set up the Mac prototype, organize your calendars and connect your tools step by step.|Installez le prototype pour Mac, organisez vos calendriers et connectez vos outils pas à pas.|Installiere den Mac-Prototyp, organisiere deine Kalender und verbinde deine Tools Schritt für Schritt.|Installa il prototipo per Mac, organizza i calendari e collega i tuoi strumenti passo dopo passo.
begin|Empezar|Get started|Commencer|Los geht’s|Inizia
explore|Explora la guía|Explore the guide|Explorer le guide|Handbuch entdecken|Esplora la guida
onpage|En esta página|On this page|Sur cette page|Auf dieser Seite|In questa pagina
next|Siguiente|Next|Suivant|Weiter|Avanti
prev|Anterior|Previous|Précédent|Zurück|Indietro
empty|No hay resultados. Prueba otra búsqueda.|No results. Try a different search.|Aucun résultat. Essayez une autre recherche.|Keine Treffer. Versuche einen anderen Suchbegriff.|Nessun risultato. Prova un’altra ricerca.
copy|Copiar|Copy|Copier|Kopieren|Copia
copied|Copiado|Copied|Copié|Kopiert|Copiato
close|Cerrar|Close|Fermer|Schließen|Chiudi
source|Ver código en GitHub|View source on GitHub|Code sur GitHub|Quellcode auf GitHub|Codice su GitHub
note|Prototipo local|Local prototype|Prototype local|Lokaler Prototyp|Prototipo locale
translated|Texto original en español|Machine translation from Spanish|Traduction automatique de l’espagnol|Maschinell aus dem Spanischen übersetzt|Traduzione automatica dallo spagnolo
startDesc|Compila la app y crea tu primera cita.|Build the app and add your first event.|Compilez l’app et créez votre premier événement.|App kompilieren und ersten Termin erstellen.|Compila l’app e crea il primo evento.
calendarDesc|Muévete entre días, semanas y listas.|Move between days, weeks and lists.|Passez des jours aux semaines et aux listes.|Zwischen Tagen, Wochen und Listen wechseln.|Passa da giorni a settimane ed elenchi.
migrationDesc|Importa tus archivos ICS y recupera datos.|Import ICS files and restore your data.|Importez vos fichiers ICS et restaurez vos données.|ICS-Dateien importieren und Daten wiederherstellen.|Importa file ICS e ripristina i dati.
syncDesc|Conecta tu propio servidor y resuelve conflictos.|Connect your server and resolve conflicts.|Connectez votre serveur et résolvez les conflits.|Eigenen Server verbinden und Konflikte lösen.|Collega il tuo server e risolvi i conflitti.
shortcutsDesc|Consulta el teclado, los enlaces y Siri.|Look up keyboard shortcuts, links and Siri actions.|Découvrez les raccourcis, les liens et Siri.|Tastatur, Links und Siri nutzen.|Scopri le scorciatoie, i link e Siri.
privacyDesc|Revisa los permisos y qué datos salen del Mac.|Check permissions and what leaves your Mac.|Vérifiez les autorisations et les données transmises.|Berechtigungen und Datenübertragung prüfen.|Verifica i permessi e i dati inviati dal Mac.
"""
def labels(lang):
    index=list(LANGS).index(lang)+1
    return {line.split('|')[0]:line.split('|')[index] for line in TEXT.strip().splitlines()}
