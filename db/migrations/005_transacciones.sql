-- 005: TRANSACCIONES de negocio. Todas se llaman tx_*.
--
-- Una transacción = varias escrituras que valen todas o ninguna. Cada tx_* es una función:
-- el cuerpo de una función corre DENTRO de la transacción de quien la llama, y cualquier
-- RAISE EXCEPTION (o violación de CHECK/FK/UNIQUE/trigger) deshace todo lo que la función hizo.
--
--   * Con PostgREST:  POST /rpc/tx_facturar_venta  -> PostgREST abre BEGIN, ejecuta la función
--                     y hace COMMIT; si hay error hace ROLLBACK y responde el error.
--                     (Es la única forma de hacer una transacción de varios pasos por la API.)
--   * Con psql:       SELECT tx_facturar_venta(...);   o dentro de un BEGIN ... COMMIT propio.
--
-- Orden de bloqueo: siempre se bloquea primero el documento (comanda/venta/compra/turno) y luego
-- los detalles en orden de id, para que dos cajeros simultáneos no se bloqueen entre sí.
--
-- Resumen:
--   tx_abrir_venta       mesa -> Ocupada + venta + historial_mesa
--   tx_preparar_comanda  movimientos SALIDA (el trigger A1 descuenta stock) + comanda -> En preparación
--   tx_facturar_venta    factura + detalle + historial_caja + venta Pagada + comandas + mesa Libre
--   tx_recibir_compra    movimientos ENTRADA (trigger A1 suma stock) + precio de referencia + compra + egreso
--   tx_pagar_nomina      pago_nomina + egreso en historial_caja
--   tx_cerrar_turno      arqueo: totales del turno a partir de historial_caja


-- T1. Abrir una venta en una mesa.
-- Falla si: la mesa no existe, o ya está Ocupada/Pagando (el índice único también lo impide).
CREATE FUNCTION tx_abrir_venta(
  p_id_mesa int, p_id_usuario int, p_personas int DEFAULT 2,
  p_cliente text DEFAULT 'Cliente General', p_observacion text DEFAULT NULL,
  p_fecha timestamp DEFAULT localtimestamp
) RETURNS int
LANGUAGE plpgsql AS $$
DECLARE v_estado text; v_id int;
BEGIN
  SELECT estado INTO v_estado FROM mesa WHERE id_mesa = p_id_mesa FOR UPDATE;
  IF v_estado IS NULL THEN RAISE EXCEPTION 'La mesa % no existe', p_id_mesa; END IF;
  IF v_estado IN ('Ocupada', 'Pagando') THEN
    RAISE EXCEPTION 'La mesa % está %', p_id_mesa, v_estado;
  END IF;

  INSERT INTO venta (id_mesa, cliente, personas, id_usuario, fecha_apertura, observacion)
  VALUES (p_id_mesa, p_cliente, p_personas, p_id_usuario, p_fecha, p_observacion)
  RETURNING id_venta INTO v_id;

  UPDATE mesa SET estado = 'Ocupada', id_usuario = p_id_usuario WHERE id_mesa = p_id_mesa;
  INSERT INTO historial_mesa (id_mesa, id_venta, id_usuario, estado, motivo, fecha_accion)
  VALUES (p_id_mesa, v_id, p_id_usuario, 'Ocupada', 'Venta abierta', p_fecha);
  RETURN v_id;
END $$;


-- T2. Enviar una comanda a cocina descontando el inventario.
-- Inserta un movimiento SALIDA por ingrediente; el trigger A1 (004) resta el stock y rechaza
-- si no alcanza. Falla si: la comanda no existe / no está Pendiente / está vacía / falta stock
-- de CUALQUIER ingrediente (entonces no se descuenta ninguno).
CREATE FUNCTION tx_preparar_comanda(p_id_comanda int) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE v_estado text;
BEGIN
  SELECT estado INTO v_estado FROM comanda WHERE id_comanda = p_id_comanda FOR UPDATE;
  IF v_estado IS NULL THEN RAISE EXCEPTION 'La comanda % no existe', p_id_comanda; END IF;
  IF v_estado <> 'Pendiente' THEN
    RAISE EXCEPTION 'La comanda % está en estado %, solo se prepara una Pendiente', p_id_comanda, v_estado;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM detalle_comanda WHERE id_comanda = p_id_comanda) THEN
    RAISE EXCEPTION 'La comanda % no tiene productos', p_id_comanda;
  END IF;

  INSERT INTO movimiento_inventario (id_ingrediente, tipo, cantidad, motivo)
  SELECT v.id_ingrediente, 'SALIDA', sum(v.cantidad * d.cantidad), 'Comanda #' || p_id_comanda
  FROM detalle_comanda d JOIN v_consumo_producto v USING (id_producto)
  WHERE d.id_comanda = p_id_comanda
  GROUP BY v.id_ingrediente
  ORDER BY v.id_ingrediente;            -- orden fijo: evita interbloqueos

  UPDATE comanda SET estado = 'En preparación' WHERE id_comanda = p_id_comanda;
END $$;


-- T3. Cobrar una venta. Devuelve el id de la factura.
-- Falla si: la venta no existe o no está Abierta, el turno no está abierto, no hay consumos, o los
-- pagos no suman el total (factura_pagos_check). Si falla, no queda factura a medias.
CREATE FUNCTION tx_facturar_venta(
  p_id_venta int, p_id_usuario int, p_id_turno int,
  p_efectivo numeric DEFAULT 0, p_tarjeta numeric DEFAULT 0, p_transferencia numeric DEFAULT 0,
  p_descuento numeric DEFAULT 0, p_propina numeric DEFAULT 0,
  p_fecha timestamp DEFAULT localtimestamp
) RETURNS int
LANGUAGE plpgsql AS $$
DECLARE
  v_venta venta%ROWTYPE; v_subtotal numeric; v_total numeric; v_id int; v_metodo text;
BEGIN
  SELECT * INTO v_venta FROM venta WHERE id_venta = p_id_venta FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'La venta % no existe', p_id_venta; END IF;
  IF v_venta.estado <> 'Abierta' THEN
    RAISE EXCEPTION 'La venta % está %, no se puede facturar', p_id_venta, v_venta.estado;
  END IF;
  PERFORM 1 FROM turno_caja WHERE id_turno_caja = p_id_turno AND estado = 'Abierto' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'El turno de caja % no está abierto', p_id_turno; END IF;

  v_subtotal := fn_total_venta(p_id_venta);
  IF v_subtotal = 0 THEN RAISE EXCEPTION 'La venta % no tiene consumos', p_id_venta; END IF;
  v_total := v_subtotal - p_descuento + p_propina;
  v_metodo := CASE
    WHEN (p_efectivo > 0)::int + (p_tarjeta > 0)::int + (p_transferencia > 0)::int > 1 THEN 'mixto'
    WHEN p_tarjeta > 0 THEN 'tarjeta'
    WHEN p_transferencia > 0 THEN 'transferencia'
    ELSE 'efectivo' END;

  -- Si los pagos no suman el total, factura_pagos_check aborta toda la operación.
  INSERT INTO factura (id_venta, id_mesa, id_usuario, cliente, fecha_emision, subtotal, descuento,
    propina, total_pagar, metodo_pago, monto_efectivo, monto_tarjeta, monto_transferencia)
  VALUES (p_id_venta, v_venta.id_mesa, p_id_usuario, v_venta.cliente, p_fecha, v_subtotal, p_descuento,
    p_propina, v_total, v_metodo, p_efectivo, p_tarjeta, p_transferencia)
  RETURNING id_factura INTO v_id;

  INSERT INTO detalle_factura (id_factura, id_producto, cantidad, precio_unitario)
  SELECT v_id, d.id_producto, sum(d.cantidad), p.precio_venta
  FROM comanda c
  JOIN detalle_comanda d USING (id_comanda)
  JOIN producto p USING (id_producto)
  WHERE c.id_venta = p_id_venta
  GROUP BY d.id_producto, p.precio_venta;

  INSERT INTO historial_caja (id_turno_caja, id_usuario, id_factura, metodo_pago, tipo_pago, monto, descripcion, fecha_movimiento)
  SELECT p_id_turno, p_id_usuario, v_id, m.metodo, 'ingreso', m.monto, 'Factura #' || v_id, p_fecha
  FROM (VALUES ('efectivo', p_efectivo), ('tarjeta', p_tarjeta), ('transferencia', p_transferencia)) AS m(metodo, monto)
  WHERE m.monto > 0;

  UPDATE venta SET estado = 'Pagada', fecha_cierre = p_fecha WHERE id_venta = p_id_venta;
  UPDATE comanda SET estado = 'Cerrado' WHERE id_venta = p_id_venta;
  IF v_venta.id_mesa IS NOT NULL THEN
    UPDATE mesa SET estado = 'Libre', id_usuario = NULL WHERE id_mesa = v_venta.id_mesa;
    INSERT INTO historial_mesa (id_mesa, id_venta, id_usuario, estado, monto, motivo, fecha_accion)
    VALUES (v_venta.id_mesa, p_id_venta, p_id_usuario, 'Libre', v_total, 'Venta cobrada', p_fecha);
  END IF;
  RETURN v_id;
END $$;


-- T4. Recibir una compra: entra inventario y, si se indica turno, sale el dinero de caja.
-- Falla si: la compra no existe / no está REGISTRADA / no tiene detalle, o se pasa un turno
-- que no está abierto o sin usuario.
CREATE FUNCTION tx_recibir_compra(
  p_id_compra int, p_id_turno int DEFAULT NULL, p_id_usuario int DEFAULT NULL,
  p_fecha timestamp DEFAULT localtimestamp
) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE v_estado text; v_total numeric;
BEGIN
  SELECT estado INTO v_estado FROM compra WHERE id_compra = p_id_compra FOR UPDATE;
  IF v_estado IS DISTINCT FROM 'REGISTRADA' THEN
    RAISE EXCEPTION 'La compra % no existe o no está REGISTRADA', p_id_compra;
  END IF;
  SELECT sum(cantidad * precio_aplicado) INTO v_total FROM detalle_compra WHERE id_compra = p_id_compra;
  IF v_total IS NULL THEN RAISE EXCEPTION 'La compra % no tiene detalle', p_id_compra; END IF;
  IF p_id_turno IS NOT NULL THEN
    IF p_id_usuario IS NULL THEN RAISE EXCEPTION 'Falta el usuario que paga la compra'; END IF;
    PERFORM 1 FROM turno_caja WHERE id_turno_caja = p_id_turno AND estado = 'Abierto' FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'El turno de caja % no está abierto', p_id_turno; END IF;
  END IF;

  INSERT INTO movimiento_inventario (id_ingrediente, tipo, cantidad, fecha, motivo)
  SELECT id_ingrediente, 'ENTRADA', cantidad, p_fecha, 'Compra #' || p_id_compra
  FROM detalle_compra WHERE id_compra = p_id_compra
  ORDER BY id_ingrediente;              -- el trigger A1 suma el stock

  UPDATE ingrediente i SET precio_referencia = d.precio_aplicado
  FROM detalle_compra d WHERE d.id_compra = p_id_compra AND d.id_ingrediente = i.id_ingrediente;
  UPDATE compra SET estado = 'RECIBIDA', total = v_total WHERE id_compra = p_id_compra;

  IF p_id_turno IS NOT NULL THEN
    INSERT INTO historial_caja (id_turno_caja, id_usuario, metodo_pago, tipo_pago, monto, descripcion, fecha_movimiento)
    VALUES (p_id_turno, p_id_usuario, 'efectivo', 'egreso', v_total, 'Pago compra #' || p_id_compra, p_fecha);
  END IF;
END $$;


-- T5. Pagar la nómina de un empleado desde un turno de caja. Devuelve el id del pago.
-- Falla si el turno no está abierto o el método no es válido.
CREATE FUNCTION tx_pagar_nomina(
  p_id_usuario int, p_id_turno int, p_id_usuario_caja int,
  p_monto_base numeric, p_bono numeric DEFAULT 0, p_metodo text DEFAULT 'efectivo',
  p_fecha timestamp DEFAULT localtimestamp
) RETURNS int
LANGUAGE plpgsql AS $$
DECLARE v_id int;
BEGIN
  PERFORM 1 FROM turno_caja WHERE id_turno_caja = p_id_turno AND estado = 'Abierto' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'El turno de caja % no está abierto', p_id_turno; END IF;

  INSERT INTO pago_nomina (id_usuario, id_turno_caja, monto_base, bono, monto_total, metodo_pago, fecha)
  VALUES (p_id_usuario, p_id_turno, p_monto_base, p_bono, p_monto_base + p_bono, p_metodo, p_fecha)
  RETURNING id_pago_nomina INTO v_id;

  INSERT INTO historial_caja (id_turno_caja, id_usuario, metodo_pago, tipo_pago, monto, descripcion, fecha_movimiento)
  VALUES (p_id_turno, p_id_usuario_caja, p_metodo, 'egreso', p_monto_base + p_bono,
          'Nómina empleado ' || p_id_usuario, p_fecha);
  RETURN v_id;
END $$;


-- T6. Cerrar el turno y hacer el arqueo a partir del historial (excluye facturas anuladas).
-- Devuelve la diferencia: lo contado menos lo esperado en efectivo (0 = cuadra).
CREATE FUNCTION tx_cerrar_turno(
  p_id_turno int, p_id_usuario int, p_monto_final numeric, p_fecha timestamp DEFAULT localtimestamp
) RETURNS numeric
LANGUAGE plpgsql AS $$
DECLARE v_ini numeric; ef numeric; ta numeric; tr numeric; eg numeric; eg_ef numeric; v_dif numeric;
BEGIN
  SELECT monto_inicial INTO v_ini FROM turno_caja
  WHERE id_turno_caja = p_id_turno AND estado = 'Abierto' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'El turno % no está abierto', p_id_turno; END IF;

  SELECT coalesce(sum(h.monto) FILTER (WHERE tipo_pago='ingreso' AND h.metodo_pago='efectivo'),0),
         coalesce(sum(h.monto) FILTER (WHERE tipo_pago='ingreso' AND h.metodo_pago='tarjeta'),0),
         coalesce(sum(h.monto) FILTER (WHERE tipo_pago='ingreso' AND h.metodo_pago='transferencia'),0),
         coalesce(sum(h.monto) FILTER (WHERE tipo_pago='egreso'),0),
         coalesce(sum(h.monto) FILTER (WHERE tipo_pago='egreso' AND h.metodo_pago='efectivo'),0)
    INTO ef, ta, tr, eg, eg_ef
  FROM historial_caja h LEFT JOIN factura f USING (id_factura)
  WHERE h.id_turno_caja = p_id_turno AND f.estado IS DISTINCT FROM 'Anulada';

  v_dif := p_monto_final - (v_ini + ef - eg_ef);
  UPDATE turno_caja SET estado='Cerrado', fecha_cierre=p_fecha, id_usuario_cierre=p_id_usuario,
    monto_final=p_monto_final, ventas_efectivo=ef, ventas_tarjeta=ta, ventas_transferencia=tr,
    total_generado=ef+ta+tr, egresos_totales=eg, diferencia=v_dif
  WHERE id_turno_caja = p_id_turno;
  RETURN v_dif;
END $$;
