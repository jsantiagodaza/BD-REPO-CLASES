-- Comprobaciones cruzadas. Cada fila debe mostrar 0 inconsistencias.
SELECT 'subtotal factura = suma del detalle' AS prueba, count(*) AS inconsistencias FROM (
  SELECT f.id_factura FROM factura f JOIN detalle_factura d USING (id_factura)
  GROUP BY f.id_factura HAVING f.subtotal <> sum(d.subtotal)) x
UNION ALL
SELECT 'total factura = ingresos en caja', count(*) FROM (
  SELECT f.id_factura FROM factura f LEFT JOIN historial_caja h USING (id_factura)
  GROUP BY f.id_factura HAVING f.total_pagar <> coalesce(sum(h.monto),0)) x
UNION ALL
SELECT 'stock = entradas - salidas', count(*) FROM (
  SELECT i.id_ingrediente FROM ingrediente i JOIN movimiento_inventario m USING (id_ingrediente)
  GROUP BY i.id_ingrediente
  HAVING i.stock <> sum(CASE m.tipo WHEN 'ENTRADA' THEN m.cantidad WHEN 'SALIDA' THEN -m.cantidad ELSE 0 END)) x
UNION ALL
SELECT 'total compra = suma del detalle', count(*) FROM (
  SELECT c.id_compra FROM compra c JOIN detalle_compra d USING (id_compra)
  GROUP BY c.id_compra HAVING c.total <> sum(d.cantidad * d.precio_aplicado)) x
UNION ALL
SELECT 'turno cerrado = suma de ingresos', count(*) FROM (
  SELECT t.id_turno_caja FROM turno_caja t JOIN historial_caja h USING (id_turno_caja)
  WHERE t.estado = 'Cerrado' AND h.tipo_pago = 'ingreso'
  GROUP BY t.id_turno_caja HAVING t.total_generado <> sum(h.monto)) x
UNION ALL
SELECT 'mesa Ocupada <=> venta Abierta', count(*) FROM (
  SELECT m.id_mesa FROM mesa m
  LEFT JOIN venta v ON v.id_mesa = m.id_mesa AND v.estado = 'Abierta'
  WHERE (m.estado = 'Ocupada') <> (v.id_venta IS NOT NULL)) x;
