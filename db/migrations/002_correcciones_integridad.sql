-- 002: correcciones de integridad y normalización sobre el esquema base.

-- 1. Dos tablas representaban lo mismo (componentes de un combo). Queda componente_combo.
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM producto_componente WHERE cantidad <> trunc(cantidad)) THEN
    RAISE EXCEPTION 'producto_componente tiene cantidades fraccionarias: revisar antes de migrar';
  END IF;
END $$;
INSERT INTO componente_combo (id_combo, id_producto_hijo, cantidad)
SELECT id_combo, id_producto_hijo, sum(cantidad)::int
FROM producto_componente GROUP BY id_combo, id_producto_hijo
ON CONFLICT DO NOTHING;
DROP TABLE producto_componente;
ALTER TABLE componente_combo ADD CONSTRAINT componente_combo_no_reflexivo CHECK (id_combo <> id_producto_hijo);

-- 2. proveedor.categoria_suministro repetía en texto libre a id_categoria_ingrediente.
INSERT INTO categoria_ingrediente (nombre)
SELECT DISTINCT categoria_suministro FROM proveedor
WHERE categoria_suministro IS NOT NULL AND id_categoria_ingrediente IS NULL
ON CONFLICT (nombre) DO NOTHING;
UPDATE proveedor p SET id_categoria_ingrediente = c.id_categoria_ingrediente
FROM categoria_ingrediente c
WHERE p.id_categoria_ingrediente IS NULL AND c.nombre = p.categoria_suministro;
ALTER TABLE proveedor DROP COLUMN categoria_suministro;

-- 3. 'Libre' y 'Disponible' eran sinónimos.
UPDATE mesa SET estado = 'Libre' WHERE estado = 'Disponible';
UPDATE historial_mesa SET estado = 'Libre' WHERE estado = 'Disponible';
ALTER TABLE mesa DROP CONSTRAINT mesa_estado_check,
  ADD CONSTRAINT mesa_estado_check CHECK (estado IN ('Libre','Ocupada','Reservada','Pagando'));
ALTER TABLE historial_mesa DROP CONSTRAINT historial_mesa_estado_check,
  ADD CONSTRAINT historial_mesa_estado_check CHECK (estado IN ('Libre','Ocupada','Reservada','Pagando'));

-- 4. Valores derivados: o los calcula el motor, o los valida.
ALTER TABLE detalle_factura DROP COLUMN subtotal;
ALTER TABLE detalle_factura ADD COLUMN subtotal numeric GENERATED ALWAYS AS (cantidad * precio_unitario) STORED;
ALTER TABLE factura
  ADD CONSTRAINT factura_total_check CHECK (total_pagar = subtotal - descuento + propina),
  ADD CONSTRAINT factura_pagos_check CHECK (estado <> 'Pagada' OR monto_efectivo + monto_tarjeta + monto_transferencia = total_pagar);
ALTER TABLE turno_caja
  ADD CONSTRAINT turno_total_check CHECK (total_generado = ventas_efectivo + ventas_tarjeta + ventas_transferencia),
  ADD CONSTRAINT turno_cierre_check CHECK ((estado = 'Abierto' AND fecha_cierre IS NULL)
    OR (estado = 'Cerrado' AND fecha_cierre IS NOT NULL AND monto_final IS NOT NULL AND id_usuario_cierre IS NOT NULL));
ALTER TABLE pago_nomina ADD CONSTRAINT nomina_total_check CHECK (monto_total = monto_base + bono);
ALTER TABLE venta ADD CONSTRAINT venta_fechas_check CHECK (fecha_cierre IS NULL OR fecha_cierre >= fecha_apertura);
ALTER TABLE ingrediente ADD CONSTRAINT ingrediente_rango_check CHECK (stock_maximo >= stock_minimo);
ALTER TABLE reporte ADD CONSTRAINT reporte_fechas_check CHECK (fecha_fin >= fecha_inicio);

-- 4b. 'AJUSTE' no tenía signo (¿suma o resta?), así que el stock no se podía recalcular
--     a partir de los movimientos. Un ajuste es una ENTRADA o una SALIDA con motivo 'Ajuste ...'.
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM movimiento_inventario WHERE tipo = 'AJUSTE') THEN
    RAISE EXCEPTION 'Hay movimientos AJUSTE: conviértalos a ENTRADA/SALIDA antes de migrar';
  END IF;
END $$;
ALTER TABLE movimiento_inventario DROP CONSTRAINT movimiento_inventario_tipo_check,
  ADD CONSTRAINT movimiento_inventario_tipo_check CHECK (tipo IN ('ENTRADA','SALIDA'));

-- 5. factura.id_mesa e historial_mesa.id_mesa dependen también de id_venta:
--    se conservan como dato histórico, pero ya no pueden contradecir a la venta.
ALTER TABLE venta ADD CONSTRAINT venta_id_mesa_unq UNIQUE (id_venta, id_mesa);
ALTER TABLE factura ADD CONSTRAINT factura_venta_mesa_fkey
  FOREIGN KEY (id_venta, id_mesa) REFERENCES venta (id_venta, id_mesa) ON UPDATE CASCADE;
ALTER TABLE historial_mesa ADD CONSTRAINT historial_venta_mesa_fkey
  FOREIGN KEY (id_venta, id_mesa) REFERENCES venta (id_venta, id_mesa) ON UPDATE CASCADE;

-- 6. Reglas de unicidad del negocio.
CREATE UNIQUE INDEX venta_una_abierta_por_mesa ON venta (id_mesa) WHERE estado = 'Abierta';
CREATE UNIQUE INDEX turno_uno_abierto_por_caja ON turno_caja (id_caja) WHERE estado = 'Abierto';
CREATE UNIQUE INDEX factura_una_vigente_por_venta ON factura (id_venta) WHERE estado <> 'Anulada';

-- 7. Políticas de borrado explícitas. Por defecto RESTRICT;
--    CASCADE para entidades débiles; SET NULL para asignaciones opcionales.
DO $$
DECLARE r record; politica text; def text;
BEGIN
  FOR r IN
    SELECT c.conname, c.conrelid::regclass AS tabla, pg_get_constraintdef(c.oid) AS def
    FROM pg_constraint c
    WHERE c.contype = 'f' AND c.connamespace = 'public'::regnamespace
      AND c.conname NOT IN ('factura_venta_mesa_fkey','historial_venta_mesa_fkey')
  LOOP
    politica := CASE
      WHEN r.conname IN ('receta_id_producto_fkey','componente_combo_id_combo_fkey',
        'detalle_compra_id_compra_fkey','detalle_comanda_id_comanda_fkey',
        'detalle_factura_id_factura_fkey','ai_mensaje_id_conversacion_fkey',
        'ruta_impresion_id_categoria_fkey') THEN 'CASCADE'
      WHEN r.conname IN ('mesa_id_usuario_fkey','ruta_impresion_id_impresora_fkey',
        'usuario_auth_id_fkey') THEN 'SET NULL'
      ELSE 'RESTRICT' END;
    def := r.def || ' ON DELETE ' || politica;
    EXECUTE format('ALTER TABLE %s DROP CONSTRAINT %I, ADD CONSTRAINT %I %s', r.tabla, r.conname, r.conname, def);
  END LOOP;
END $$;
