# Preflight de completitud física para la fixture RLS de siete tablas

**Fecha:** 18/12/2026  
**Estado:** auditoría documental de preparación. No contiene DDL ejecutable, no crea objetos y no acredita pruebas PostgreSQL.  
**Objetivo:** decidir si los diccionarios actuales permiten construir una fixture fiel, sin inventar columnas, restricciones ni políticas.

## 1. Dictamen

**La fixture física todavía no está lista para construirse.** Los diccionarios describen las siete entidades y buena parte de sus columnas/reglas, pero no constituyen un esquema SQL completo y uniforme. Hay relaciones e índices definidos en documentos separados, y el perfil RLS no contiene predicados SQL ejecutables. Además, varias decisiones funcionales/monetarias permanecen abiertas.

Por lo tanto, no se debe generar una fixture abreviada que se presente como equivalente a las tablas reales. El siguiente entregable debe ser un manifiesto de cierre por tabla, cotejado con todas las fuentes normativas y aprobado antes de escribir SQL de fixture.

Este dictamen no invalida el plan de adaptación del harness: precisa su precondición física.

## 2. Fuentes revisadas

- `DICCIONARIO_FISICO_COMPRAS_PROVEEDORES_RECEPCIONES.md` — recepciones y devoluciones.
- `DICCIONARIO_FISICO_INVENTARIO_MOVIMIENTOS.md` — libro de movimientos y proyecciones.
- `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md` — productos y eventos de costo.
- `INVENTARIO_FISICO_Y_PERFILES_RLS.md` — clasificación y perfiles de acceso.
- `MATRIZ_POLITICAS_RLS.md` — reglas de alcance tenant/sucursal.
- `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md` — reglas relacionales generales.
- `AUDITORIA_CLAVES_CANDIDATAS_FK_E_INDICES_COMPRAS_2026-12-18.md` y `MATRIZ_INDICES_SOPORTE_FK_COMPRAS_INVENTARIO_COSTOS_FONDOS_2026-12-18.md` — claves candidatas e índices.
- Plan de adaptación, algoritmo, diseño del constraint trigger y especificación de migración del 18/12/2026.

Los diccionarios se declaran especificaciones físicas preliminares, no DDL ejecutable.

## 3. Cobertura observada por tabla

| Tabla | Información física documentada | Cierre que falta antes de fixture |
|---|---|---|
| `purchase_receipts` | Columnas principales, estado `draft/confirmed/cancelled`, timestamps/actores, aprobación, claves candidatas de negocio y relación con compra/sucursal. | Inventario exhaustivo de todas las columnas, tipos/defaults/nullability; lista íntegra de CHECK/UNIQUE/FK e índices; definición final de la relación con sucursal y membresías; política RLS efectiva y grants. |
| `purchase_receipt_items` | Columnas principales, cantidades y snapshots, tipos NUMERIC, FK compuestas a recepción/compra/producto/unidad y reglas de aceptación. | DDL completo y catálogo exhaustivo de constraints/índices; reconciliar la UNIQUE de origen con los índices parciales de ledger; política de acceso efectiva. |
| `purchase_returns` | Columnas de cabecera, estados `draft/dispatched/cancelled`, actor/fecha de despacho, evidencia de aprobación y claves candidatas. | Lista completa de columnas y constraints; FK de sucursal/proveedor/compra/membresías con tuplas exactas; predicado RLS por sucursal de despacho; coherencia de transiciones y checks temporales. |
| `purchase_return_items` | Campos principales, cantidad y snapshot de costo, FK a devolución y detalle original de recepción, regla de cantidad positiva y límite acumulado. | Catálogo íntegro de claves candidatas/FK/índices; definición física final para coincidencia de tenant/sucursal/producto entre devolución y ledgers; RLS efectivo. |
| `inventory_movements` | Diccionario amplio de columnas, fuentes tipadas, secuencia, cantidades, unidad, idempotencia, correlación, compensación, claves candidatas y reglas append-only. | Inventario completo de todas las columnas fuente y CHECK/XOR por cada `movement_type`; todas las FK/índices y predicados parciales; resolución final de referencias a detalle de recepción/devolución; grants/RLS efectivos. |
| `product_cost_events` | Se documentan, entre otros, `unit_cost NUMERIC(20,6)`, `value_delta NUMERIC(24,6)`, `quantity_delta NUMERIC(24,9)`, fuente tipada y vínculo a movimiento; no tiene `base_unit_id`. | Cotejo columna por columna del diccionario completo; CHECK/XOR exhaustivo de todos los tipos de evento; FK/índices completos; predicados RLS; no imponer fórmula de `value_delta` aún no aprobada. |
| `products` | Producto es entidad tenant compartida; `base_unit_id` y `tracks_stock` son atributos estructurales relevantes; se especifica bloqueo de cambios con historia. | Cotejo íntegro de columnas, tipos, defaults, claves, FK, CHECK e índices; política RLS exacta para entidad T; confirmar guardas de cambio estructural y relación a las seis tablas restantes. |

La tabla resume lo identificado; no reemplaza el cotejo línea por línea ni afirma que los elementos de la columna central estén implementados.

## 4. Cierres transversales obligatorios

### 4.1 Catálogo de columnas

Para cada una de las siete tablas se debe producir un inventario único con:
- nombre y orden de columna;
- tipo PostgreSQL exacto, precisión/escala y collation si aplica;
- NULL/NOT NULL, DEFAULT y generación;
- PK y todas las claves UNIQUE candidatas, con orden de columnas;
- todas las FK con columnas hijas/padres, acciones ON UPDATE/DELETE y condición de nulabilidad;
- todos los CHECK, incluidos CHECK/XOR de fuentes tipadas;
- índices ordinarios y parciales, predicado y orden exacto;
- triggers existentes, función, eventos, timing y condición;
- clasificación T/B/H, append-only y política de borrado.

No completar campos ausentes por analogía con otras tablas ni deducir nombres de columnas desde una descripción funcional.

### 4.2 Cadenas y cardinalidades

Cotejar expresamente:
1. Una recepción confirmada y detalle aceptado con producto inventariable producen un único movimiento y un único evento de costo correlacionados.
2. El detalle no inventariable conserva snapshot, sin movimiento, evento ni proyección.
3. Una devolución despachada produce los efectos negativos definidos; borrador/cancelada no producen ledgers.
4. Las fuentes de movimiento y evento son mutuamente excluyentes conforme al tipo, incluyendo fuentes de otros dominios ya existentes.
5. La FK de `product_cost_events` a `inventory_movements` conserva comercio, sucursal y producto.
6. La unidad del evento se deriva de `products.base_unit_id`; no agregar `base_unit_id` a `product_cost_events`.
7. La igualdad decimal del costo de recepción compara NUMERIC(20,6) con NUMERIC(20,6), sin conversión float ni tolerancia.
8. No fijar una ecuación para `value_delta` ni la valuación monetaria de devolución hasta resolver sus decisiones pendientes.

### 4.3 RLS y privilegios

El manifiesto debe separar dos identidades y dos resultados:
- Runtime: lectura/escritura de acuerdo con tenant, sucursal y operación autorizada; los ledgers siguen append-only.
- Validador: SELECT tenant-wide únicamente sobre las siete tablas, sin DML, sin BYPASSRLS, sin propiedad de tablas y sin posibilidad de asumirlo desde runtime.

Para cada tabla y rol debe especificarse:
- RLS ENABLE y FORCE;
- políticas permisivas y restrictivas completas, roles destinatarios y USING/WITH CHECK;
- composición efectiva (OR entre permisivas, AND entre restrictivas);
- grants de tabla y secuencia, propiedad, membresías y atributos de rol;
- alcance tenant/sucursal efectivo;
- acceso indirecto por vistas, funciones, herencia y roles;
- ACL de la función y comportamiento real del trigger en la versión objetivo.

La descripción genérica “H + ámbito indicado” no basta para escribir o validar un predicado. No copiar una política de otra tabla sin justificar la clasificación de la entidad.

### 4.4 Fixture reproducible

Solo después del cierre anterior:
- fijar versión PostgreSQL exacta;
- crear esquema/base descartable aislado;
- reproducir definiciones completas de las siete tablas y sus dependencias mínimas reales (tenant, sucursales, unidad, membresías/productos y padres necesarios);
- usar UUID y datos determinísticos;
- cargar filas válidas para tenant A/sucursales A1-A2 y tenant B/sucursal B1;
- instalar roles, RLS, grants, función y triggers en el orden real;
- ejecutar pruebas positivas, negativas, ACL, contexto, search_path, rollback y dos sesiones;
- conservar versión, scripts, logs, SQLSTATE, catálogos inspeccionados y resultado por caso.

No usar tablas simplificadas con nombres reales si omiten columnas/constraints y luego describirlas como “tablas físicas”.

## 5. Bloqueantes que no deben ocultarse

- Los diccionarios son preliminares y distribuyen información entre varias fuentes; aún no hay un único manifiesto completo de las siete definiciones.
- La matriz RLS es una especificación, no políticas SQL desplegadas.
- La fixture sintética existente cubre dos tablas, no estas siete.
- No hay conexión PostgreSQL disponible en el entorno actual; no se ejecutaron pruebas de catálogo, ACL, trigger, concurrencia ni EXPLAIN.
- El patrón de contexto GUC solo es aceptable bajo API autenticada exclusiva y ausencia de SQL arbitrario/inyección; no resiste por sí solo un rol runtime comprometido con capacidad de ejecutar SQL arbitrario.
- La fórmula de `value_delta`, la valuación de devoluciones y los umbrales de rendimiento siguen pendientes.
- M06 continúa bloqueado. No se autoriza DDL productivo, migración ni habilitación.

## 6. Secuencia de trabajo aprobada para continuar

1. Crear un manifiesto de columnas y constraints por tabla, extrayendo solo datos expresamente documentados.
2. Registrar cada dato como **confirmado**, **incompleto**, **contradictorio** o **pendiente** y citar el documento/sección de origen.
3. Resolver discrepancias entre diccionario, matriz FK, índices y matriz RLS; no elegir silenciosamente una fuente.
4. Completar las definiciones canónicas faltantes en los diccionarios del dominio.
5. Revisar el manifiesto en conjunto y cerrar su versión.
6. Recién entonces redactar fixture SQL completa, inicialmente marcada no productiva.
7. Ejecutar en PostgreSQL descartable cuando exista entorno autorizado y conservar evidencia reproducible.

## 7. Documentos relacionados

- `PLAN_ADAPTACION_HARNESS_FISICO_RLS_RECEPCIONES_DEVOLUCIONES_2026-12-18.md`
- `ESPECIFICACION_MIGRACION_FK_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md`
- `DISENO_CONSTRAINT_TRIGGER_DIFERIBLE_CADENA_RECEPCIONES_DEVOLUCIONES_INVENTARIO_COSTOS_2026-12-18.md`
- `ALGORITMO_FUNCION_PLPGSQL_CONSTRAINT_TRIGGER_RECEPCIONES_DEVOLUCIONES_2026-12-18.md`
- `MATRIZ_POLITICAS_RLS.md`
- `INVENTARIO_FISICO_Y_PERFILES_RLS.md`

