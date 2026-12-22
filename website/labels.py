# SPDX-License-Identifier: MPL-2.0
LANGS = {'es':'Español','en':'English','fr':'Français','de':'Deutsch','it':'Italiano'}
GROUPS = {'basics':['start','calendar','migration','sources','meetings'],
          'services':['sync','booking','automation','extensions'],
          'reference':['shortcuts','privacy','development','performance','coverage','plan']}
TEXT = """
product|Calendario para Mac, iPhone, iPad y Apple TV|Calendar for Mac, iPhone, iPad and Apple TV|Calendrier pour Mac, iPhone, iPad et Apple TV|Kalender für Mac, iPhone, iPad und Apple TV|Calendario per Mac, iPhone, iPad e Apple TV
sourcesDesc|Conecta contactos, suscripciones ICS, Google Calendar y Outlook en el Mac.|Connect contacts, ICS feeds, Google Calendar and Outlook on Mac.|Connectez vos contacts, flux ICS, Google Calendar et Outlook sur Mac.|Verbinde Kontakte, ICS-Abos, Google Kalender und Outlook auf dem Mac.|Collega contatti, calendari ICS, Google Calendar e Outlook sul Mac.
meetingsDesc|Gestiona invitaciones ICS, tiempos de viaje y enlaces de videollamadas.|Manage ICS invitations, travel time and video meeting links.|Gérez invitations ICS, temps de trajet et liens de visioconférence.|Verwalte ICS-Einladungen, Reisezeiten und Videokonferenzlinks.|Gestisci inviti ICS, tempi di viaggio e link alle videochiamate.
bookingDesc|Configura páginas de reservas, aprobaciones y disponibilidad de salas.|Set up booking pages, approvals and room availability.|Configurez les réservations, les approbations et la disponibilité des salles.|Richte Buchungsseiten, Freigaben und Raumverfügbarkeit ein.|Configura pagine di prenotazione, approvazioni e disponibilità delle sale.
automationDesc|Explora los enlaces de la app, el conector MCP y los webhooks de reservas.|Explore app links, the MCP connector and booking webhooks.|Découvrez les liens de l’app, le connecteur MCP et les webhooks de réservation.|Entdecke App-Links, den MCP-Konnektor und Buchungs-Webhooks.|Scopri i link dell’app, il connettore MCP e i webhook di prenotazione.
extensionsDesc|Configura los widgets y las extensiones de ownCalendar en macOS.|Configure ownCalendar widgets and extensions on macOS.|Configurez les widgets et extensions ownCalendar sur macOS.|Konfiguriere Widgets und Erweiterungen für ownCalendar unter macOS.|Configura widget ed estensioni di ownCalendar su macOS.
developmentDesc|Compila ownCalendar con Xcode y ejecuta las pruebas del proyecto.|Build ownCalendar with Xcode and run the project tests.|Compilez ownCalendar avec Xcode et lancez les tests du projet.|Erstelle ownCalendar mit Xcode und führe die Projekttests aus.|Compila ownCalendar con Xcode ed esegui i test del progetto.
performanceDesc|Consulta el método y los resultados de las pruebas de rendimiento en macOS.|Review the macOS performance test methodology and results.|Consultez la méthode et les résultats des tests de performance sur macOS.|Lies die Methoden und Ergebnisse der Leistungstests unter macOS.|Consulta il metodo e i risultati dei test delle prestazioni su macOS.
coverageDesc|Compara las funciones de calendario y revisa las pruebas pendientes.|Compare calendar features and review outstanding tests.|Comparez les fonctions du calendrier et les tests en attente.|Vergleiche Kalenderfunktionen und prüfe ausstehende Tests.|Confronta le funzioni del calendario e verifica i test in sospeso.
planDesc|Sigue el desarrollo de ownCalendar y distingue las funciones terminadas de las previstas.|Track ownCalendar development and see which features are complete or planned.|Suivez le développement et distinguez les fonctions disponibles de celles prévues.|Verfolge die Entwicklung und sieh, welche Funktionen fertig oder geplant sind.|Segui lo sviluppo e distingui le funzioni completate da quelle previste.
headline|Tu semana,|Your week,|Votre semaine,|Deine Woche,|La tua settimana,
accent|a tu manera.|your way.|à votre façon.|dein Rhythmus.|a modo tuo.
lead|Organiza citas y tareas sin crear una cuenta. Guarda tu agenda en el Mac o conecta tus calendarios para llevarlos contigo.|Plan events and tasks without signing up. Keep your schedule on your Mac or connect your calendars to take it with you.|Organisez vos rendez-vous et vos tâches sans créer de compte. Gardez votre agenda sur Mac ou connectez vos calendriers pour les emporter partout.|Plane Termine und Aufgaben ohne Registrierung. Speichere sie auf dem Mac oder verbinde deine Kalender für unterwegs.|Organizza appuntamenti e attività senza creare un account. Salva l’agenda sul Mac o collega i calendari per averli sempre con te.
views|Tres formas de ver tu agenda|Three ways to view your schedule|Trois vues pour votre agenda|Drei Ansichten für deinen Kalender|Tre viste per la tua agenda
focus|Planifica el día|Plan your day|Planifiez votre journée|Plane deinen Tag|Pianifica la giornata
overview|Compara semanas|Compare weeks|Comparez les semaines|Vergleiche Wochen|Confronta le settimane
todo|Revisa tus tareas|Review your tasks|Consultez vos tâches|Prüfe deine Aufgaben|Controlla le attività
tvLead|Consulta la agenda familiar en la tele. Añade una suscripción ICS por HTTPS para ver las próximas citas en modo de solo lectura.|See the family schedule on your TV. Add an ICS subscription over HTTPS to view upcoming events in read-only mode.|Consultez l’agenda familial sur votre téléviseur. Ajoutez un abonnement ICS via HTTPS pour voir les rendez-vous en lecture seule.|Zeige den Familienkalender auf dem Fernseher an. Mit einem ICS-Abo über HTTPS siehst du anstehende Termine im Lesemodus.|Consulta l’agenda di famiglia sulla TV. Aggiungi un abbonamento ICS tramite HTTPS per vedere gli appuntamenti in sola lettura.
rights|Marca y gráficos|Brand and artwork|Marque et illustrations|Marke und Grafiken|Marchio e grafica
shot_test-log|Registro local de una prueba de planificación semanal|Local test log for weekly planning|Journal local de planification hebdomadaire|Lokales Testprotokoll zur Wochenplanung|Registro locale della pianificazione settimanale
record|Registrar prueba|Record test|Noter le test|Test erfassen|Registra prova
worksheet|Registro de pruebas|Test log|Journal de tests|Testprotokoll|Registro delle prove
localLog|Los resultados solo permanecen en esta pestaña. Exporta el registro antes de salir o cambiar de idioma.|Results stay in this tab only. Export the log before leaving or changing languages.|Les résultats restent dans cet onglet. Exportez le journal avant de quitter la page ou de changer de langue.|Ergebnisse bleiben nur in diesem Tab. Exportiere das Protokoll vor dem Verlassen oder Sprachwechsel.|I risultati restano solo in questa scheda. Esporta il registro prima di uscire o cambiare lingua.
exportLog|Exportar JSON|Export JSON|Exporter le JSON|JSON exportieren|Esporta JSON
importLog|Importar JSON|Import JSON|Importer le JSON|JSON importieren|Importa JSON
invalidLog|Archivo no válido o con resultados en conflicto. Se conserva el registro actual.|Invalid file or conflicting results. The current log is unchanged.|Fichier invalide ou résultats incompatibles. Le journal actuel est conservé.|Ungültige Datei oder widersprüchliche Ergebnisse. Das aktuelle Protokoll bleibt erhalten.|File non valido o risultati in conflitto. Il registro attuale resta invariato.
connection|Conexión|Connection|Connexion|Verbindung|Connessione
onlineRun|Con red|Online|En ligne|Online|Online
offlineRun|Sin red|Offline|Hors ligne|Offline|Offline
testVersion|Versión probada|Version tested|Version testée|Getestete Version|Versione provata
testPlan|Plan de la cuenta|Account plan|Abonnement|Kontotarif|Piano dell’account
stepCount|Acciones|Actions|Actions|Aktionen|Azioni
errorCount|Errores|Errors|Erreurs|Fehler|Errori
observed|Resultado observado|Observed outcome|Résultat observé|Beobachtetes Ergebnis|Risultato osservato
issueRef|Incidencia o diferencia|Issue or difference|Incident ou écart|Problem oder Abweichung|Problema o differenza
runState|Estado|Status|État|Status|Stato
passRun|Coincide|Matches|Conforme|Entspricht der Erwartung|Conforme
failRun|Difiere|Differs|Différent|Weicht ab|Diverso
blockedRun|Bloqueada|Blocked|Bloqué|Blockiert|Bloccata
saveRun|Guardar en la pestaña|Save in tab|Enregistrer dans l’onglet|Im Tab speichern|Salva nella scheda
completedRuns|Registros|Records|Entrées|Einträge|Registrazioni
shot_chronological-en|Lista cronológica en inglés con reloj de 12 horas|English chronological list using a 12-hour clock|Liste chronologique en anglais avec horloge sur 12 heures|Englische Terminliste mit 12-Stunden-Uhr|Elenco cronologico in inglese con orologio a 12 ore
shot_outlook|Outlook con reuniones de Teams, tareas y salas de ejemplo|Outlook with sample Teams meetings, tasks and rooms|Outlook avec exemples de réunions Teams, tâches et salles|Outlook mit Beispielen für Teams-Besprechungen, Aufgaben und Räume|Outlook con esempi di riunioni Teams, attività e sale
shot_google|Calendario de Google, enlace de Meet y subtareas de ejemplo|Google calendar, Meet link and sample subtasks|Agenda Google, lien Meet et exemples de sous-tâches|Google-Kalender, Meet-Link und Beispielunteraufgaben|Calendario Google, link Meet e sottoattività di esempio
shot_todoist|Proyectos y tareas de Todoist con datos ficticios|Todoist projects and tasks with sample data|Projets et tâches Todoist avec des données fictives|Todoist-Projekte und -Aufgaben mit Beispieldaten|Progetti e attività Todoist con dati fittizi
shot_widgets|Previsualización de los cinco widgets con datos ficticios|Preview of all five widgets with sample data|Aperçu des cinq widgets avec des données fictives|Vorschau aller fünf Widgets mit Beispieldaten|Anteprima dei cinque widget con dati fittizi
shot_mini|Miniagenda separada y control del Dock|Detached mini calendar and Dock control|Mini-agenda détaché et réglage du Dock|Freischwebender Minikalender und Dock-Einstellung|Miniagenda separata e controllo del Dock
shot_caldav|Descubrir calendarios CalDAV|Discover CalDAV calendars|Découvrir les calendriers CalDAV|CalDAV-Kalender suchen|Trova calendari CalDAV
shot_video|Videollamadas|Video meetings|Visioconférences|Videokonferenzen|Videoconferenze
shot_chronological|Semana en orden cronológico|Week in chronological order|Semaine par ordre chronologique|Woche in chronologischer Reihenfolge|Settimana in ordine cronologico
shot_sharing|Permisos y publicaciones del calendario|Calendar permissions and publications|Autorisations et publications du calendrier|Kalenderberechtigungen und Veröffentlichungen|Permessi e pubblicazioni del calendario
shot_profile|Perfil privado entre Macs|Private profile across Macs|Profil privé entre Mac|Privates Profil auf mehreren Macs|Profilo privato tra Mac
shot_support|Diagnóstico y soporte|Diagnostics and support|Diagnostic et assistance|Diagnose und Support|Diagnostica e assistenza
shot_booking|Formulario de reserva con selector de zona horaria|Booking form with time zone selector|Formulaire de réservation avec choix du fuseau horaire|Buchungsformular mit Zeitzonenauswahl|Modulo di prenotazione con scelta del fuso orario
offline|Ayuda sin conexión|Offline guide|Guide hors ligne|Offline-Handbuch|Guida offline
shot_week-light|Semana en modo claro|Week in light mode|Semaine en mode clair|Woche im hellen Modus|Settimana in modalità chiara
shot_week|Semana con citas de ejemplo|Sample week|Semaine d’exemple|Beispielwoche|Settimana di esempio
shot_month|Calendarios por color en la vista mensual|Color-coded calendars in month view|Calendriers en couleur dans la vue mensuelle|Farbcodierte Kalender in der Monatsansicht|Calendari a colori nella vista mensile
shot_agenda|Lista de citas|Agenda list|Liste des rendez-vous|Terminliste|Elenco degli appuntamenti
shot_day|Horario del día|Day schedule|Planning de la journée|Tagesplan|Programma giornaliero
shot_quarter|Vista trimestral|Quarter view|Vue trimestrielle|Quartalsansicht|Vista trimestrale
shot_tasks|Panel de tareas pendientes|Pending tasks panel|Panneau des tâches en attente|Übersicht offener Aufgaben|Pannello delle attività in sospeso
shot_year|Resumen anual|Year overview|Vue annuelle|Jahresübersicht|Panoramica annuale
shot_editor|Editor de citas|Event editor|Éditeur d’événements|Termineditor|Editor di eventi
shot_availability|Búsqueda de huecos para reservas|Available booking slots|Créneaux disponibles pour les réservations|Freie Buchungszeiten|Orari disponibili per le prenotazioni
shot_feeds|Suscripciones ICS de lectura|Read-only ICS subscriptions|Abonnements ICS en lecture seule|Schreibgeschützte ICS-Abonnements|Abbonamenti ICS in sola lettura
shot_migration|Revisión de coincidencias al importar ICS|Reviewing matches before importing ICS|Vérification des correspondances avant import ICS|Treffer vor dem ICS-Import prüfen|Controllo delle corrispondenze prima di importare ICS
shot_permissions|Permisos de Siri, Atajos y Spotlight|Siri, Shortcuts and Spotlight permissions|Autorisations de Siri, Raccourcis et Spotlight|Zugriff für Siri, Kurzbefehle und Spotlight|Permessi di Siri, Comandi Rapidi e Spotlight
shot_rules|Reglas de ubicación y etiquetado|Location and tagging rules|Règles de localisation et de marquage|Standort- und Tagging-Regeln|Regole per posizione e tag
shot_sync|Conexión al servidor propio|Connecting to a self-hosted server|Connexion à un serveur personnel|Verbindung zum eigenen Server|Connessione al proprio server
shot_appearance|Ajustes de visualización|Display settings|Réglages d’affichage|Anzeigeeinstellungen|Impostazioni di visualizzazione
shot_report|Informe de tiempo por calendario|Time report by calendar|Temps par calendrier|Zeitbericht nach Kalender|Tempo per calendario
gallery|Capturas de pantalla|Screenshots|Captures d’écran|Bildschirmfotos|Schermate
actual_size|Tamaño original|Actual size|Taille réelle|Originalgröße|Dimensioni originali
shot_enlarge|Ampliar captura|Enlarge screenshot|Agrandir la capture|Bildschirmfoto vergrößern|Ingrandisci schermata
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
intro|Organiza tu agenda en el Mac. Consulta tus citas de Google Calendar y, si lo eliges, tus listas de Google Tasks en modo de solo lectura.|Plan your day on Mac. View Google Calendar events and optionally Google Tasks lists with read-only access.|Organisez votre agenda sur Mac. Consultez en lecture seule vos événements Google Calendar et, si vous le souhaitez, vos listes Google Tasks.|Plane deinen Tag auf dem Mac. Sieh dir Termine aus Google Kalender und auf Wunsch Listen aus Google Tasks mit Lesezugriff an.|Organizza la tua agenda sul Mac. Consulta in sola lettura gli eventi di Google Calendar e, se vuoi, gli elenchi di Google Tasks.
device|Elige tu dispositivo|Choose your device|Choisissez votre appareil|Gerät auswählen|Scegli il dispositivo
store|Ver en el App Store|View on the App Store|Voir sur l’App Store|Im App Store ansehen|Vedi sull’App Store
begin|Guía para Mac|Mac guide|Guide Mac|Mac-Handbuch|Guida per Mac
explore|Explora la guía|Explore the guide|Explorer le guide|Handbuch entdecken|Esplora la guida
onpage|En esta página|On this page|Sur cette page|Auf dieser Seite|In questa pagina
next|Siguiente|Next|Suivant|Weiter|Avanti
prev|Anterior|Previous|Précédent|Zurück|Indietro
empty|No hay resultados. Prueba otra búsqueda.|No results. Try a different search.|Aucun résultat. Essayez une autre recherche.|Keine Treffer. Versuche einen anderen Suchbegriff.|Nessun risultato. Prova un’altra ricerca.
copy|Copiar|Copy|Copier|Kopieren|Copia
copied|Copiado|Copied|Copié|Kopiert|Copiato
close|Cerrar|Close|Fermer|Schließen|Chiudi
source|Ver código en GitHub|View source on GitHub|Code sur GitHub|Quellcode auf GitHub|Codice su GitHub
note|Descargar para Mac|Download for Mac|Télécharger pour Mac|Für Mac laden|Scarica per Mac
translated|Texto original en español|Machine translation from Spanish|Traduction automatique de l’espagnol|Maschinell aus dem Spanischen übersetzt|Traduzione automatica dallo spagnolo
startDesc|Instala la app en el Mac y crea tu primera cita.|Install the Mac app and add your first event.|Installez l’app sur Mac et créez votre premier événement.|Installiere die Mac-App und erstelle deinen ersten Termin.|Installa l’app sul Mac e crea il primo evento.
calendarDesc|Muévete entre días, semanas y listas.|Move between days, weeks and lists.|Passez des jours aux semaines et aux listes.|Zwischen Tagen, Wochen und Listen wechseln.|Passa da giorni a settimane ed elenchi.
migrationDesc|Importa tus archivos ICS y recupera datos.|Import ICS files and restore your data.|Importez vos fichiers ICS et restaurez vos données.|ICS-Dateien importieren und Daten wiederherstellen.|Importa file ICS e ripristina i dati.
syncDesc|Conecta tu propio servidor y resuelve conflictos.|Connect your server and resolve conflicts.|Connectez votre serveur et résolvez les conflits.|Eigenen Server verbinden und Konflikte lösen.|Collega il tuo server e risolvi i conflitti.
shortcutsDesc|Consulta el teclado, los enlaces y Siri.|Look up keyboard shortcuts, links and Siri actions.|Découvrez les raccourcis, les liens et Siri.|Tastatur, Links und Siri nutzen.|Scopri le scorciatoie, i link e Siri.
privacyDesc|Revisa los permisos y qué datos salen del Mac.|Check permissions and what leaves your Mac.|Vérifiez les autorisations et les données transmises.|Berechtigungen und Datenübertragung prüfen.|Verifica i permessi e i dati inviati dal Mac.
"""
def labels(lang):
    index=list(LANGS).index(lang)+1
    return {line.split('|')[0]:line.split('|')[index] for line in TEXT.strip().splitlines()}
