-- 006: vistas. Las de análisis no exponen datos personales ni secretos.

CREATE VIEW v_analisis_ventas AS
SELECT f.id_factura, f.fecha_emision, f.metodo_pago, f.estado,
       f.id_mesa, s.nombre AS seccion, v.personas,
       p.codigo AS codigo_producto, p.nombre AS producto, c.nombre AS categoria,
       d.cantidad, d.precio_unitario, d.subtotal
FROM factura f
JOIN detalle_factura d USING (id_factura)
JOIN producto p USING (id_producto)
JOIN categoria c USING (id_categoria)
LEFT JOIN venta v ON v.id_venta = f.id_venta
LEFT JOIN mesa m ON m.id_mesa = f.id_mesa
LEFT JOIN seccion s ON s.id_seccion = m.id_seccion;

CREATE VIEW v_analisis_personal AS
SELECT id_usuario, 'EMP-' || lpad(id_usuario::text, 3, '0') AS seudonimo, rol, activo,
       fecha_registro::date AS fecha_ingreso
FROM usuario;

CREATE VIEW v_inventario_critico AS
SELECT i.codigo, i.nombre, u.abreviatura AS unidad, i.stock, i.stock_minimo,
       i.stock_maximo - i.stock AS cantidad_sugerida
FROM ingrediente i JOIN unidad_medida u USING (id_unidad)
WHERE i.activo AND i.stock <= i.stock_minimo;
