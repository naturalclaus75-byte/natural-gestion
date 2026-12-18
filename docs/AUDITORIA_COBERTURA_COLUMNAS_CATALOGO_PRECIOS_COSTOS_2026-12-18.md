# Auditoría de cobertura de columnas — catálogo, unidades, precios y costos

**Fecha:** 18 de diciembre de 2026  
**Lote:** catálogo, unidades, presentaciones, precios y costos.  
**Estado:** cotejo documental de 20 entidades contra matriz maestra e inventario RLS; no es DDL ejecutable ni prueba PostgreSQL.

## 1. Alcance y resultado de cobertura

Se cotejaron:
- `DICCIONARIO_FISICO_CATALOGO_PRECIOS_COSTOS.md`
- `MATRIZ_ENTIDADES_POSTGRESQL.md`
- `MATRIZ_RELACIONES_CLAVES_FORANEAS_RESTRICCIONES.md`
- `INVENTARIO_FISICO_Y_PERFILES_RLS.md`
- `COTEJO_FISICO_CAMPOS_APROBACION_POR_DOMINIO.md`

Las 20 entidades del dominio aparecen en los tres inventarios: matriz maestra, inventario RLS y diccionario físico. Esto acredita cobertura nominal de entidades, no que cada FK/índice/constraint esté implementado ni que todas las columnas estén listas para DDL.

**Cobertura nominal: 20/20 en matriz maestra, 20/20 en inventario RLS y 20/20 en diccionario.**

## 2. Hallazgos y correcciones aplicadas

### CAT-COL-01 — Índice único incorrecto para categorías raíz
- **Fuente:** diccionario físico §2.
- **Hallazgo:** la definición previa decía que el índice único de categorías raíz incluía `parent_id` aunque este es NULL. En PostgreSQL, un índice UNIQUE ordinario permite varias filas con NULL en esa columna, por lo que no impedía nombres raíz duplicados.
- **Corrección:** se definieron dos claves parciales distintas:
  - raíz: `(business_id,name_normalized)` con `parent_id IS NULL AND deleted_at IS NULL`;
  - hija: `(business_id,parent_id,name_normalized)` con `parent_id IS NOT NULL AND deleted_at IS NULL`.

### CAT-COL-02 — FK ausente para el último evento de costo
- **Fuente:** diccionario físico §16 y §17.
- **Hallazgo:** `product_branch_cost_state.last_cost_event_id` identificaba el último evento, pero la lista de FK de la proyección solo mencionaba sucursal y producto.
- **Corrección:** se agregó la FK compuesta `(business_id,branch_id,product_id,last_cost_event_id)` a `product_cost_events(business_id,branch_id,product_id,id)`, usando la clave candidata ya documentada para eventos de costo.

### CAT-COL-03 — Conversión de unidades sin mecanismo temporal concreto
- **Fuente:** diccionario físico §5 y matriz relacional §3.2.
- **Hallazgo:** se prohibían solapamientos de vigencia, pero no se indicaba el mecanismo concreto para impedirlos.
- **Corrección:** se especificó exclusión temporal por comercio, unidad origen, unidad destino y rango semiabierto, o serialización equivalente. La consistencia inversa y detección de ciclos requiere validación transaccional bajo bloqueo.

### CAT-COL-04 — Versiones de listas: vigencia sin constraint preciso
- **Fuente:** diccionario físico §10 y matriz relacional §3.2.
- **Hallazgo:** se exigían versiones publicadas sin solapamiento, pero la secuencia única no garantizaba por sí sola la exclusión temporal.
- **Corrección:** se documentó EXCLUDE por comercio/lista/rango publicado o serialización equivalente. El plan de migraciones deberá resolver la extensión `btree_gist` si se utiliza GiST con igualdad de UUID.

### CAT-COL-05 — Moneda en precios e historial
- **Fuente:** diccionario físico §§11–13 y matriz maestra, moneda funcional.
- **Hallazgo:** se indicaba coincidencia con moneda funcional, pero no quedaba expresada la referencia al catálogo global ni la forma de validar la igualdad entre tablas.
- **Corrección:** se documentó FK de `currency_code` a `currency_definitions(code)` y validación transaccional contra `business_settings.functional_currency_code` al publicar. El catálogo global debe exponer UNIQUE por código.

### CAT-COL-06 — Imagen de producto sin FK tenant-safe
- **Fuente:** diccionario físico §6 y matriz relacional §3.10.
- **Hallazgo:** `products.image_file_id` era UUID sin FK compuesta explícita a archivo del mismo comercio.
- **Tratamiento:** se dejó expresado el requisito `(business_id,image_file_id)` → `stored_files(business_id,id)`, condicionado al cierre de la clave candidata tenant-safe y el propietario tipado en el diccionario de archivos. No se inventa una FK que hoy no está respaldada por el esquema documental de archivos.

## 3. Cobertura por entidad

| Entidad | Columnas y tipos | Claves/FK/índices | RLS/mutabilidad | Resultado |
|---|---|---|---|---|
| `categories` | Columnas y tipos declarados | PK/tenant FK; índice raíz corregido; ciclos requieren servicio | T, baja lógica | Parcial: probar ciclos y nombres normalizados |
| `unit_definitions` | Columnas y tipos declarados | PK y UNIQUE code | G, escritura plataforma | Parcial: cerrar catálogo inicial y unicidad de code en matriz global |
| `units_of_measure` | Columnas y tipos declarados | FK global opcional; UNIQUE tenant/code | T | Parcial: compatibilidad derivada de definición global requiere validación |
| `unit_conversions` | Columnas y tipos declarados | FK tenant a ambas unidades; exclusión temporal especificada | T | Parcial: extensión/serialización, inversas y ciclos |
| `products` | Columnas y tipos declarados | SKU/barcode parciales; FK categoría/unidad; imagen pendiente | T | Parcial: FK archivo y consistencia original/normalizado |
| `product_branch_settings` | Columnas y tipos declarados | PK compuesta sucursal/producto; FK tenant/sucursal/actor | B | Parcial: validar mínimos y sucursal en RLS/API |
| `product_presentations` | Columnas y tipos declarados | UNIQUE tenant/product/code; clave candidata para precios | T | Parcial: dimensión/factor y una presentación default mediante índice parcial |
| `price_lists` | Columnas y tipos declarados | UNIQUE tenant/id y code; default parcial | T | Parcial: política de selección de múltiples listas |
| `price_list_versions` | Columnas y tipos declarados | UNIQUE lista/versión; exclusión temporal requerida | H/T | Parcial: cierre de vigencias, aprobación si aplica y publicación serializada |
| `product_prices` | Columnas y tipos declarados | FK versión/producto/presentación; índices parciales para presentación NULL/no NULL | T | Parcial: FK de moneda y validación moneda funcional |
| `branch_product_prices` | Columnas y tipos declarados | FK sucursal/versión/producto/presentación; índices parciales | B | Parcial: FK moneda y unicidad exacta por sucursal/versión/presentación |
| `price_history` | Campos comunes definidos | FK tenant y moneda global requerida | H/T append-only | Parcial: idempotencia/clave de evento y pruebas |
| `branch_price_history` | Campos comunes + branch_id | FK tenant/sucursal y moneda global requerida | H/B append-only | Parcial: idempotencia/clave de evento y pruebas |
| `costing_policies` | Columnas y tipos declarados | UNIQUE tenant/id; política vigente parcial | T | Parcial: exclusión temporal y transición |
| `costing_policy_history` | Campos declarados | FK políticas y actores; unicidad por nueva política | H/T append-only | Parcial: catálogo cerrado de transition_strategy |
| `product_branch_cost_state` | Columnas y tipos declarados; PK compuesta | FK sucursal/producto y nueva FK al último evento | B, proyección mutable | Parcial: reconstrucción/conciliación y concurrencia |
| `product_cost_events` | Campos declarados, fuentes tipadas, secuencia e idempotencia | Clave candidata tenant/sucursal/producto/id; FK a movimiento y fuentes | H/B append-only | Parcial: cerrar constraints por cada event_type y moneda snapshot |
| `negative_stock_cost_layers` | Campos declarados | FK a evento/capa; referencia movimiento requiere clave candidata exacta | H/B inmutable | Parcial: FK compuesta movimiento y pruebas FIFO |
| `negative_stock_cost_regularizations` | Campos declarados | Fuente tipada, idempotencia y FK de recepción | H/B append-only | Parcial: suma agregada y consistencia de moneda |
| `negative_stock_cost_regularization_items` | Campos declarados | FK regularización/capa; UNIQUE regularización/capa | H/B append-only | Parcial: sumas y límites bajo locks |

## 4. Brechas que permanecen abiertas

1. **Archivos:** cerrar diccionario físico de `stored_files`, UNIQUE `(business_id,id)`, metadatos del propietario y FK de `products.image_file_id`.
2. **Moneda global:** definir físicamente `currency_definitions` y su UNIQUE por código. Los precios e historiales ya declaran el vínculo requerido; eventos/capas de costo aún necesitan decidir cómo conservar moneda snapshot ante un eventual cambio de moneda funcional.
3. **Configuración monetaria:** completar `business_settings.functional_currency_code` y la validación transaccional al publicar listas.
4. **Presentaciones y unidades:** fijar catálogo inicial, precisión por dimensión y tolerancias de conversión.
5. **Varias listas:** definir política de selección si el comercio mantiene más de una lista comercial.
6. **Precio sugerido/recargo:** fórmula, porcentajes, ámbito, redondeo y separación de precio sugerido/manual/publicado siguen pendientes de especificación funcional. No se asumió una fórmula.
7. **Costeo:** transición determinista entre último costo y promedio ponderado con stock negativo, y tratamiento contable de regularizaciones.
8. **Restricciones agregadas:** sumas de componentes/capas, no solapamiento, unicidad parcial y coherencia entre movimientos/eventos requieren triggers diferibles o servicios transaccionales y pruebas.
9. **Índices:** contrastar índices declarados con consultas reales y EXPLAIN.
10. **RLS SQL:** el inventario asigna perfiles G/T/B/H, pero faltan políticas SQL, grants y pruebas con rol runtime.

## 5. Próximas acciones del lote

- Completar diccionario físico de moneda y configuración del comercio, y el diccionario de archivos.
- Cerrar la fórmula comercial de precio sugerido/recargos y política de selección de listas usando decisiones comerciales existentes; no reabrir decisiones ya acordadas.
- Cerrar constraints de temporalidad, moneda y fuentes tipadas de costos.
- Completar cotejo de columnas y claves con los dominios de inventario, compras y ventas.
- Pasar perfiles RLS a políticas SQL solo después de cerrar las relaciones y claves.

## 6. Límites

La cobertura nominal es 20/20, pero no equivale a cierre completo de cada campo, FK, índice, invariante ni prueba. Los documentos son especificaciones. No se generó SQL, no se crearon tablas y no se implementó backend.
