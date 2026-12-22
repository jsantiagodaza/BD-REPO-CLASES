-- Banco de consultas de negocio. Periodo de datos: 2026-06-01 a 2026-11-30.

-- C1. ¿Qué productos generan más ingreso y margen en noviembre? (reunión de 4 tablas)
SELECT p.nombre, c.nombre AS categoria, sum(d.cantidad) AS unidades, sum(d.subtotal) AS ingreso,
       round(sum(d.subtotal) - sum(d.cantidad) * fn_costo_producto(p.id_producto)) AS margen_estimado
FROM factura f
JOIN detalle_factura d USING (id_factura)
JOIN producto p USING (id_producto)
JOIN categoria c USING (id_categoria)
WHERE f.estado = 'Pagada' AND f.fecha_emision >= '2026-11-01' AND f.fecha_emision < '2026-12-01'
GROUP BY p.id_producto, p.nombre, c.nombre
ORDER BY margen_estimado DESC LIMIT 10;

-- C2. ¿Cuánto vende cada mesero en cada sección? (reunión de 4 tablas)
SELECT u.nombre AS mesero, s.nombre AS seccion, count(*) AS ventas, sum(f.subtotal) AS total_vendido
FROM venta v
JOIN usuario u USING (id_usuario)
JOIN mesa m USING (id_mesa)
JOIN seccion s USING (id_seccion)
JOIN factura f ON f.id_venta = v.id_venta AND f.estado = 'Pagada'
GROUP BY u.id_usuario, u.nombre, s.nombre
ORDER BY mesero, total_vendido DESC;

-- C3. ¿Qué productos activos nunca se han vendido? (los que no tienen)
SELECT p.codigo, p.nombre, p.precio_venta
FROM producto p
LEFT JOIN detalle_factura d USING (id_producto)
WHERE p.activo AND d.id_detalle_factura IS NULL
ORDER BY p.codigo;

-- C4. ¿A qué proveedores no se les ha comprado nada? (los que no tienen)
SELECT pr.nombre, pr.telefono
FROM proveedor pr
LEFT JOIN compra c ON c.id_proveedor = pr.id_proveedor AND c.estado = 'RECIBIDA'
WHERE pr.activo AND c.id_compra IS NULL;

-- C5. ¿Qué días de la semana facturan en promedio más de 2 millones? (GROUP BY / HAVING)
WITH diario AS (
  SELECT fecha_emision::date AS dia, sum(total_pagar) AS total
  FROM factura WHERE estado = 'Pagada' GROUP BY 1
)
SELECT extract(isodow FROM dia) AS dia_semana, count(*) AS dias, round(avg(total)) AS promedio
FROM diario GROUP BY 1 HAVING avg(total) > 2000000 ORDER BY 1;

-- C6. ¿Cómo evoluciona la venta mensual frente a las compras? (CTE; se agrega ANTES de reunir)
WITH v AS (
  SELECT date_trunc('month', fecha_emision)::date AS mes, sum(subtotal - descuento) AS ventas
  FROM factura WHERE estado = 'Pagada' GROUP BY 1
), c AS (
  SELECT date_trunc('month', fecha)::date AS mes, sum(total) AS compras
  FROM compra WHERE estado = 'RECIBIDA' GROUP BY 1
)
SELECT to_char(v.mes,'YYYY-MM') AS mes, v.ventas, round(coalesce(c.compras,0)) AS compras,
       round(100 * coalesce(c.compras,0) / v.ventas, 1) AS pct_compras
FROM v LEFT JOIN c USING (mes) ORDER BY 1;

-- C7. ¿Qué ingredientes hay que pedir hoy y a quién? (vista creada y consultada)
SELECT ic.codigo, ic.nombre, ic.stock, ic.stock_minimo, ic.cantidad_sugerida, ic.unidad, pr.nombre AS proveedor
FROM v_inventario_critico ic
JOIN ingrediente i USING (codigo)
LEFT JOIN proveedor pr ON pr.id_categoria_ingrediente = i.id_categoria_ingrediente AND pr.activo
ORDER BY ic.codigo;

-- C8. ¿Qué productos venden por encima del promedio de su categoría? (CTE + subconsulta)
WITH vp AS (
  SELECT p.id_producto, p.nombre, p.id_categoria, sum(d.cantidad) AS unidades
  FROM producto p JOIN detalle_factura d USING (id_producto)
  GROUP BY p.id_producto
)
SELECT c.nombre AS categoria, a.nombre AS producto, a.unidades
FROM vp a JOIN categoria c USING (id_categoria)
WHERE a.unidades > (SELECT avg(b.unidades) FROM vp b WHERE b.id_categoria = a.id_categoria)
ORDER BY 1, 3 DESC;

-- C9. ¿Qué turnos cerraron con descuadre de caja?
SELECT t.id_turno_caja, t.fecha_apertura::date AS dia, u.nombre AS cerro, t.diferencia
FROM turno_caja t JOIN usuario u ON u.id_usuario = t.id_usuario_cierre
WHERE t.estado = 'Cerrado' AND t.diferencia <> 0
ORDER BY dia DESC LIMIT 10;

-- C10. ¿En qué franja horaria se concentra la venta?
SELECT extract(hour FROM fecha_emision) AS hora, count(*) AS facturas, sum(total_pagar) AS total
FROM factura WHERE estado = 'Pagada' GROUP BY 1 ORDER BY 1;