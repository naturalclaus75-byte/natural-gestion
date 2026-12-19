# Diccionario físico de configuración del comercio — `business_settings`

**Fecha:** 19/12/2026  
**Estado:** ficha física preliminar con núcleo relacional cerrado y representación de valores propuesta, pendiente de cotejo técnico antes de DDL. No es implementación.

## 1. Propósito y alcance

`business_settings` almacena parámetros generales de un comercio. Su ámbito es exclusivamente tenant (`T`): cada clave tiene un valor general dentro de un `business_id`. Las sucursales heredan ese valor, salvo que exista una excepción explícita y permitida en `branch_settings`.

No contiene:
- Configuración por producto/sucursal, que corresponde a `product_branch_settings`.
- Preferencias de notificación por usuario, que corresponden a `notification_preferences`.
- Configuración de plataforma, proveedores o secretos.
- Valores históricos de operaciones: ventas, precios aplicados, costos y demás snapshots no se recalculan al cambiar settings.

## 2. Identidad y claves

| Atributo | Definición |
|---|---|
| Entidad | `business_settings` |
| Ámbito | T — tenant |
| PK | `(business_id, key)` |
| Padre | `businesses` |
| FK | `business_id → businesses.id`; debe implementarse como FK compuesta si la clave candidata tenant-safe de `businesses` está disponible |
| Cardinalidad | Una fila por clave y comercio |
| Mutabilidad | Configuración actual mutable, con auditoría de cambios |
| Borrado | No borrar físicamente desde runtime ordinario |

La clave es estable, normalizada y sensible a un catálogo cerrado de parámetros. No se permiten claves arbitrarias enviadas por clientes ni creación dinámica de nuevas claves desde UI.

## 3. Claves funcionales confirmadas

La documentación actual permite identificar estas claves sin inferir otras:

| `key` | Valor lógico | Tipo/validación | Default o alcance |
|---|---|---|---|
| `functional_currency_code` | Código ISO 4217 | Código existente en `currency_definitions`; validar existencia y estado permitido | ARS para comercios argentinos; el alta debe resolver explícitamente la moneda para otros países |
| `allow_negative_stock` | Booleano | Solo true/false; no aceptar strings, números ni null | Política exclusiva del comercio; uniforme para todas las sucursales |

La moneda funcional del comercio no implica conversión automática de monedas ni autoriza mezclar importes históricos de monedas diferentes. Los precios y sus historiales referencian `currency_definitions`; la coincidencia con moneda funcional se valida al publicar según la matriz relacional. Los algoritmos de conversión y contabilidad multimoneda siguen fuera de alcance.

`allow_negative_stock` no es sobrescribible por sucursal. Cambiar esta política no reescribe movimientos, ventas, costos ni snapshots anteriores.

No se agregan otras claves por analogía. Cada nueva clave requiere definición funcional, tipo, default, ámbito, sensibilidad, validación, permiso y política de migración.

## 4. Representación física del valor

La matriz maestra define PK `(business_id,key)` y enumera al menos las dos claves anteriores, pero los documentos normativos revisados no fijan una columna física de valor ni su tipo SQL. Por tanto:

- No se afirma que exista hoy `value`, `value_json`, `value_text` o columnas tipadas.
- No se aprueba todavía JSONB ni una familia de columnas tipadas.
- La ficha de `branch_settings` debe utilizar exactamente la misma representación canónica una vez seleccionada.
- No permitir dos representaciones simultáneas ni fallback silencioso entre ellas.

**Criterio recomendado para el cierre:** una única columna `value_json JSONB NOT NULL`, con valores JSON escalares (string para `functional_currency_code`, boolean para `allow_negative_stock`), sin objetos/arreglos salvo que una futura clave lo requiera expresamente. La API valida el tipo exacto según el registro de clave; no basta con que el JSON sea sintácticamente válido. Esta recomendación es una propuesta de diseño, no una decisión ya presente en la documentación ni autorización para generar DDL.

Alternativa a evaluar antes de aprobar: columnas tipadas por clase de valor. Solo se adoptará si aporta integridad declarativa real sin producir columnas simultáneas ambiguas o complejidad innecesaria. La elección debe hacerse una sola vez y compartirse con `branch_settings`.

## 5. Catálogo de claves

El catálogo lógico debe estar versionado en el código/contrato del backend o en una entidad normalizada aprobada. Para cada clave contendrá:

- `key` estable y única.
- Tipo de valor y validador estricto.
- Ámbito: `business_only` o `business_and_branch_override`.
- Default, indicando si es universal o condicionado por país.
- Sensibilidad y tratamiento de auditoría.
- Permiso requerido y operaciones permitidas.
- Compatibilidad hacia atrás y migración cuando cambie el tipo.

En esta versión:
- `functional_currency_code`: `business_only`; no override de sucursal.
- `allow_negative_stock`: `business_only`; no override de sucursal.
- No hay claves `business_and_branch_override` confirmadas en el relevamiento actual.

No se crea una tabla catálogo adicional sin demostrar que necesita administración en runtime. Si se adopta catálogo en base de datos, deberá tener claves únicas y versionado, y no podrá permitir que un administrador comercial invente permisos o ámbitos.

## 6. Integridad referencial y validaciones

- PK `(business_id,key)`.
- FK tenant-safe hacia `businesses`; ninguna fila huérfana.
- Para `functional_currency_code`, referencia lógica/relacional al catálogo global `currency_definitions(code)`. La FK exacta debe cotejar tipo, collation y clave candidata de ese catálogo antes del DDL.
- Para `allow_negative_stock`, validar boolean real.
- Rechazar claves desconocidas, valores NULL, tipos incorrectos y valores fuera del catálogo.
- No duplicar `functional_currency_code` en `branch_settings`.
- La configuración de una sucursal no puede relajar una regla de comercio.
- La actualización de la moneda funcional debe validar coherencia con precios vigentes y reglas de publicación; no convertir ni reescribir registros históricos automáticamente.

## 7. Auditoría, versionado y concurrencia

La tabla representa el valor actual, no un ledger. Cada alta/cambio debe generar evidencia en el mecanismo de auditoría común con tenant, actor, clave, valor anterior/nuevo (o hashes/redacción cuando corresponda), instante y motivo cuando la operación sea sensible.

- Solo servicio/API autorizado modifica settings.
- `business_id` y `key` son inmutables en UPDATE; cambiar una clave equivale a operación controlada de baja/alta.
- No aceptar timestamps ni actor suministrados como autoridad por el cliente.
- Reintentos deben ser idempotentes.
- Ediciones concurrentes incompatibles producen conflicto explícito mediante versión/ETag o mecanismo equivalente.
- Los cambios no alteran snapshots históricos ni disparan recálculos retroactivos.
- No guardar secretos, tokens, contraseñas ni credenciales de proveedores en esta tabla.

La conservación de versiones históricas completas se resuelve mediante auditoría común, no mediante duplicación de una tabla de eventos ad hoc.

## 8. RLS y permisos

La matriz vigente clasifica `business_settings` como T:
- SELECT dentro del tenant activo y con permiso de configuración.
- INSERT/UPDATE dentro del tenant activo y con permiso de configuración.
- DELETE físico denegado en runtime ordinario; bajas/purgas por procedimiento separado y auditable.
- Prohibido alterar `business_id` o `key`.

La política debe comprobar identidad autenticada, membresía activa, rol/permisos y estado contractual del comercio según el flujo. El tenant se deriva del contexto seguro fijado por backend; un `business_id` enviado por el cliente o una GUC manipulable no constituyen autenticación.

El código atómico de permiso y los predicados `USING/WITH CHECK` aún deben definirse en el desglose RLS de 202 entidades. No se inventa un código.

## 9. Pruebas de aceptación

| ID | Caso | Resultado esperado |
|---|---|---|
| BSET-01 | Crear configuración para tenant válido | Una fila única por clave |
| BSET-02 | Repetir alta de misma clave | Conflicto/actualización controlada; nunca duplicado |
| BSET-03 | Leer desde otro tenant | Sin visibilidad |
| BSET-04 | Escribir sin permiso | Rechazo |
| BSET-05 | Escribir con membresía revocada | Rechazo |
| BSET-06 | Clave desconocida | Rechazo |
| BSET-07 | `allow_negative_stock` con valor no booleano | Rechazo |
| BSET-08 | `functional_currency_code` inexistente | Rechazo |
| BSET-09 | Código de moneda válido | Aceptación tras validación de catálogo |
| BSET-10 | Cambiar moneda funcional | No reescribe precios ni snapshots históricos |
| BSET-11 | Cambiar `allow_negative_stock` | No cambia configuración por sucursal ni historial |
| BSET-12 | Dos actualizaciones concurrentes | Conflicto explícito, no last-write-wins silencioso |
| BSET-13 | Intentar cambiar `business_id` o `key` | Rechazo |
| BSET-14 | Intentar guardar token/credencial | Rechazo por contrato de datos |

Estas pruebas son criterios documentales; no fueron ejecutadas.

## 10. Dependencias y cierre

1. Confirmar la representación canónica del valor para `business_settings` y `branch_settings` (recomendación: JSONB escalar validado por catálogo).
2. Cotejar `currency_definitions` para cerrar tipo, clave candidata y FK.
3. Definir permiso atómico y desglosar RLS por rol/operación.
4. Actualizar la ficha de `branch_settings` con el mismo tipo/contrato de valor y catálogo.
5. Completar constraints, índices, ON DELETE/UPDATE y pruebas contra DDL real cuando exista.

## 11. Dictamen

Quedan cerrados documentalmente el ámbito tenant, PK lógica, claves funcionales confirmadas, restricciones de negocio, auditoría, concurrencia, RLS conceptual y 14 pruebas. La columna de valor y la FK concreta a moneda siguen pendientes de aprobación/cotejo técnico; por ello esta ficha es preliminar y no habilita DDL ni M06.
