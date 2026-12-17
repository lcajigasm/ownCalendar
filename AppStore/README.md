# Primera publicación en el App Store

Propuesta para macOS 14+, iOS y iPadOS 17+ y tvOS 17+, gratuita, idioma principal español. Conservar la distribución Developer ID por separado. El DMG y los perfiles de Extensions/Profiles corresponden a ese otro canal.

Consulta la [revisión de App Store Connect y decisiones pendientes](CONNECT.md) antes de crear la ficha.

## Registro compartido

Crear un registro para las tres plataformas siguiendo [Añadir plataformas](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-platforms/). Los tres destinos comparten dev.owncalendar.mac, SKU e idioma. iPhone y iPad utilizan el mismo binario. Comprobar la disponibilidad del identificador para cada plataforma antes de reservarlo. La ficha de privacidad debe cubrir las prácticas de todas las versiones.

## Ficha de Mac para App Store Connect

- Nombre propuesto **ownCalendar**
- Subtítulo **Tu agenda en un vistazo**
- Categoría **Productividad**
- SKU sugerido **owncalendar-mac**. Bundle ID **dev.owncalendar.mac**.
- Copyright **© 2026 Luis Cajigas**
- Palabras clave **calendario,agenda,tareas,recordatorios,semana,horarios,planificación,ics,eventos**
- [Soporte](https://lcajigasm.github.io/ownCalendar/support.html) · [Privacidad](https://lcajigasm.github.io/ownCalendar/privacy.html) · [Manual](https://lcajigasm.github.io/ownCalendar/es/)
- Capturas en orden sugerido [Semana](es/week.png), [Día](es/day.png) y [Agenda](es/agenda.png). También disponibles [Mes](es/month.png) y [Semana en modo claro](es/week-light.png). PNG RGB de 2560 × 1600 obtenidos de la interfaz del Mac en modo de prueba con datos ficticios.

### Descripción

Organiza tu semana en el Mac sin crear una cuenta. Escribe una cita, consulta tus tareas y encuentra un hueco libre para una reunión. Alterna entre el día, la semana y la lista de agenda.

Guarda tus citas locales en el Mac, importa archivos ICS y crea copias de seguridad en JSON. Abre la miniagenda desde la barra de menús para consultar tus próximos planes.

¿Ya utilizas Calendario de Apple? Consulta en la misma vista las citas que macOS muestra de iCloud, Google o Exchange. La conexión se recuerda al volver a abrir la app. Crea, edita y elimina citas sin invitados en calendarios editables. macOS sincroniza los cambios con cada cuenta. Tu agenda local permanece separada.

La interfaz está en español. Las integraciones avanzadas pueden requerir cuentas de terceros, configuración técnica o un servidor propio.

### Notas para App Review

The interface is in Spanish. No login is required for the local agenda. Choose “Empezar sin conectar cuentas”, create a local event and switch between day and week. To test optional EventKit access with sample events in Apple Calendar, choose “Ver calendarios y tareas” in the sidebar. Full access enables reading and writing events. Use a disposable writable calendar. Choose “Nueva cita en Calendario”, select that calendar and save a test event. Verify in Apple Calendar, edit it there and return to ownCalendar. Relaunch to check reconnection, then select the event and choose “Editar en Calendario” to edit or delete this occurrence. Events with attendees are read-only. Reminders can be declined separately. “Desconectar” clears the view and disables reconnection.

Widgets and Share use the shared App Group. Optional direct Google and Microsoft integrations use a temporary loopback listener for OAuth callbacks. Local network discovery is user initiated. Neither is required to view system calendars. No subscription or in-app purchases.

## Antes de enviar

1. Confirmar el buzón dev@cajigas.es y definir la conservación del correo de soporte. Revisar la política y publicar Pages desde main. Comprobar los tres enlaces en una ventana privada sin iniciar sesión, incluido el acceso desde Ayuda.
2. En Apple Developer confirmar membresía, acuerdos y titular. Comprobar los App IDs dev.owncalendar.mac, dev.owncalendar.mac.Widgets y dev.owncalendar.mac.Share con el grupo group.dev.owncalendar.mac. En App Store Connect crear el registro con macOS, iOS y tvOS, verificar disponibilidad del nombre, precio cero, territorios, datos fiscales y condición de comerciante en la UE según corresponda.
3. Revisar los derechos de contenido y las condiciones de Open-Meteo y demás proveedores. Comprobar que todas las funciones visibles están operativas. Facilitar al revisor instrucciones, acceso de prueba y servicios activos para las integraciones que lo requieran, o excluirlas del producto antes de enviarlo. Nunca guardar credenciales en Git.
4. Completar clasificación por edades, cifrado y exportación, accesibilidad comprobada, contacto privado de revisión y privacidad. Comparar el informe de privacidad de Xcode y [los flujos de datos](../docs/privacidad.md) con los proveedores reales. Revisar especialmente ubicación precisa, contactos, contenido del usuario, identificadores y diagnósticos enviados voluntariamente. Documentar para cada destino si retiene datos, finalidad, vinculación y seguimiento. El manifiesto de API no responde al cuestionario de privacidad. No asumir «Datos no recopilados».
5. Verificar versión y compilación disponibles con python3 scripts/check_version.py y App Store Connect. Mantener los tres Info.plist de Mac y los valores MARKETING_VERSION y CURRENT_PROJECT_VERSION de los targets Mobile y TV alineados. Para la primera ficha se puede conservar la versión del proyecto si está disponible.
6. Ejecutar las comprobaciones siguientes desde la raíz con Xcode completo. El modo firmado utiliza la cuenta y perfiles configurados localmente. Si faltan, abrir el proyecto y revisar Signing & Capabilities de los tres targets. El script no registra dispositivos ni sube nada.

```sh
python3 scripts/check_version.py
python3 website/build.py && python3 website/check.py
scripts/appstore.sh --unsigned
# Con DEVELOPMENT_TEAM definido y la cuenta de Xcode preparada
scripts/appstore.sh --signed
```

7. Abrir cada archivo firmado en Organizer. Solo tras autorización, validar con Validate App y distribuir mediante App Store Connect con firma de distribución para la tienda. Revisar el procesamiento y, si se autoriza por separado, probar en TestFlight antes de solicitar revisión. Comprobar en instalación limpia y sobre la versión descargada, con copia previa, el acceso a la agenda, grupo compartido, Llavero, widgets, Share, apertura de ICS y restauración. Probar sin red y con permisos denegados, parciales y revocados. Confirmar alta, edición en ambos sentidos, borrado, conflictos, desconexión y reapertura con iCloud, Google y Exchange reales, incluidas cuentas gestionadas. Completar ficha, seleccionar compilación y elegir publicación manual.

## Alcance de las cuentas y plataformas

EventKit sincroniza las citas editables de las cuentas configuradas en macOS. El proveedor gestiona la entrega y los conflictos posteriores a la escritura local. Los paneles directos existentes requieren un cliente OAuth de escritorio de Google y una aplicación pública de Microsoft Entra. Para ofrecer acceso directo sin pedir configuración al usuario, registrar clientes propios, revisar ámbitos y consentimiento, completar la verificación necesaria y probar renovación y revocación. No distribuir credenciales confidenciales dentro del ejecutable.

## iPhone Duo

Se usa el mismo binario de iOS. Compilar con el SDK 27.1 o posterior para aprovechar la pantalla interior. Seguir la [guía de Apple](https://developer.apple.com/videos/play/tech-talks/111461/) y las [dimensiones de capturas](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications).

- [x] En el simulador iOS 27.3 con `--store-sample`, verificar la agenda en la [pantalla exterior](es/duo/outer/agenda.png) y el calendario mensual junto a la agenda en la [interior](es/duo/inner/agenda.png). Editar el título de una cita sin guardar, plegar y volver a abrir. Deben conservarse título y fecha.
- [ ] Repetir en dispositivo físico con rotación, apertura parcial, texto grande y VoiceOver. Comprobar que se mantienen el día seleccionado, el filtro y la búsqueda y que guardar desde el editor de EventKit genera una sola cita.

## iOS y iPadOS

**Subtítulo común** Tu agenda en un vistazo

**Palabras clave** calendario,agenda,semana,citas,eventos,horarios,planificación

Organiza tus citas por día o semana. Busca por título o lugar y crea eventos locales sin configurar ninguna cuenta. Activa Calendarios para ver y modificar citas sin invitados en los calendarios editables de iCloud, Google o Exchange que tengas en el dispositivo. Si usas la misma cuenta en el Mac, el sistema sincroniza las citas que guardes en ese calendario. Las citas de «En este dispositivo» permanecen separadas.

**App Review** No login required. Tap + and “En este dispositivo” to create and edit local events, including with calendar permissions denied. For optional sync, add a writable test account in the device calendar settings, choose “Conectar Calendarios”, grant full access and select + → “En Calendario”. Verify the change from another device using that account. The “Cuentas” menu lets you disconnect.

## tvOS

**Subtítulo común** Tu agenda en un vistazo

**Palabras clave** familia,agenda,calendario,horarios,semana,ics,planificación

Consulta hoy y los próximos trece días desde el sofá. Añade el enlace HTTPS directo de un calendario familiar en formato ICS. Decide cuándo mostrar los títulos con el mando. Las citas privadas aparecen como «Ocupado». La vista es de solo lectura y puedes probarla con datos ficticios antes de conectar un calendario.

**App Review** Choose “Ver ejemplo” for a built-in interactive sample with no login. Select “Mostrar títulos”, “Siguiente”, “Hoy” and “Salir”. “Privacidad y ayuda” explains storage. For an optional live subscription use a direct HTTPS ICS URL without redirection or authentication. The app stores the URL in the local Keychain. “Desconectar” removes it.

## Pruebas necesarias antes de enviar

- [ ] En dos dispositivos con la misma cuenta, probar iCloud, Google y Exchange por separado. Crear en A, comprobar en B y en la web del proveedor, editar en B, volver a A y borrar una aparición de prueba. Verificar que se mantiene el resto de la serie. Probar sin red y al recuperar conexión. Repetir tras cerrar la app, denegar permisos, revocar acceso y desconectar.
- [ ] En iPhone y iPad probar la agenda local sin permisos, búsqueda, rotación, pantalla dividida, fechas de verano/invierno, VoiceOver y texto grande.
- [ ] En Apple TV comprobar navegación con mando, URL errónea y válida, eventos privados, cambio de día, actualización automática, ocultación al volver a la app y eliminación del enlace del Llavero.
- [x] Capturas PNG RGB del simulador con datos ficticios. [iPhone](es/iphone/agenda.png) de 1320 × 2868, [iPad](es/ipad/agenda.png) de 2064 × 2752 y [Apple TV](es/tv/agenda.png) de 1920 × 1080.
- [x] Capturar y revisar la interfaz de la candidata de Mac con datos ficticios en modo oscuro y claro.
- [ ] Validar el informe de privacidad de Organizer y, tras autorización, el procesamiento de cada plataforma. TestFlight es opcional y requiere autorización separada. Conservar evidencia de cada prueba. Un archivo generado con --unsigned sirve solo para inspección local.

[Directrices de revisión](https://developer.apple.com/app-store/review/guidelines/) · [Privacidad](https://developer.apple.com/app-store/app-privacy-details/) · [Firma](https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac/) · [Capturas](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)

## Comprobación reproducible

El directorio que imprime scripts/appstore.sh contiene tres archivos xcarchive. Para verificar también firmas de equipo, capturas y páginas públicas, sustituye DIRECTORIO por esa ruta.

```sh
python3 scripts/store_readiness.py DIRECTORIO --online
```

El control devuelve código 1 si falta algún requisito automatizado. La comprobación de firma admite archivos de desarrollo firmados que Organizer puede volver a firmar. La validación de distribución se realiza después en Organizer. El control de capturas verifica el formato PNG RGB y un subconjunto de las dimensiones aceptadas. Revisa visualmente las imágenes y elimina cualquier dato personal.

### Verificación del 17 de diciembre de 2026

Candidata **0.3.0 (4)**, preparada con Xcode 27.3. Estado de envío pendiente.

| Prueba | Resultado |
| --- | --- |
| Archivos de Mac, iOS y tvOS | Estructura, versiones, recursos, manifiesto y arquitecturas verificados. Mac incluye Widgets y Share en Intel y Apple silicon. El Mac de firma confirmó la exportación para la tienda. |
| Mac | 218 comprobaciones, widgets e interfaz en modo de prueba con datos temporales. Sigue pendiente ejecutar en un Mac Intel. |
| iPhone y iPad | En simuladores iOS 27.3 se verificaron altas, lectura, edición, conflicto por borrado obsoleto, eliminación, edición de una serie mediante borrado de la aparición intermedia, desconexión, recuperación después de reiniciar el proceso y revocación del permiso. También se probó una cita a tres años vista con dos intervalos superpuestos sin duplicados. Fuente local de EventKit, sin cuentas de terceros. |
| Apple TV | En simulador tvOS 27.3 se verificaron el ejemplo, la lectura y retirada del enlace en el Llavero y la ocultación de datos privados con una respuesta HTTPS simulada. |
| Capturas | Los seis grupos, incluidas las dos pantallas de Duo, pasaron la comprobación de formato. Se revisaron las capturas de las cuatro familias de dispositivos. |
| Web | 80 páginas localizadas y sus referencias pasaron la verificación local, junto con las nuevas páginas de privacidad y soporte. Privacidad y soporte respondieron con HTTP 200. |
| Firma | Según el informe del Mac de firma para `7f7a1e6`, nueve perfiles verificados, cinco productos firmados con Apple Distribution, un PKG y dos IPA exportados y verificados. Comprobación en línea superada. Validación con Apple pendiente. |

Las pruebas de simulador no acreditan el envío de cambios a iCloud, Google o Exchange. Probar con calendarios desechables en cada servicio y revisar el resultado en otro dispositivo y en la web del proveedor. Para tvOS probar un servidor real y un mando físico.

### Simuladores aislados

Con Xcode inicializado, los runtimes de iOS y tvOS disponibles e ImageMagick instalado, ejecutar `python3 scripts/store_simulator.py all`. También admite `iphone`, `ipad` o `tv`. El flujo manual de GitHub Actions «App Store archives» ejecuta cada destino por separado. El script crea dispositivos temporales, comprueba el arranque con datos ficticios y los elimina al acabar. En iOS y iPadOS concede permiso de calendario solo en ese simulador y prueba las escrituras con una fuente local de EventKit. Las capturas se guardan en la ruta impresa dentro de `.build/store-captures`. Revisarlas antes de copiar a `AppStore/es`. Estas pruebas no conectan proveedores externos.
