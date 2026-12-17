# Revisión de App Store Connect · 17 de diciembre de 2026

Candidata 0.3.0 (4) del commit `7f7a1e6`. La corrección posterior de la lectura de firmas afecta al verificador, no al producto. Conservar los tres paquetes exportados y el canal Developer ID del DMG.

## Registro y nombre

La consulta de solo lectura a Apple encontró los tres identificadores universales de la app, Widgets y Share. La API no devolvió una ficha visible al filtrar por `dev.owncalendar.mac` ni por `ownCalendar`. La lista web tampoco muestra ownCalendar. El formulario de alta ofrece el identificador principal. Al escribir el nombre solo mostró el contador de caracteres. Se canceló sin guardar.

Existe [OwnCalendar: Takvim & Ajanda](https://apps.apple.com/es/app/owncalendar-takvim-ajanda/id6839226442), de otro desarrollador. Apple no ha confirmado la disponibilidad del nombre exacto. Revisar la posible confusión de marca, icono y nombre según la [directriz 4.1](https://developer.apple.com/help/app-review/guideline-reference/4-1-prevent-copycat-rejection/). Decidir el nombre antes de [crear la ficha](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/). Si cambia la marca, alinear el producto, las capturas y la web y volver a evaluar los binarios.

## Borrador para la ficha

| Campo | Propuesta pendiente de guardar |
|---|---|
| Nombre y subtítulo | ownCalendar · Tu agenda en un vistazo |
| Idioma y categoría | Español (España) · Productividad |
| Registro | [Compra universal](https://developer.apple.com/help/glossary/universal-purchase) para macOS, iOS y tvOS. Incluir iPad y Duo en iOS. Sin fichas para extensiones. |
| Bundle ID y SKU | `dev.owncalendar.mac` · `owncalendar-mac` si sigue libre |
| Distribución | Pública, gratuita en todos los territorios habilitados, sin compras ni suscripciones. Publicación manual. |
| Textos y medios | [Descripciones, palabras clave, capturas y notas por plataforma](README.md). Usar el mismo subtítulo en las tres. |
| Enlaces | [Soporte](https://lcajigasm.github.io/ownCalendar/support.html), [privacidad](https://lcajigasm.github.io/ownCalendar/privacy.html) y [manual](https://lcajigasm.github.io/ownCalendar/es/) |

## Negocio y disponibilidad

- Business muestra el acuerdo de apps gratuitas activo para todos los países y regiones del 6 de diciembre de 2026 al 27 de febrero de 2027. El de pago figura como nuevo. Revisar la renovación antes del vencimiento. La [licencia del programa](https://developer.apple.com/help/app-store-connect/manage-agreements/sign-and-update-agreements) cubre la distribución gratuita sin compras. No hace falta firmar el contrato de apps de pago solo para esta versión.
- Propuesta inicial por idioma y soporte para España. Pendiente decidir si ampliar a otros [territorios](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-for-your-app-on-the-app-store/). Comprobar el precio cero en la ficha y las restricciones regionales antes de guardar. El DSA aparece activo para 27 países o regiones. Está seleccionada la opción «No soy un comerciante sujeto al DSA o no tengo intención de distribuir en la UE». Antes de habilitar España, confirmar que la [declaración](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/) sigue siendo correcta para esta actividad. La gratuidad por sí sola no determina esa condición.
- Confirmar titular del copyright y derechos sobre servicios y contenidos externos. Revisar atribución, licencia, límites y uso no comercial de [Open-Meteo](https://open-meteo.com/en/terms) antes de confirmar derechos.

## Privacidad común a las tres plataformas

Contrastar el informe de Organizer y los [flujos por integración](../docs/privacidad.md) con las [definiciones de Apple](https://developer.apple.com/app-store/app-privacy-details/). Sin publicidad ni seguimiento identificados. Mantener pendiente la etiqueta de privacidad.

| Flujo | Respuesta de trabajo y verificación |
|---|---|
| Agenda local, contactos locales y EventKit | El procesamiento exclusivo en el dispositivo queda fuera de la recopilación. Separar las cuentas del sistema de las integraciones directas. |
| Tiempo en Mac | `Sources/OwnCalendar/LocationPanel.swift` transmite coordenadas del punto elegido sin redondeo explícito. Open-Meteo puede registrar coordenadas durante 90 días. Revisar ubicación precisa para funcionalidad de la app, vinculación con IP y si el punto corresponde al usuario. No declarar ausencia de recopilación sin resolverlo. |
| OAuth, videollamadas, tareas, mapas, reservas e ICS | Identificar quién opera cada servidor, quién accede al contenido, identificadores, direcciones y búsquedas, cuánto se retienen y si se vinculan al usuario. Distinguir servidores elegidos por el usuario de socios integrados. |
| Soporte y diagnósticos | Confirmar el buzón y el plazo de conservación. Revisar email, contenido y diagnósticos si se envían. Aplicar las excepciones de Apple solo si se cumplen todas sus condiciones. |

Texto propuesto para añadir a la política antes del envío, pendiente de aprobación y publicación.

> Si solicitas la previsión en el Mac, enviamos a Open-Meteo las coordenadas del lugar elegido. El proveedor puede conservarlas en registros técnicos que elimina a los 90 días. Puedes desactivar las consultas y borrar la caché local desde el panel del mapa.

## Edad, cifrado y revisión

- [Edad](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/). Estimación inicial 4+ para una agenda sin contenido adulto, violencia, apuestas ni publicidad. No orientar a la categoría infantil. El portal destaca dos preguntas nuevas. Distinguir las citas de agenda de las citas románticas y comprobar si compartir eventos transmite la ubicación del usuario a otras personas. Revisar si invitaciones, reservas y publicaciones permiten comunicación directa o difusión amplia de contenido de usuarios. Abrir enlaces externos es distinto de ofrecer navegación libre dentro de la app. Introducir las capacidades reales y conservar el resultado regional calculado por Apple.
- [Cifrado](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption/). Existe cifrado. El perfil privado del Mac usa AES-GCM de CryptoKit con clave de 32 bytes en `Sources/Storage/PrivateProfile.swift`. También hay HTTPS y Llavero. Si los productos finales solo usan el cifrado del sistema Apple, Apple indica que no exige documentación en Connect. Confirmar dependencias por plataforma y responder para cada compilación antes de fijar una exención. No modificar los plist de la candidata firmada.
- App Review necesita contacto privado, instrucciones reproducibles, servicios activos y acceso de prueba cuando corresponda. Verificar acceso sin cuenta, denegación de permisos y escritura real en iCloud, Google y Exchange. En Apple TV probar un enlace ICS real y el mando. La TV es de solo lectura. Revisar accesibilidad por plataforma antes de declarar compatibilidad.
- Pendientes de autorización independiente la transmisión de binarios para validación o carga, TestFlight, envío a revisión y publicación. La exportación local no acredita aceptación por Apple.
