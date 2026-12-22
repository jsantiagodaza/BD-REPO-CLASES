
-- El stock de un ingrediente solo cambia insertando un movimiento.
--     ENTRADA suma, SALIDA resta. Así "stock = entradas - salidas" siempre se cumple,
--     sin depender de que cada función de la aplicación se acuerde de actualizar el stock.
--     SECURITY DEFINER: la aplicación no tiene permiso de escribir la columna stock (ver 007);
--     solo este trigger puede hacerlo.
CREATE FUNCTION fn_movimiento_actualiza_stock() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF NEW.tipo = 'ENTRADA' THEN
    UPDATE ingrediente SET stock = stock + NEW.cantidad WHERE id_ingrediente = NEW.id_ingrediente;
  ELSE
    -- FOR UPDATE bloquea la fila: dos salidas simultáneas no pueden leer el mismo stock.
    IF (SELECT stock FROM ingrediente WHERE id_ingrediente = NEW.id_ingrediente FOR UPDATE) < NEW.cantidad THEN
      RAISE EXCEPTION 'Stock insuficiente del ingrediente % (se piden %)', NEW.id_ingrediente, NEW.cantidad
        USING ERRCODE = 'check_violation';
    END IF;
    UPDATE ingrediente SET stock = stock - NEW.cantidad WHERE id_ingrediente = NEW.id_ingrediente;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_movimiento_actualiza_stock AFTER INSERT ON movimiento_inventario
  FOR EACH ROW EXECUTE FUNCTION fn_movimiento_actualiza_stock();



--  VALIDACIONES (un CHECK solo ve la fila; estas miran otras tablas o el valor anterior)


-- B1. Solo se piden productos activos, en comandas Pendientes, de ventas Abiertas.
CREATE FUNCTION fn_detalle_comanda_validar() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE v_venta text; v_comanda text;
BEGIN
  SELECT v.estado, c.estado INTO v_venta, v_comanda
  FROM comanda c JOIN venta v USING (id_venta)
  WHERE c.id_comanda = NEW.id_comanda;

  IF v_venta <> 'Abierta' THEN
    RAISE EXCEPTION 'No se pueden agregar consumos a una venta %', v_venta;
  END IF;
  IF v_comanda <> 'Pendiente' THEN
    RAISE EXCEPTION 'La comanda ya está %, cree una nueva', v_comanda;
  END IF;
  IF NOT (SELECT activo FROM producto WHERE id_producto = NEW.id_producto) THEN
    RAISE EXCEPTION 'El producto % está inactivo', NEW.id_producto;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_detalle_comanda_validar BEFORE INSERT OR UPDATE ON detalle_comanda
  FOR EACH ROW EXECUTE FUNCTION fn_detalle_comanda_validar();

--No se quitan productos de una comanda que ya salió de Pendiente
--     (ya se descontó inventario y se cobraría de menos).
CREATE FUNCTION fn_detalle_comanda_no_borrar() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM comanda WHERE id_comanda = OLD.id_comanda AND estado <> 'Pendiente') THEN
    RAISE EXCEPTION 'La comanda % ya no está Pendiente: no se pueden quitar productos', OLD.id_comanda;
  END IF;
  RETURN OLD;
END $$;
CREATE TRIGGER trg_detalle_comanda_no_borrar BEFORE DELETE ON detalle_comanda
  FOR EACH ROW EXECUTE FUNCTION fn_detalle_comanda_no_borrar();

--Un combo es un producto de tipo 'paquete' y no contiene otros paquetes.
CREATE FUNCTION fn_combo_validar() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF (SELECT tipo FROM producto WHERE id_producto = NEW.id_combo) <> 'paquete' THEN
    RAISE EXCEPTION 'El producto % no es de tipo paquete', NEW.id_combo;
  END IF;
  IF (SELECT tipo FROM producto WHERE id_producto = NEW.id_producto_hijo) = 'paquete' THEN
    RAISE EXCEPTION 'Un combo no puede contener otro combo';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_combo_validar BEFORE INSERT OR UPDATE ON componente_combo
  FOR EACH ROW EXECUTE FUNCTION fn_combo_validar();

--Una factura no se borra.
CREATE FUNCTION fn_factura_no_borrar() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'Las facturas no se borran: anule la factura %', OLD.id_factura;
END $$;
CREATE TRIGGER trg_factura_no_borrar BEFORE DELETE ON factura
  FOR EACH ROW EXECUTE FUNCTION fn_factura_no_borrar();

--Una factura Pagada solo puede pasar a Anulada (sin tocar ningún otro dato);
--     una Anulada no cambia más. Un CHECK no puede comparar el valor anterior con el nuevo.
CREATE FUNCTION fn_factura_no_alterar() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.estado = 'Anulada' THEN
    RAISE EXCEPTION 'La factura % está anulada y no admite cambios', OLD.id_factura;
  END IF;

  IF OLD.estado = 'Pagada' THEN
    IF NEW.estado <> 'Anulada' THEN
      RAISE EXCEPTION 'La factura % ya fue pagada: solo puede anularse', OLD.id_factura;
    END IF;
    IF (NEW.id_venta, NEW.id_mesa, NEW.id_usuario, NEW.cliente, NEW.fecha_emision,
        NEW.subtotal, NEW.descuento, NEW.propina, NEW.total_pagar, NEW.metodo_pago,
        NEW.monto_efectivo, NEW.monto_tarjeta, NEW.monto_transferencia)
        IS DISTINCT FROM
        (OLD.id_venta, OLD.id_mesa, OLD.id_usuario, OLD.cliente, OLD.fecha_emision,
        OLD.subtotal, OLD.descuento, OLD.propina, OLD.total_pagar, OLD.metodo_pago,
        OLD.monto_efectivo, OLD.monto_tarjeta, OLD.monto_transferencia) THEN
      RAISE EXCEPTION 'La factura % ya fue pagada: al anularla no se pueden cambiar sus datos', OLD.id_factura;
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_factura_no_alterar BEFORE UPDATE ON factura
  FOR EACH ROW EXECUTE FUNCTION fn_factura_no_alterar();


--AUDITORÍA

CREATE TABLE auditoria (
  id_auditoria bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tabla varchar NOT NULL,
  id_registro int NOT NULL,
  campo varchar NOT NULL,
  valor_anterior text,
  valor_nuevo text,
  usuario varchar NOT NULL,
  fecha timestamptz NOT NULL DEFAULT now()
);

-- Quién hace el cambio. Con PostgREST la conexión siempre es 'authenticator', así que el
-- usuario real se toma del JWT (claim "sub"; PostgREST lo deja en request.jwt.claims).
-- Desde psql, sin JWT, usa el usuario de la sesión.
CREATE FUNCTION fn_quien() RETURNS text
LANGUAGE sql STABLE AS $$
  SELECT coalesce(nullif(current_setting('request.jwt.claims', true), '')::json ->> 'sub', session_user::text)
$$;

-- Las funciones de auditoría son SECURITY DEFINER: se ejecutan con los permisos de su dueño,
-- porque la aplicación puede cambiar un precio pero NO tiene (ni debe tener) permiso sobre
-- la tabla auditoria. Así nadie puede borrar ni falsear el rastro.

-- C1. Cambios de precio o de activo en productos.
CREATE FUNCTION fn_producto_auditar() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF NEW.precio_venta <> OLD.precio_venta THEN
    INSERT INTO auditoria (tabla, id_registro, campo, valor_anterior, valor_nuevo, usuario)
    VALUES ('producto', NEW.id_producto, 'precio_venta', OLD.precio_venta::text, NEW.precio_venta::text, fn_quien());
  END IF;
  IF NEW.activo <> OLD.activo THEN
    INSERT INTO auditoria (tabla, id_registro, campo, valor_anterior, valor_nuevo, usuario)
    VALUES ('producto', NEW.id_producto, 'activo', OLD.activo::text, NEW.activo::text, fn_quien());
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_producto_auditar AFTER UPDATE ON producto
  FOR EACH ROW EXECUTE FUNCTION fn_producto_auditar();

-- C2. Cambios de rol o de activo en usuarios.
CREATE FUNCTION fn_usuario_auditar() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF NEW.rol <> OLD.rol THEN
    INSERT INTO auditoria (tabla, id_registro, campo, valor_anterior, valor_nuevo, usuario)
    VALUES ('usuario', NEW.id_usuario, 'rol', OLD.rol, NEW.rol, fn_quien());
  END IF;
  IF NEW.activo <> OLD.activo THEN
    INSERT INTO auditoria (tabla, id_registro, campo, valor_anterior, valor_nuevo, usuario)
    VALUES ('usuario', NEW.id_usuario, 'activo', OLD.activo::text, NEW.activo::text, fn_quien());
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_usuario_auditar AFTER UPDATE ON usuario
  FOR EACH ROW EXECUTE FUNCTION fn_usuario_auditar();

-- C3. Cambios de estado de una factura (la anulación queda registrada).
CREATE FUNCTION fn_factura_auditar() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF NEW.estado <> OLD.estado THEN
    INSERT INTO auditoria (tabla, id_registro, campo, valor_anterior, valor_nuevo, usuario)
    VALUES ('factura', NEW.id_factura, 'estado', OLD.estado, NEW.estado, fn_quien());
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_factura_auditar AFTER UPDATE ON factura
  FOR EACH ROW EXECUTE FUNCTION fn_factura_auditar();
