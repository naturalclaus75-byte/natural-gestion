# Auditoría de seguridad de ámbitos y RLS del dominio de gastos

**Fecha:** 20 de diciembre de 2026.  
**Estado:** revisión documental cruzada; hallazgos y controles requeridos, sin cambios de catálogo ni de políticas ejecutables.  
**Alcance:** `expenses`, `expense_payments`, `expense_payment_components`, `expense_allocations`, permisos de gastos, alcance de membresías y RLS.  
**No es:** DDL, migración, implementación de API/RLS ni prueba ejecutada.

## 1. Dictamen

La clasificación documental vigente separa cuatro responsabilidades:

| Entidad | Clasificación | Interpretación de seguridad |
|---|---|---|
| `expenses` | T/B | Cada fila debe declarar si el gasto pertenece al comercio o a una sucursal. No se admite ámbito ambiguo. |
| `expense_payments` | B/H | Pago ejecutado desde una sucursal pagadora; los hechos confirmados son históricos e inmutables. |
| `expense_payment_components` | B/H | Componentes multimedio del pago, vinculados al ámbito de la sucursal pagadora y sus ledgers. |
| `expense_allocations` | H/T | Distribución histórica dentro del comercio, con destinos que pueden comprender varias sucursales. |

La separación T/B y H/T es razonable para el modelo multi-sucursal, pero exige que la autorización de cada destino se realice explícitamente. El ámbito tenant de `expenses.allocate` no debe convertirse en un bypass del alcance de sucursal.

## 2. Hallazgo principal: permiso tenant y destinos branch

El catálogo técnico clasifica:

- `expenses.read`: ámbito `branch`.
- `expenses.manage`: ámbito `branch`.
- `expenses.pay`: ámbito `branch`, especial y no delegable.
- `expenses.allocate`: ámbito `tenant`, ordinario y delegable bajo autoridad del delegante.

La asignación puede distribuir un gasto del comercio entre varias sucursales. Por ello, el permiso de operación se modela a nivel tenant; sin embargo, el servicio debe verificar individualmente cada sucursal destino.

**Regla obligatoria de autorización:**

1. El actor debe pertenecer al comercio activo y tener `expenses.allocate`.
2. El gasto fuente debe pertenecer al mismo comercio y estar en un estado distribuible.
3. Cada sucursal destino debe pertenecer al mismo comercio.
4. Cada destino debe estar dentro del alcance efectivo de sucursales de la membresía, salvo una autorización consolidada explícita y documentada que habilite esa operación concreta.
5. La suma distribuida, la moneda y el total del gasto deben validarse en una misma transacción.
6. El servicio no debe aceptar del cliente un `business_id`, una membresía ni un alcance de sucursal como autoridad; los deriva del contexto autenticado y los vuelve a validar.
7. Una distribución que abarque varias sucursales no concede al actor lectura, edición, pago ni acceso general a los documentos de esas sucursales.

**Conclusión:** `expenses.allocate` tenant no significa “todas las sucursales”. Significa que la operación es del comercio; el conjunto de destinos sigue limitado por la autorización efectiva de la membresía.

## 3. Gasto T/B: discriminación obligatoria por fila

El inventario físico declara `expenses` como T/B y establece que el tenant es obligatorio y `branch_id` solo existe cuando la fila es de sucursal. La matriz RLS también diferencia el comportamiento:

- Gasto con alcance business: requiere permiso consolidado.
- Gasto con alcance branch: requiere sucursal autorizada.
- INSERT: tenant obligatorio y sucursal coherente con el ámbito declarado.
- UPDATE: borrador editable; gasto confirmado no se reescribe.
- DELETE: solo baja lógica de borrador; no se borra físicamente un gasto confirmado.

Antes del DDL debe cerrarse la representación física del discriminador T/B y la regla de integridad que impida combinaciones inválidas. No se propone un nombre de columna ni un CHECK concreto porque el diccionario físico de gastos aún no define la cabecera completa.

**Control de API y RLS:** la política no debe inferir que una fila es T o B por la mera presencia de un UUID enviado por el cliente. La decisión debe derivarse del tipo de recurso y de datos persistidos, y validarse tanto en la API como en la política de filas.

## 4. Pagos y componentes B/H

`expense_payments` y `expense_payment_components` se clasifican B/H. La operación de pago se ejecuta desde una sucursal pagadora autorizada y con `expenses.pay`.

Controles obligatorios:

- El pago debe corresponder a un gasto del mismo comercio y a un contexto de sucursal permitido por la regla del gasto.
- La sucursal pagadora debe ser válida y estar dentro del alcance del actor.
- Cada medio de pago debe estar habilitado para esa sucursal y para el tipo de cuenta/caja utilizado.
- La suma de componentes debe coincidir exactamente con el importe del pago en la moneda correspondiente.
- Cada componente debe producir como máximo el efecto financiero permitido en caja o fondos; no duplicar un mismo egreso entre ledgers.
- Confirmado el pago, pago y componentes son inmutables.
- La corrección se realiza mediante reversión/compensación autorizada, no por UPDATE/DELETE del hecho confirmado.
- Las claves de idempotencia deben impedir pagos o movimientos duplicados ante reintentos concurrentes.

La clasificación B/H no debe resolverse con una política que permita consultar todo el histórico del tenant: la lectura conserva la sucursal pagadora y el permiso financiero aplicable.

## 5. Asignaciones H/T y RLS

La asignación es un hecho histórico que puede tener ámbito consolidado del comercio y destinos por sucursal. La política debe comprobar:

- tenant del gasto fuente;
- tenant de cada sucursal destino;
- alcance branch del actor para cada destino;
- estado y elegibilidad del gasto;
- ausencia de doble asignación;
- suma de importes asignados contra el total distribuible;
- moneda y precisión compatibles;
- idempotencia y concurrencia al confirmar;
- inmutabilidad posterior y corrección por evento/asignación compensatoria.

La lectura consolidada debe filtrar los destinos por sucursales autorizadas. Si el usuario solo tiene acceso a algunas sucursales, no debe recibir datos, totales ni detalles de destinos no autorizados. Si el producto necesita mostrar un total global, deberá definirse una capacidad de informe consolidado y una regla de agregación que no filtre información de sucursales ajenas al alcance; no se presume que `expenses.allocate` otorgue esa capacidad de lectura.

## 6. Brechas documentales que siguen abiertas

1. La cabecera física completa de `expenses`, `expense_payments` y `expense_allocations` no está definida columna por columna.
2. No está formalizado el discriminador físico T/B de `expenses` ni sus restricciones.
3. Falta especificar las claves candidatas y FK compuestas concretas para asegurar tenant, gasto, sucursal pagadora y sucursales destino.
4. La semántica física exacta de los destinos de `expense_allocations` y la forma de representar una asignación consolidada requieren cierre en el diccionario.
5. No hay políticas SQL RLS ejecutables ni grants verificados.
6. No se ha demostrado mediante pruebas negativas que un actor con permiso tenant de asignación no pueda leer o modificar sucursales fuera de su alcance.
7. La brecha de permisos para cancelar gastos confirmados, revertir pagos y revertir asignaciones permanece separada y pendiente de decisión; este documento no agrega permisos ni presupone equivalencias.

## 7. Matriz de pruebas requeridas (no ejecutadas)

| ID | Escenario | Resultado esperado |
|---|---|---|
| GSEC-01 | Membresía del comercio A intenta leer gasto del comercio B | Denegado por API y RLS. |
| GSEC-02 | Usuario con acceso a sucursal A consulta gasto B de sucursal B | Denegado. |
| GSEC-03 | Usuario con `expenses.allocate` y alcance solo sucursal A asigna a A | Permitido si el gasto y estado son elegibles. |
| GSEC-04 | Mismo usuario intenta agregar sucursal B fuera de alcance | Operación completa rechazada; sin asignación parcial. |
| GSEC-05 | Usuario con `expenses.allocate` intenta leer gastos de sucursales no autorizadas | Denegado; el permiso no amplía lectura. |
| GSEC-06 | Usuario con `expenses.manage` branch intenta editar gasto de otra sucursal | Denegado. |
| GSEC-07 | Usuario sin `expenses.pay` intenta confirmar pago | Denegado aunque pueda consultar o gestionar borradores. |
| GSEC-08 | Usuario con `expenses.pay` intenta pagar desde sucursal fuera de alcance | Denegado. |
| GSEC-09 | Componente de pago pertenece a otro tenant/sucursal | FK/servicio rechaza la operación. |
| GSEC-10 | Componentes no suman el total del pago | Rechazo atómico. |
| GSEC-11 | Reintento concurrente de la misma orden de pago | Un solo pago y un solo efecto de ledger. |
| GSEC-12 | UPDATE/DELETE de pago o componente confirmado | Denegado; solo compensación autorizada. |
| GSEC-13 | Asignación con sucursal destino de otro tenant | Rechazada por integridad referencial y servicio. |
| GSEC-14 | Dos confirmaciones concurrentes exceden el total asignable | Como máximo una combinación válida; no se supera el total. |
| GSEC-15 | Lectura consolidada con alcance parcial | Solo filas/destinos autorizados; sin filtración por agregados. |
| GSEC-16 | Contexto de sucursal de una solicitud se reutiliza en otra | Contexto limpio; segunda solicitud no hereda sucursal ni tenant. |
| GSEC-17 | Usuario intenta enviar manualmente otro business_id o membership_id | Ignorado o rechazado; autoridad derivada del servidor. |
| GSEC-18 | Actor intenta revertir pago o asignación usando solo `expenses.pay` o `expenses.allocate` | Denegado; la reversión requiere capacidad explícita pendiente de definición. |

## 8. Acciones de cierre

- Mantener sin cambios el catálogo de permisos y las plantillas iniciales hasta aprobar la política de cancelación/reversión y la delegación.
- Completar el diccionario físico de gastos antes de fijar columnas, PK/FK, índices y CHECK.
- Convertir las reglas de este documento en políticas RLS y validaciones server-side únicamente después de cerrar el contrato físico.
- Incorporar los escenarios GSEC-01 a GSEC-18 al plan de pruebas PostgreSQL/RLS cuando exista fixture fiel a las tablas reales.
- No permitir que una prueba sintética con columnas inventadas se presente como validación del esquema productivo.

## 9. Estado de implementación

Esta auditoría es documental. No se modificaron permisos, roles, plantillas, tablas, políticas RLS ni datos. No se ejecutó SQL, PostgreSQL, DDL, migración ni harness. M06 continúa bloqueado hasta completar las fuentes físicas, decisiones pendientes, seguridad ejecutable y pruebas correspondientes.


## 10. Conciliación con las cinco plantillas iniciales

Se cotejaron el catálogo atómico, la matriz técnica de clasificación y las cinco plantillas iniciales:

| Plantilla | Permisos de gastos | Dictamen |
|---|---|---|
| Administrador | `expenses.read`, `expenses.manage`, `expenses.pay`, `expenses.allocate` | Coherente con administración operativa; `expenses.pay` sigue siendo especial/no delegable y el alcance real depende de las sucursales asignadas a la membresía. |
| Encargado | `expenses.read`, `expenses.manage` | Puede consultar y gestionar gastos no pagados dentro de sus sucursales; no registra pagos ni distribuye gastos. |
| Vendedor/cajero | Sin permisos de gastos | Correcto: no recibe acceso financiero de gastos por su función de atención/cobro de ventas. |
| Operador de stock | Sin permisos de gastos | Correcto: compras, recepciones e inventario no implican autorización para registrar o distribuir gastos. |
| Consulta | Sin permisos de gastos explícitos | Correcto: no se concede lectura financiera sensible por el solo rol de consulta general. |

### 10.1 Observaciones de consistencia

1. La matriz de plantillas declara expresamente que rol y alcance de sucursales son controles independientes y que combinar roles no amplía el alcance. Esto respalda el control por destino definido en esta auditoría.
2. Administrador puede tener todas las sucursales o una selección explícita. En el segundo caso, `expenses.allocate` no debe permitir destinos fuera de esa selección.
3. Encargado no recibe `expenses.allocate`; no hay una brecha que obligue a añadirlo.
4. No se detecta concesión implícita de pagos de gastos a Vendedor/cajero ni a Operador de stock.
5. El Administrador recibe `expenses.pay` en la plantilla, pero el permiso permanece marcado como especial y no delegable. Su inclusión inicial debe interpretarse como asignación explícita de la plantilla base, no como capacidad para que cualquier administrador lo delegue a otros roles.
6. Ninguna plantilla concede cancelación de gasto confirmado, reversión de pagos o reversión de asignaciones. Esta omisión es intencional mientras la brecha de autorización no tenga decisión aprobada.

**Dictamen de plantillas:** no se modifican las cinco plantillas. El único control pendiente de implementación que esta conciliación enfatiza es que incluso la plantilla Administrador respete el alcance de sucursales elegido para la membresía en cada asignación multi-sucursal. La autoridad de Propietario y los procesos de gobierno siguen siendo rutas separadas, no permisos implícitos.

