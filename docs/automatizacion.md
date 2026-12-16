# Automatización de ownCalendar

## Teclado

| Combinación | Acción |
|---|---|
| ⌘← y ⌘→ | Periodo anterior y siguiente |
| ⌘T | Hoy |
| ⇧⌘N | Abrir el editor con la captura actual |
| ⌘P | Imprimir o guardar PDF |
| ⌘Z y ⇧⌘Z | Deshacer y rehacer cambios de agenda |
| ⌘X, ⌘C y ⌘V | Cortar, copiar y pegar en la selección |
| ⌥⌘ y tecla configurada | Abrir la miniagenda cuando el atajo global está activado en Ajustes |
| Esc e Intro | Cancelar o confirmar cuando el diálogo ofrece esas acciones |

## Menús

El menú Archivo de la ventana reúne invitaciones, disponibilidad conjunta, vista y aspecto, mantenimiento, reconstrucción de índices, restauración de SQLite, reemplazos, reglas de bloqueo, informes, captura de líneas como tareas, importación ICS y exportación de periodo, calendario, agenda o CSV. Incluye edición múltiple, impresión, archivo, recuperación y copias. En Edición se puede deshacer y rehacer. La miniagenda permite crear, separar, abrir la agenda y salir.

## Enlaces y AppleScript

| Enlace | Efecto |
|---|---|
| `owncalendar://new?text=Caf%C3%A9%20a%20las%2011` | Revisar un borrador antes de guardar |
| `owncalendar://day?date=2027-01-21` | Abrir un día local |
| `owncalendar://search?q=Caf%C3%A9` | Filtrar la agenda |
| `owncalendar://item?id=DA298880-3BB0-4D26-97B4-8E87DF5034F3` | Seleccionar un UUID local existente |

Codifica el valor como componente de URL. Se admite un parámetro de hasta 2048 caracteres. No se admiten comandos de envío ni borrado. Los enlaces webcal y archivos ICS se abren desde macOS por separado.

Con la app instalada, abre este ejemplo en Editor de Scripts. El resultado indica que se ha aceptado el enlace para abrirlo. El editor permite descartar el borrador.

```applescript
tell application id "dev.owncalendar.mac"
    open calendar link "owncalendar://new?text=Caf%C3%A9%20a%20las%2011"
end tell
```

## Raycast

Desde Automation/Raycast ejecuta `npm ci --ignore-scripts` y `npm run build`. Importa el directorio de la extensión en Raycast. El comando Open ownCalendar permite elegir Draft, Search o Date. Escribe la fecha como AAAA-MM-DD. La extensión abre un enlace local y no lee la base de datos. Se ha probado la compilación, no la interacción desde una instalación de Raycast.
