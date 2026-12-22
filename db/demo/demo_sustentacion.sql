-- 1. Funciones: total de una venta abierta y costo de un combo
SELECT
  fn_total_venta((SELECT id_venta FROM venta WHERE observacion = 'DEMO-A')) AS total_mesa_3,
  fn_costo_producto(14) AS costo_combo_pollo;

-- 2. Transacción todo-o-nada (005_transacciones.sql, T2): no queda cerveza, así que tx_preparar_comanda
--    falla y NO descuenta ni siquiera los ingredientes que sí alcanzaban. Error esperado.
BEGIN;
UPDATE ingrediente SET stock = 0 WHERE codigo = 'ING-019';
SELECT codigo, stock AS antes FROM ingrediente WHERE codigo IN ('ING-002','ING-010') ORDER BY 1;
SAVEPOINT antes;
SELECT tx_preparar_comanda((
  SELECT c.id_comanda FROM comanda c
  JOIN venta v ON v.id_venta = c.id_venta
  WHERE v.observacion = 'DEMO-B' LIMIT 1
));
-- Si da error aquí, ejecuta primero ROLLBACK TO antes; y luego continúa:
ROLLBACK TO antes;
SELECT codigo, stock AS despues FROM ingrediente WHERE codigo IN ('ING-002','ING-010') ORDER BY 1;
SELECT estado FROM comanda WHERE id_comanda = (
  SELECT c.id_comanda FROM comanda c
  JOIN venta v ON v.id_venta = c.id_venta
  WHERE v.observacion = 'DEMO-B' LIMIT 1
);
ROLLBACK;

-- 3. La misma comanda con stock suficiente. La función solo inserta movimientos SALIDA;
--    el trigger trg_movimiento_actualiza_stock es quien descuenta el stock.
SELECT tx_preparar_comanda((
  SELECT c.id_comanda FROM comanda c
  JOIN venta v ON v.id_venta = c.id_venta
  WHERE v.observacion = 'DEMO-B' LIMIT 1
));

SELECT i.nombre, m.cantidad, m.motivo
FROM movimiento_inventario m
JOIN ingrediente i USING (id_ingrediente)
WHERE m.motivo = 'Comanda #' || (
  SELECT c.id_comanda FROM comanda c
  JOIN venta v ON v.id_venta = c.id_venta
  WHERE v.observacion = 'DEMO-B' LIMIT 1
)
ORDER BY i.nombre;

-- 3b. Trigger de stock a la vista: un movimiento ENTRADA sube el stock; no se toca la tabla ingrediente.
SELECT stock AS antes FROM ingrediente WHERE codigo = 'ING-010';
INSERT INTO movimiento_inventario (id_ingrediente, tipo, cantidad, motivo)
SELECT id_ingrediente, 'ENTRADA', 500, 'Demo trigger' FROM ingrediente WHERE codigo = 'ING-010';
SELECT stock AS despues FROM ingrediente WHERE codigo = 'ING-010';

-- 4. Transacción T3: cobro con pago incompleto (ejecuta solo esta línea para ver el error esperado)
SELECT tx_facturar_venta(
  (SELECT id_venta FROM venta WHERE observacion = 'DEMO-A'),
  8,
  (SELECT id_turno_caja FROM turno_caja WHERE estado = 'Abierto' LIMIT 1),
  p_efectivo => 1000
);

-- Verificar que nada quedó a medias:
SELECT estado, (SELECT count(*) FROM factura f WHERE f.id_venta = v.id_venta) AS facturas
FROM venta v WHERE observacion = 'DEMO-A';

-- 5. Transacción T3: cobro correcto, pago mixto (factura + detalle + caja + venta + mesa en un solo paso)
SELECT tx_facturar_venta(
  (SELECT id_venta FROM venta WHERE observacion = 'DEMO-A'),
  8,
  (SELECT id_turno_caja FROM turno_caja WHERE estado = 'Abierto' LIMIT 1),
  p_efectivo => 40000,
  p_tarjeta => fn_total_venta((SELECT id_venta FROM venta WHERE observacion = 'DEMO-A')) - 40000
) AS id_factura_generada;

SELECT id_factura, total_pagar, metodo_pago, estado
FROM factura
WHERE id_venta = (SELECT id_venta FROM venta WHERE observacion = 'DEMO-A');

SELECT metodo_pago, tipo_pago, monto
FROM historial_caja
WHERE id_factura = (SELECT id_factura FROM factura WHERE id_venta = (SELECT id_venta FROM venta WHERE observacion = 'DEMO-A'));

SELECT numero, estado FROM mesa WHERE numero = 3;

-- 6. Triggers de protección (trg_factura_no_alterar / trg_factura_no_borrar) (ejecuta una por una para ver los errores esperados)
UPDATE factura SET total_pagar = 1, subtotal = 1
WHERE id_venta = (SELECT id_venta FROM venta WHERE observacion = 'DEMO-A');

DELETE FROM factura
WHERE id_venta = (SELECT id_venta FROM venta WHERE observacion = 'DEMO-A');

-- 7. Trigger de auditoría (el usuario sale del JWT en PostgREST; desde psql, el usuario de la sesión)
UPDATE producto SET precio_venta = 5000 WHERE codigo = 'P-008';
SELECT tabla, campo, valor_anterior, valor_nuevo, usuario FROM auditoria ORDER BY id_auditoria DESC LIMIT 1;

-- 8. Seguridad: el analista no ve datos personales
SET ROLE rol_analista;
SELECT * FROM usuario LIMIT 1; -- Error esperado
SELECT seudonimo, rol FROM v_analisis_personal LIMIT 3;
RESET ROLE;