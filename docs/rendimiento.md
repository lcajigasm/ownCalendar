# Rendimiento de la agenda

Medición del 16 de diciembre de 2026 en Mac Studio Mac13,1, Apple M1 Max con 32 GiB, arm64, macOS 27.3 (26C62), Xcode e Instruments 27.3 (27C47). Compilación Release.

## Método reproducible

Ejecuta `scripts/profile.sh` en el Mac de referencia. Se crea una carpeta nueva en `.build` con una base SQLite sintética, datos de la máquina, métricas JSON, una grabación de Instruments Time Profiler y su índice. No publiques las trazas porque contienen identificadores del equipo. Las duraciones se toman en una ejecución independiente de la grabación. El script comprueba la presencia de muestras de perfil en el índice y devuelve error si se supera algún presupuesto. Para comparar, pasa como argumento el archivo metrics.json de una ejecución anterior. Una subida superior al 15 % y a una unidad (0,1 puntos en CPU) se señala para investigación.

Se generan 100 000 citas de una hora en 20 calendarios, 100 por día, separadas por diez minutos. La apertura abarca la comprobación de SQLite y la lectura y descodificación de la agenda. Se calientan tres semanas y se miden 30 más. La semana incluye la expansión y distribución de 700 citas en columnas. La búsqueda combina la consulta FTS por «Ensayo» y el filtrado de resultados en memoria. Deben aparecer 100 resultados cada vez. El percentil 95 corresponde a la posición 29 de 30 muestras ordenadas. Los datos no incluyen la latencia de dibujo ni la de servicios externos.

## Resultados

| Ejecución | Apertura ms | Búsqueda p95 ms | Semana p95 ms | RSS máximo MiB |
|---|---:|---:|---:|---:|
| Antes del filtrado por intervalo | 1308,1 | 184,5 | 75,9 | 432,9 |
| Con filtrado, misma base | 1825,6 | 87,5 | 13,0 | 332,6 |
| Con filtrado, base nueva | 1433,5 | 75,8 | 8,1 | 350,5 |

Los tres ensayos cumplen 2000 ms para apertura y 200 ms para los dos percentiles. La apertura varió entre ejecuciones y merece seguimiento. La optimización reduce el trabajo por semana al excluir citas simples fuera del intervalo antes de expandirlas. Conserva series, fechas adicionales, citas flotantes, días completos y márgenes de los reflejos. El proceso de medición sin interfaz usó un 0,00054 % de un núcleo durante cinco segundos de espera en la última ejecución.

## Ventana y reposo

![Semana con citas de ejemplo](images/week.png)

Después de `scripts/xcode.sh`, ejecuta `.build/Xcode/Build/Products/Release/OwnCalendar.app/Contents/MacOS/OwnCalendar --smoke-test --dense-week`. Se abre la ventana de Semana sobre una agenda temporal de 100 000 citas distribuidas en 20 calendarios, con 700 citas semanales. Se dejan cuatro segundos para estabilizar la vista y se mide el tiempo de CPU del proceso durante diez segundos. La ventana Release registró un pico de 542,0 MiB y un 0,035 % de un núcleo en reposo. Esta prueba omite cuentas reales y sondeo de red. La traza independiente de Time Profiler de la última ejecución produjo 3931 muestras exportadas.

![Semana en orden cronológico](images/chronological.png)

La prueba de accesibilidad usa la lista cronológica de AppKit de la misma semana. Comprueba el desplazamiento con la flecha abajo y el rol de botón, título, calendario y horario de 700 citas. Activa la última cita mediante la acción de accesibilidad y verifica que aparece su inspector. Esta comprobación interna no evalúa la locución de VoiceOver ni el árbol completo de la cuadrícula gráfica.

```sh
.build/Xcode/Build/Products/Release/OwnCalendar.app/Contents/MacOS/OwnCalendar --smoke-test --dense-week --audit-accessibility --audit-cards
.build/Xcode/Build/Products/Release/OwnCalendar.app/Contents/MacOS/OwnCalendar --smoke-test --dense-week --audit-accessibility --english-week
```

Se inspeccionaron 700 controles por configuración. En español se eligieron lunes, 24 horas y 13 puntos. En inglés se eligieron domingo, 12 horas y 24 puntos. Se comprobaron la medianoche, el mediodía, la flecha abajo y la apertura del inspector en ambas configuraciones.

En un Mac de prueba con VoiceOver activo, se cambió de fila con el teclado y se copió la última frase de VoiceOver en cada paso. Se identificaron en orden «Prueba 1» y «Prueba 2». Esta prueba verifica el texto anunciado. La calidad del audio requiere revisión humana.

La prueba de tarjetas combina dos temas, cinco colores, selección, contraste aumentado y diferenciación sin color. Para cada una de las 80 imágenes comprueba que tanto el título como la hora tengan más de 20 píxeles de trazo con una relación de contraste de al menos 4,5 a 1 respecto al fondo. También verifica que la reducción de movimiento desactive las animaciones de la ventana. La medición cubre estas muestras de texto, no toda la interfaz.
