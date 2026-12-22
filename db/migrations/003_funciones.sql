-- 003: funciones de consulta (solo leen, no modifican datos).
-- Las operaciones que escriben en varias tablas están en 005_transacciones.sql.

-- Ingredientes que consume UNA unidad de cada producto (expande los combos).
CREATE VIEW v_consumo_producto AS
SELECT id_producto, id_ingrediente, sum(cantidad) AS cantidad
FROM (
  SELECT r.id_producto, r.id_ingrediente, r.cantidad FROM receta r
  UNION ALL
  SELECT c.id_combo, r.id_ingrediente, r.cantidad * c.cantidad
  FROM componente_combo c JOIN receta r ON r.id_producto = c.id_producto_hijo
) x
GROUP BY id_producto, id_ingrediente;

-- F1 (SQL): total a cobrar de una venta según sus comandas y el precio vigente.
CREATE FUNCTION fn_total_venta(p_id_venta int) RETURNS numeric
LANGUAGE sql STABLE AS $$
  SELECT coalesce(sum(d.cantidad * p.precio_venta), 0)
  FROM comanda c
  JOIN detalle_comanda d ON d.id_comanda = c.id_comanda
  JOIN producto p ON p.id_producto = d.id_producto
  WHERE c.id_venta = p_id_venta;
$$;

-- F2 (PL/pgSQL): costo de materia prima de un producto, incluidos combos.
CREATE FUNCTION fn_costo_producto(p_id_producto int) RETURNS numeric
LANGUAGE plpgsql STABLE AS $$
DECLARE v_costo numeric;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM producto WHERE id_producto = p_id_producto) THEN
    RAISE EXCEPTION 'El producto % no existe', p_id_producto;
  END IF;
  SELECT sum(v.cantidad * i.precio_referencia) INTO v_costo
  FROM v_consumo_producto v JOIN ingrediente i USING (id_ingrediente)
  WHERE v.id_producto = p_id_producto;
  RETURN round(v_costo, 2);   -- NULL = sin receta registrada (no es costo cero)
END $$;
