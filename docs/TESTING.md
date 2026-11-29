# Pruebas de lógica financiera

## Target y ejecución

`presupuestoTests` es un target nativo de Unit Testing con Swift Testing, compatible con la configuración actual de Swift y Xcode 27.2. El esquema está compartido y activa cobertura. En Xcode, selecciona ese esquema, el destino y **⌘U**.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

# Ejecución local sin simulador.
xcodebuild -project presupuesto.xcodeproj -scheme presupuestoTests \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test

# Consulta los dispositivos instalados y sustituye SIMULATOR_UDID.
xcrun simctl list devices available
xcodebuild -project presupuesto.xcodeproj -scheme presupuestoTests \
  -destination 'platform=iOS Simulator,id=SIMULATOR_UDID' \
  CODE_SIGNING_ALLOWED=NO test
```

Para guardar resultados y cobertura, añade `-resultBundlePath /tmp/presupuesto-tests.xcresult` con una ruta que todavía no exista. Consulta el informe con `xcrun xccov view --report /tmp/presupuesto-tests.xcresult` o desde Xcode.

## Organización y aislamiento

El target compila los archivos financieros de `presupuesto/Domain/` y `presupuesto/Data/`, referenciados directamente en su fase Sources. No hay copias, dependencias externas ni cambios a las APIs. No utiliza un host de aplicación: así evita ejecutar `MyApp.init()` y abrir `Application Support/MisFinanzas`. Al añadir archivos financieros, actualiza también la membresía del target de pruebas y conserva las mismas opciones de Swift que la app.

Las suites reflejan las carpetas de producción. `Support/FinanceTestFixture.swift` construye un contenedor en memoria nuevo por prueba. Los casos de reapertura, JSON y solo lectura usan directorios temporales únicos con limpieza mediante `defer`. Los casos del store se ejecutan en `MainActor`, con fechas explícitas construidas con su calendario actual; los límites de calendario usan Gregorian, zonas horarias explícitas y años fijos. No se modifica el estado global del calendario ni se depende de la fecha de ejecución.

## Cobertura inicial

| Suite | Declaraciones `@Test` | Alcance |
| --- | ---: | --- |
| Money | 10 | Cantidades, separadores, precisión, tasas y redondeo USD → DOP |
| BudgetPeriod | 5 | Límites inclusivos/exclusivos, bisiestos, diciembre/enero y horario estacional |
| BudgetRule | 6 | Importes mensuales/quincenales, legado, moneda y tasas guardadas |
| FinanceStoreBudget | 14 | Recurrencia, cambios, historial, moneda, tasas y saldo disponible |
| FinanceStore | 9 | Movimientos, validación, jerarquía, totales y orden |
| CategoryLifecycle | 7 | Archivo, restauración por lote y eliminación con traslado |
| PersistenceFailure | 3 | Rollback parcial, fallo real de guardado y store no disponible |
| FinanceRepository | 6 | Recuperación, diferencias, orden, duplicados y reapertura |
| LegacyFinanceImporter | 4 | Importación única, JSON inválido, ausencia y referencias huérfanas |
| **Total** | **64** | Varias declaraciones ejecutan múltiples casos parametrizados |

Verificado con Xcode 27.2: **64 pruebas exitosas, 0 fallidas y 0 omitidas**, tanto en macOS 27.0.1 como en iOS Simulator 27.0 (iPhone 18 Pro Max). La app también compila para iOS Simulator.

La ejecución final en macOS cubre **765 de 893 líneas ejecutables (85.67%)** de los 14 archivos financieros de producción, excluyendo los propios tests. `FinanceRepository.swift` y `StoredFinanceModels.swift` alcanzan 100% de líneas; esto no equivale a cobertura de todas las ramas o combinaciones. No se impone un umbral.

## Comportamientos caracterizados que requieren decisión

- **Integridad referencial (fase 2):** una referencia inválida bloquea la carga, importación o escritura. Las pruebas comprueban la conservación del JSON y del último estado válido.
- **Moneda desconocida:** `BudgetRule.currency` interpreta códigos desconocidos, por ejemplo `EUR`, como DOP. Podría ocultar datos incompatibles. La prueba registra el fallback existente sin cambiarlo.
- **Entrada incompleta:** `Money.parse` acepta `1.` y `1,` como 1. Es una decisión de validación pendiente, no un defecto confirmado.
- **Eliminación e historial (fase 2):** cualquier movimiento, regla de presupuesto o subcategoría impide la eliminación. El traslado a «General» al crear una subcategoría requiere autorización explícita.
- **Redondeo por quincena:** el total mensual suma las conversiones ya redondeadas de cada mitad. Puede diferir de convertir la suma de los importes originales; las pruebas protegen esa regla actual.

## Límites y mantenimiento

No se prueban vistas, navegación, inicialización de la app, formato visual localizado ni dispositivos físicos. Tampoco hay una matriz de migraciones entre versiones de esquemas SwiftData o pruebas de rendimiento con historiales grandes. Los errores cubiertos incluyen duplicados, JSON malformado y un almacén temporal de solo lectura, no agotamiento de disco o corrupción SQLite.

Como las fuentes se compilan dentro del módulo de pruebas, estos tests no validan el enlace o la integración del módulo de la app: verifica también su compilación. No existe una API de presupuesto disponible; el caso correspondiente compara `assignedExpense - actualExpense` mediante `budgetSummary`, sin añadir APIs al dominio.

El error de permiso registrado por SwiftData durante la prueba de solo lectura es intencional. Se exige que la operación lance un error y que el snapshot anterior y los datos persistidos permanezcan intactos.

## Recuperación de datos inconsistentes

Si la carga informa de identificadores duplicados o referencias inválidas, cierra la app. Conserva una copia completa de la carpeta MisFinanzas, incluidos finanzas.json, finanzas.store y sus archivos auxiliares. Trabaja sobre otra copia. Identifica las relaciones por UUID y contrástalas con una copia anterior o con el titular de los datos. Un nombre coincidente no basta para identificar una categoría. Documenta y autoriza cada corrección antes de aplicarla. Verifica movimientos, importes, presupuestos, tasas históricas y totales por mes antes de restaurar la copia reparada. Conserva siempre el original.

## Operaciones puntuales de persistencia

`FinanceStore` prepara un lote con los cambios de dominio y publica el estado después de que el repositorio guarde el lote. El repositorio SwiftData busca por UUID, asigna posiciones al final al insertar y conserva las posiciones de los registros que sobreviven a un borrado. El protocolo también admite un repositorio en memoria que registra lotes e inyecta errores en pruebas del store. La carga y la importación siguen validando el conjunto completo. El reemplazo completo queda disponible para preparar previews y datos de prueba.

La tabla cuenta llamadas a `ModelContext.fetch` en el código, con el almacén ya cargado. Las escrituras indicadas son cambios sobre modelos y llamadas a `save`. Estas cifras excluyen las consultas internas de SwiftData y los tiempos de ejecución.

| Operación | Consultas antes | Consultas ahora | Cambios sobre modelos |
| --- | ---: | ---: | --- |
| Editar un movimiento | 4 | 1 | Se actualiza el movimiento en ambos casos |
| Crear un movimiento | 4 | 2 | Se inserta un movimiento. La segunda consulta obtiene la última posición |
| Borrar un movimiento | 4 | 1 | Se borra el movimiento. Ahora se conservan las posiciones posteriores |
| Cambiar la tasa | 4 | 1 | Se actualiza o inserta la tasa |
| Guardar un movimiento idéntico | 4 | 0 | Ahora se omite también la llamada a `save` |

Las operaciones con varias entidades consultan solo los tipos incluidos en el lote. Cada consulta por UUID agrupa hasta 400 identificadores. Cada lote con cambios efectivos ejecuta un solo `save`.

## Agregaciones financieras por periodo

`PeriodSummaryTests` compara los totales, la planificación, los importes por categoría y la visibilidad de las categorías archivadas con las consultas anteriores. Incluye los tres periodos, los límites entre meses y quincenas, presupuestos sin distribuir, una regla vencida que no reactiva la anterior, importes cero y una tasa histórica distinta de la tasa actual.

Medición en macOS con Xcode 27.2 y configuración Debug. Cada fila muestra la mediana de tres ejecuciones sobre siete categorías y una quincena. Se compara el cálculo del mismo conjunto de resultados en memoria, incluida la visibilidad. La compilación, SwiftData y el renderizado quedan fuera de la medición. Los tiempos dependen de la distribución y del número de categorías.

| Movimientos sintéticos | Consultas anteriores | Agregado compartido |
| ---: | ---: | ---: |
| 100 | 1,513 ms | 0,097 ms |
| 1.000 | 15,852 ms | 0,553 ms |
| 10.000 | 178,753 ms | 4,756 ms |


## Reglas de dominio

`FinanceDomainRulesTests` ejecuta la validación de movimientos, el archivado y la restauración de categorías, la conversión de presupuestos y la resolución de reglas sin crear un contenedor SwiftData. Las pruebas de integración siguen verificando que el store solo publique cambios después de un guardado exitoso.

## Alcance de cambios en presupuestos recurrentes

Los cambios se guardan en una sola transacción con el esquema SwiftData existente. Una modificación de un mes vence al comenzar el siguiente. Si en aquel mes habría seguido vigente una regla anterior, se guarda una continuación con sus importes, moneda, tasa y vencimiento originales. Una regla que comienza en ese mes ya cumple ese papel y se conserva. Si antes no había planificación, el mes permanece sin asignar.

«Hasta la próxima regla» conserva las reglas posteriores. «Reemplazar reglas futuras» sustituye las reglas guardadas de esa categoría desde el mes elegido, previa confirmación. Un importe de cero sigue contando como planificación en su periodo.

Las pruebas cubren reglas futuras inmediatas y separadas por varios meses, el paso de diciembre a enero, la recarga desde SwiftData, la confirmación, las ediciones repetidas, los periodos sin plan y la conservación del vencimiento y de la tasa de una regla histórica.

## Versionado de SwiftData y calendario financiero

`FinanceSchemaV1` conserva las cinco entidades, los nombres, los tipos y los atributos del esquema anterior. El contenedor usa un plan con V1 y sin etapas porque este cambio no modifica la estructura almacenada. La prueba de compatibilidad crea un archivo temporal con el inicializador anterior, lo abre con el plan actual, compara los registros y verifica que se puede guardar y reabrir. No utiliza bases de datos personales ni archivos creados por otros SDK.

Al preparar V2, conserva intactas las definiciones de V1 y declara por separado las entidades que cambien. Prueba la apertura de archivos de cada versión admitida. Usa una etapa ligera para cambios compatibles y una etapa personalizada solo si debe transformarse información. Conserva la ruta del almacén y propaga los errores de apertura. Referencia de Apple sobre [esquemas y migraciones de SwiftData](https://developer.apple.com/videos/play/wwdc2025/291/).

El calendario financiero es gregoriano en `America/Santo_Domingo`. Los movimientos conservan su instante `Date` y se clasifican por el día local de Santo Domingo. El día 16 a las 00:00 abre la segunda quincena. El selector y la presentación de fechas usan el mismo calendario y zona horaria. Un movimiento antiguo próximo a medianoche puede quedar en otro periodo si antes se consultaba desde una zona distinta.

`YearMonth` valida año y mes, permite navegar y se usa como clave de comparación del presupuesto. SwiftData conserva `month` y `endsBefore` como fechas. Los valores nuevos representan el inicio del mes en Santo Domingo. Para leer los antiguos, la app identifica el mes de las fechas que representaban medianoche el día 1 en zonas entre UTC−12 y UTC+14. La zona original nunca se guardó. Fechas importadas que no representen ese límite y calendarios no gregorianos no se pueden interpretar con certeza. Se conservan los valores originales. Si se persisten claves explícitas en una versión futura, conviene añadirlas de forma compatible y revisar los casos ambiguos antes de sustituir las fechas.
