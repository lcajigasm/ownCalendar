# Revisión de App Store Connect · 17 de diciembre de 2026

## Carga de 0.3.1 (6)

La API de App Store Connect confirmó la carga de macOS, iOS/iPadOS y tvOS desde la etiqueta `v0.3.1` (`1088ef7`). Las tres cargas figuran en `COMPLETE` y las tres compilaciones en `VALID`, sin errores ni avisos. Esta operación no envió las compilaciones a revisión ni modificó las fichas anteriores. La gestión multicuenta se desarrolló después de esta etiqueta.

El Mac de firma tiene instalados los perfiles App Store del anfitrión, Share, Widgets, iOS y tvOS. Antes de empaquetar el Mac, comprueba los permisos de lectura del contenido de la app para usuarios sin privilegios y verifica de nuevo la firma. Apple rechazó en la validación previa un paquete con permisos restringidos (90255).

## Historial de 0.3.0

Candidata 0.3.0 (4) basada en `7f7a1e6`. El Mac de firma corrigió el error 90360 antes de cargar el PKG añadiendo CFBundleDisplayName a Share y Widgets. La corrección de codesign -dvv afecta al verificador. Se conserva el canal Developer ID del DMG.

## Resultado de la validación previa

La API de Apple confirmó las tres cargas en COMPLETE sin errores ni avisos. Cada versión tiene la compilación 4 correcta en VALID, publicación MANUAL y un [borrador de revisión](https://appstoreconnect.apple.com/apps/6848560723/distribution/reviewsubmissions) en READY_FOR_REVIEW. No se envió a revisión ni se publicó.

| Plataforma | ID de compilación asociado | Capturas procesadas |
|---|---|---|
| macOS | `6a6007b2-3bef-4625-a48c-a11d4ff3d394` | 5 |
| iOS y iPadOS | `ff38348d-9e7a-4167-90e4-c503edd9de92` | 5, incluidas las dos de Duo |
| tvOS | `2ed806ca-02f7-472e-88eb-82b73dc8b4a6` | 1 |

No repetir cargas. Esperar autorización expresa para [enviar cada borrador a revisión](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app/). Mantener la publicación manual. No activar TestFlight.

## Registro y nombre

Apple rechazó el nombre simple por estar en uso y aceptó [ownCalendar: Agenda privada](https://appstoreconnect.apple.com/apps/6848560723/distribution/info). Apple ID `6848560723`. Reutilizar esta ficha.

## Ficha guardada

| Campo | Estado en App Store Connect |
|---|---|
| Nombre y subtítulo | ownCalendar: Agenda privada · Tu agenda en un vistazo |
| Idioma y categoría | Español (España) · Productividad |
| Registro | [Compra universal](https://developer.apple.com/help/glossary/universal-purchase) para macOS, iOS y tvOS. Incluir iPad y Duo en iOS. Sin fichas para extensiones. |
| Bundle ID y SKU | `dev.owncalendar.mac` · `owncalendar-mac` |
| Distribución | Pública, gratuita en todos los territorios habilitados, sin compras ni suscripciones. Publicación manual. |
| Textos y medios | [Descripciones, palabras clave, capturas y notas por plataforma](README.md). Apple procesó once capturas, incluidas las dos de Duo. Las tres versiones 0.3.0 tienen publicación manual, contacto privado de revisión y acceso sin inicio de sesión. Se justificaron seis permisos del Mac. |
| Enlaces | [Soporte](https://lcajigasm.github.io/ownCalendar/support.html), [privacidad](https://lcajigasm.github.io/ownCalendar/privacy.html) y [manual](https://lcajigasm.github.io/ownCalendar/es/) |

## Negocio y disponibilidad

- Business muestra el acuerdo de apps gratuitas activo para todos los países y regiones del 6 de diciembre de 2026 al 27 de febrero de 2027. El de pago figura como nuevo. Revisar la renovación antes del vencimiento. La [licencia del programa](https://developer.apple.com/help/app-store-connect/manage-agreements/sign-and-update-agreements) cubre la distribución gratuita sin compras. No hace falta firmar el contrato de apps de pago solo para esta versión.
- Precio base en España de 0,00 €. Se seleccionaron España, Argentina, Bolivia, Brasil, Chile, Colombia, Costa Rica, Ecuador, El Salvador, Guatemala, Honduras, México, Nicaragua, Panamá, Paraguay, Perú, República Dominicana, Uruguay y Venezuela. La declaración europea figura activa y el titular confirmó su condición de no comerciante para la app.
- El titular confirmó los derechos de contenido y se guardó la declaración afirmativa. Conservar justificantes según la [directriz 5.2.2](https://developer.apple.com/app-store/review/guidelines/#intellectual-property). MapKit se utiliza mediante las API del sistema. [Open-Meteo](https://open-meteo.com/en/terms) se atribuye junto al pronóstico. Revisar límites de uso y licencia si se introduce monetización.
- Se probaron las seis suscripciones con SyncChecks y la implementación real de la app. El catálogo incluye festivos de España, [festivos británicos](https://www.gov.uk/bank-holidays), [Fórmula 1](https://whenstherace.com/calendar/) y [luna llena](https://github.com/PanderMusubi/lunar-phase-calendar). Que una fuente responda no acredita derechos de redistribución.

## Privacidad común a las tres plataformas

Contrastar el informe de Organizer y los [flujos por integración](../docs/privacidad.md) con las [definiciones de Apple](https://developer.apple.com/app-store/app-privacy-details/). Sin publicidad ni seguimiento identificados. Se guardaron la URL de privacidad y el texto de Apple TV. El titular autorizó y se publicó la etiqueta de ubicación exacta para funcionalidad, sin vinculación ni seguimiento. El servicio gratuito de Open-Meteo declara que sus datos técnicos no se vinculan a identidades. La petición no incorpora credenciales ni un identificador de usuario.

| Flujo | Respuesta de trabajo y verificación |
|---|---|
| Agenda local, contactos locales y EventKit | El procesamiento exclusivo en el dispositivo queda fuera de la recopilación. Separar las cuentas del sistema de las integraciones directas. |
| Tiempo en Mac | `Sources/OwnCalendar/LocationPanel.swift` transmite coordenadas del punto elegido sin redondeo explícito. Open-Meteo puede registrar coordenadas durante 90 días. Revisar las condiciones si cambia el plan del proveedor. |
| OAuth, videollamadas, tareas, mapas, reservas e ICS | Identificar quién opera cada servidor, quién accede al contenido, identificadores, direcciones y búsquedas, cuánto se retienen y si se vinculan al usuario. Distinguir servidores elegidos por el usuario de socios integrados. |
| Soporte y diagnósticos | Confirmar el buzón y el plazo de conservación. Revisar email, contenido y diagnósticos si se envían. Aplicar las excepciones de Apple solo si se cumplen todas sus condiciones. |

Texto propuesto para añadir a la política antes del envío, pendiente de aprobación y publicación.

> Si solicitas la previsión en el Mac, enviamos a Open-Meteo las coordenadas del lugar elegido. El proveedor puede conservarlas en registros técnicos que elimina a los 90 días. Puedes desactivar las consultas y borrar la caché local desde el panel del mapa.

## Edad, cifrado y revisión

- [Edad](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/). Apple calculó una clasificación global 4+ con excepciones regionales para una agenda sin contenido adulto, violencia, apuestas ni publicidad. No orientar a la categoría infantil. El portal destaca dos preguntas nuevas. Distinguir las citas de agenda de las citas románticas y comprobar si compartir eventos transmite la ubicación del usuario a otras personas. Revisar si invitaciones, reservas y publicaciones permiten comunicación directa o difusión amplia de contenido de usuarios. Abrir enlaces externos es distinto de ofrecer navegación libre dentro de la app. Introducir las capacidades reales y conservar el resultado regional calculado por Apple.
- [Cifrado](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption/). Existe cifrado. El perfil privado del Mac usa AES-GCM de CryptoKit con clave de 32 bytes en `Sources/Storage/PrivateProfile.swift`. También hay HTTPS y Llavero. Si los productos finales solo usan el cifrado del sistema Apple, Apple indica que no exige documentación en Connect. Las tres compilaciones tienen `usesNonExemptEncryption=false` confirmado mediante la API con autorización del titular. En futuras compilaciones se incluye el booleano [ITSAppUsesNonExemptEncryption](https://developer.apple.com/documentation/bundleresources/information-property-list/itsappusesnonexemptencryption) en Info.plist del Mac y mediante ExportCompliance.plist en iOS y tvOS. Si se incorporan otros algoritmos o dependencias, revisar la respuesta y el verificador. No se modificaron los binarios cargados.
- App Review necesita contacto privado, instrucciones reproducibles, servicios activos y acceso de prueba cuando corresponda. Verificar acceso sin cuenta, denegación de permisos y escritura real en iCloud, Google y Exchange. En Apple TV probar un enlace ICS real y el mando. La TV es de solo lectura. Revisar accesibilidad por plataforma antes de declarar compatibilidad.
- Accesibilidad sin declaraciones publicadas. Antes de declarar compatibilidad, probar las tareas comunes con cada prestación en todos los dispositivos aplicables.
