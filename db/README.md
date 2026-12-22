# Base de datos Sabor & Stock (PostgreSQL + PostgREST)

## Cómo correrla

```bash
./aplicar.sh "postgresql://postgres:clave@localhost:5432/mibase" --pruebas
```

Aplica `migrations/` en orden, luego `seed/` y, con `--pruebas`, `tests/verificaciones.sql` y `tests/pruebas_reglas.sql`.
Opciones: `--sin-semilla` (solo esquema).

| Archivo | Contenido |
|---|---|
| 001 | Esquema base (no se edita) |
| 002 | Correcciones de integridad (CHECK, UNIQUE, FK, políticas de borrado) |
| 003 | Funciones que solo **leen**: `fn_total_venta`, `fn_costo_producto`, vista `v_consumo_producto` |
| **004** | **Triggers** |
| **005** | **Transacciones** (`tx_*`) |
| 006 | Vistas de análisis |
| 007 | Roles y permisos (pensado para PostgREST) |
| 008 | Índices |

---

## Triggers (004)

Un trigger solo existe para lo que PK/FK/CHECK/UNIQUE **no pueden** expresar. Todos son `FOR EACH ROW`.
`OLD` es la fila antes del cambio, `NEW` la fila después. Un `BEFORE` puede rechazar con `RAISE EXCEPTION`
y se deshace toda la operación; un `AFTER` se usa para escribir en otra tabla.

| Trigger | Tabla / evento | Qué hace | Por qué no basta un CHECK |
|---|---|---|---|
| `trg_movimiento_actualiza_stock` | `movimiento_inventario` AFTER INSERT | ENTRADA suma y SALIDA resta el stock del ingrediente; si no alcanza, rechaza | El stock es un dato derivado de otra tabla |
| `trg_detalle_comanda_validar` | `detalle_comanda` BEFORE INSERT/UPDATE | Solo productos activos, en comandas Pendientes, de ventas Abiertas | Consulta otras tablas |
| `trg_detalle_comanda_no_borrar` | `detalle_comanda` BEFORE DELETE | No se quitan productos de una comanda que ya salió de Pendiente | Depende del estado de la comanda |
| `trg_combo_validar` | `componente_combo` BEFORE INSERT/UPDATE | El combo es de tipo `paquete` y no contiene otro paquete | Consulta `producto` |
| `trg_factura_no_borrar` | `factura` BEFORE DELETE | Una factura nunca se borra | Un CHECK no corre en DELETE |
| `trg_factura_no_alterar` | `factura` BEFORE UPDATE | Pagada → solo puede pasar a Anulada, sin tocar otro dato; Anulada no cambia más | Compara `OLD` con `NEW` |
| `trg_producto_auditar` | `producto` AFTER UPDATE | Registra cambios de `precio_venta` y `activo` en `auditoria` | Escribe en otra tabla |
| `trg_usuario_auditar` | `usuario` AFTER UPDATE | Registra cambios de `rol` y `activo` | ídem |
| `trg_factura_auditar` | `factura` AFTER UPDATE | Registra cambios de `estado` (la anulación) | ídem |

Las 4 funciones que escriben en `auditoria` o en `stock` son `SECURITY DEFINER`: corren con los permisos del dueño
porque la aplicación **no** tiene permiso sobre `auditoria` ni sobre la columna `stock`. Así nadie puede falsear
el rastro ni cambiar el stock a mano; solo se mueve con movimientos.

`fn_quien()` decide quién queda en la auditoría: el claim `sub` del JWT (PostgREST siempre conecta como
`authenticator`, que no dice nada) o, desde psql, el usuario de la sesión.

## Transacciones (005)

Una transacción es un grupo de escrituras que valen **todas o ninguna**. Cada `tx_*` es una función; cualquier error
dentro (RAISE, CHECK, FK, trigger) deshace todo lo que ella hizo.

| Función | Qué hace en un solo paso | Falla (y no queda nada) si |
|---|---|---|
| `tx_abrir_venta` | venta + mesa Ocupada + historial_mesa | la mesa no existe o está ocupada |
| `tx_preparar_comanda` | movimientos SALIDA por ingrediente (el trigger descuenta stock) + comanda "En preparación" | no está Pendiente, está vacía o falta stock de **cualquier** ingrediente |
| `tx_facturar_venta` | factura + detalle + ingresos en caja + venta Pagada + comandas cerradas + mesa Libre | venta no Abierta, turno cerrado, sin consumos, **pagos ≠ total** |
| `tx_recibir_compra` | movimientos ENTRADA (suben stock) + precio de referencia + compra RECIBIDA + egreso en caja (opcional) | compra no REGISTRADA / sin detalle, turno cerrado |
| `tx_pagar_nomina` | pago_nomina + egreso en caja | turno cerrado |
| `tx_cerrar_turno` | totales del turno a partir del historial + diferencia de arqueo | turno no abierto |

**Con PostgREST** cada llamada a `/rpc/tx_...` corre en una sola transacción (BEGIN, la función, COMMIT; si hay error,
ROLLBACK). Es la única forma de hacer una operación de varios pasos por la API, porque el cliente HTTP no puede
abrir un BEGIN y seguir con otras peticiones.
**Con psql** se llaman con `SELECT tx_facturar_venta(...)` o dentro de un `BEGIN ... COMMIT` propio
(ver `demo/demo_sustentacion.sql`, que usa `BEGIN`, `SAVEPOINT` y `ROLLBACK`).

Bloqueos: cada una bloquea primero el documento (`FOR UPDATE`) y luego los detalles en orden de id, para que dos
cajeros simultáneos no se bloqueen entre sí.

## PostgREST

`postgrest.conf` mínimo:

```
db-uri     = "postgres://authenticator:CLAVE@localhost:5432/mibase"
db-schemas = "public"
jwt-secret = "una-clave-de-al-menos-32-caracteres........"
```

- `authenticator` es el único rol que hace login; PostgREST asume `rol_app` o `rol_analista` según el claim `role` del JWT.
- JWT de ejemplo: `{"role":"rol_app","sub":"mesero-5","exp":...}`.
- Tablas y vistas salen como `/tabla`; solo las funciones con `GRANT EXECUTE` (007) salen como `/rpc/...`.
  Los triggers y `fn_quien` no son invocables desde la API.
- Ejemplo:

```bash
curl -X POST http://localhost:3000/rpc/tx_facturar_venta \
  -H "Authorization: Bearer $JWT" -H "Content-Type: application/json" \
  -d '{"p_id_venta":1,"p_id_usuario":8,"p_id_turno":3,"p_efectivo":5000,"p_tarjeta":11000}'
```

- `tests/simulacion_postgrest.sql` reproduce petición por petición lo que hace PostgREST
  (`SET LOCAL ROLE` + `request.jwt.claims` + una transacción por llamada) y no deja cambios.
- Cambia la clave de `authenticator` en `007_seguridad.sql` antes de producción.

## Qué cambió respecto a la versión anterior

- Los triggers genéricos con `TG_ARGV` y `to_jsonb` se reemplazaron por funciones explícitas con `IF`.
- Las transacciones salieron de `003_funciones.sql`, se renombraron `fn_*` → `tx_*` y quedaron en su propio archivo.
- Nuevo trigger de stock: antes cada función actualizaba el stock a mano; ahora solo inserta el movimiento.
- Nuevas transacciones `tx_abrir_venta` (la mesa se ocupaba a mano) y `tx_pagar_nomina` (la semilla hacía dos INSERT sueltos).
- Nuevo trigger `trg_detalle_comanda_no_borrar` (antes se podían quitar productos ya descontados del inventario).
- `movimiento_inventario.tipo` ya no admite `AJUSTE` (no tenía signo); un ajuste es ENTRADA o SALIDA con motivo.
- Seguridad: `rol_app`/`rol_analista` sin login, rol `authenticator`, `GRANT EXECUTE` solo a las funciones públicas,
  la app ya no puede escribir `ingrediente.stock`.
- Se quitó `num_nonzero_pagos` (función auxiliar que PostgREST habría expuesto como `/rpc`).
- Los datos generados por la semilla son idénticos a los de la versión anterior (mismas facturas, totales y stock).

## Pendiente (no incluido)

- Anular una factura solo cambia su estado; no hay una `tx_anular_factura` que revierta caja ni libere nada.
  `tx_cerrar_turno` ya ignora las facturas anuladas al calcular el arqueo de turnos abiertos.
