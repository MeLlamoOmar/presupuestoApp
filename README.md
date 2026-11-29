# Presupuesto

App de finanzas personales desarrollada con SwiftUI y SwiftData para registrar ingresos y gastos, planificar presupuestos mensuales y dividirlos en quincenas.

Está pensada para llevar las finanzas en pesos dominicanos (DOP), incluyendo gastos que se facturan en dólares y se pagan en pesos.

## Funcionalidades

- **Resumen mensual:** ingresos recibidos, gastos registrados, balance y comparación con la planificación.
- **Movimientos:** registro, edición y eliminación de ingresos y gastos con fecha, categoría y nota. El historial permite filtrar por tipo y categoría.
- **Presupuestos por quincena:** asignaciones para los días 1–15 y del 16 al final del mes, con un total mensual. El editor permite aplicar un cambio solo al mes seleccionado, hasta la próxima regla guardada o desde ese mes en adelante. Reemplazar reglas guardadas requiere confirmación. Un presupuesto de cero sigue siendo una planificación.
- **Presupuestos en dólares:** importes en USD convertidos a DOP con una tasa configurada manualmente en Ajustes. Cada presupuesto conserva la tasa con la que se guardó; los movimientos se registran en pesos.
- **Categorías y subcategorías:** organización con un nivel de subcategorías, moneda preferida, iconos de SF Symbols y una paleta de 12 colores. Las subcategorías pueden heredar la apariencia del grupo o personalizarla.
- **Archivo y restauración:** las categorías archivadas conservan su historial y el presupuesto del mes actual. Sus presupuestos dejan de repetirse desde el próximo mes; restaurarlas no reactiva los presupuestos cerrados.
- **Eliminación de categorías:** solo se pueden eliminar categorías vacías, sin movimientos, reglas de presupuesto ni subcategorías, incluidas las archivadas. Para dejar de usar una categoría con historial, archívala.
- **Traslado explícito:** al añadir una subcategoría a una categoría con registros directos, debes autorizar su traslado a «General». Cancelar conserva las asignaciones originales.
- **Guardado local:** los registros se almacenan en el dispositivo mediante SwiftData.

## Tecnología y organización

- **SwiftUI:** interfaz, navegación y previews.
- **SwiftData:** persistencia local.
- **Observation:** actualización de las vistas a partir del estado de la app.
- **Decimal:** representación de importes monetarios.

```text
presupuesto/
├── App/                 # Entrada de la app y navegación principal
├── Domain/              # Modelos, monedas, periodos y cálculos monetarios
├── Data/                # Store, consultas y operaciones sobre categorías
│   └── Persistence/     # Modelos SwiftData, repositorio e importación local
├── Features/
│   ├── Dashboard/       # Resumen mensual
│   ├── Movements/       # Historial y editor de movimientos
│   ├── Budgets/         # Planificación mensual y por quincenas
│   ├── Categories/      # Categorías, apariencia, archivo y eliminación
│   └── Settings/        # Tasa de cambio
└── Shared/Components/   # Componentes reutilizables de interfaz
```

## Ejecutar el proyecto

1. Abre `presupuesto.xcodeproj` en Xcode.
2. Selecciona el esquema `presupuesto` y un simulador compatible.
3. Ejecuta la app con **⌘R**.

El destino de iOS está configurado actualmente en **iOS 27.0**. Se necesita una versión de Xcode con el SDK correspondiente. Para ejecutar en un iPhone, configura tu equipo de desarrollo en **Signing & Capabilities**.

Las pantallas principales y los editores incluyen previews para facilitar los cambios de interfaz.

## Pruebas automatizadas

Selecciona el esquema compartido `presupuestoTests` en Xcode y ejecuta **⌘U**. Utiliza Swift Testing y prueba los archivos financieros de producción sin lanzar la app ni abrir sus datos habituales.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project presupuesto.xcodeproj -scheme presupuestoTests \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

También admite iOS Simulator. Consulta [la guía de pruebas](docs/TESTING.md) para ejecutar en un simulador, revisar la cobertura y conocer los comportamientos pendientes de evaluación.

## Primeros pasos

1. Revisa las categorías iniciales y crea las subcategorías que necesites.
2. Si vas a presupuestar en USD, configura la tasa de cambio en **Ajustes**.
3. Asigna ingresos esperados y gastos por quincena en **Presupuestos**.
4. Registra los movimientos reales y consulta el avance en **Inicio** e **Historial**.

Guardar un presupuesto no crea movimientos automáticamente. La planificación y los ingresos o gastos reales se registran por separado.
