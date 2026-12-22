-- Datos ficticios y deterministas (sin random()): 1 jun - 30 nov 2026.
-- Ningún dato corresponde a personas o empresas reales (correos @example.com).
BEGIN;

INSERT INTO configuracion_negocio (id, nombre, nit, direccion, telefono, email)
VALUES (1, 'Sabor & Stock', '900000000-0', 'Calle Ficticia 10 # 20-30', '6000000000', 'contacto@example.com');
INSERT INTO configuracion_facturacion (id) VALUES (1);   -- sin claves: nunca van al repositorio

INSERT INTO unidad_medida (nombre, abreviatura) VALUES ('Gramo','g'), ('Mililitro','ml'), ('Unidad','und');
INSERT INTO categoria (nombre) VALUES ('Entradas'), ('Platos fuertes'), ('Bebidas'), ('Postres'), ('Combos');
INSERT INTO categoria_ingrediente (nombre) VALUES ('Carnes'), ('Verduras'), ('Abarrotes'), ('Lácteos'), ('Bebidas');

INSERT INTO usuario (nombre, cedula, telefono, correo, rol) VALUES
 ('Marcela Ríos Duarte','100000001','3000000001','marcela.rios@example.com','Dueno'),
 ('Julián Ortega Pérez','100000002','3000000002','julian.ortega@example.com','Administrador'),
 ('Rosa Elena Cárdenas','100000003','3000000003','rosa.cardenas@example.com','Cocinero'),
 ('Wilson Mora Téllez','100000004','3000000004','wilson.mora@example.com','Cocinero'),
 ('Daniela Suárez Gil','100000005','3000000005','daniela.suarez@example.com','Mesero'),
 ('Kevin Andrés Pabón','100000006','3000000006','kevin.pabon@example.com','Mesero'),
 ('Lorena Vargas Niño','100000007','3000000007','lorena.vargas@example.com','Mesero'),
 ('Camilo Prada Rueda','100000008','3000000008','camilo.prada@example.com','Caja');

INSERT INTO seccion (nombre, orden, limite_mesas) VALUES ('Salón principal',1,10), ('Terraza',2,6), ('Segundo piso',3,6);
INSERT INTO mesa (numero, id_seccion, capacidad)
SELECT n, CASE WHEN n <= 10 THEN 1 WHEN n <= 16 THEN 2 ELSE 3 END, CASE WHEN n % 4 = 0 THEN 6 ELSE 4 END
FROM generate_series(1,20) n;

INSERT INTO proveedor (documento, nombre, contacto, telefono, correo, direccion, id_categoria_ingrediente) VALUES
 ('800000001-1','Frigorífico La Sabana','Pedro Ficticio','6010000001','ventas@sabana.example.com','Zona Industrial 1',1),
 ('800000002-2','Huerta El Roble','Ana Ficticia','6010000002','pedidos@roble.example.com','Vereda Imaginaria',2),
 ('800000003-3','Distribuidora Granos del Oriente','Luis Ficticio','6010000003','ventas@granos.example.com','Bodega 14',3),
 ('800000004-4','Lácteos Montaña Azul','Sara Ficticia','6010000004','info@montana.example.com','Km 3 vía norte',4),
 ('800000005-5','Bebidas del Valle','Mario Ficticio','6010000005','pedidos@valle.example.com','Carrera 8 # 1-20',5),
 ('800000006-6','Empaques Nuevo Horizonte','Nora Ficticia','6010000006','info@horizonte.example.com','Bodega 2',3);

INSERT INTO ingrediente (codigo, nombre, id_unidad, id_categoria_ingrediente, stock_minimo, stock_maximo, precio_referencia) VALUES
 ('ING-001','Carne de res',1,1,8000,60000,28),
 ('ING-002','Pechuga de pollo',1,1,8000,60000,18),
 ('ING-003','Tilapia',1,1,4000,30000,22),
 ('ING-004','Chorizo',3,1,30,300,2500),
 ('ING-005','Papa',1,2,15000,100000,3),
 ('ING-006','Tomate',1,2,5000,30000,4),
 ('ING-007','Lechuga',1,2,2000,15000,6),
 ('ING-008','Plátano',3,2,30,300,900),
 ('ING-009','Limón',3,2,40,400,350),
 ('ING-010','Arroz',1,3,10000,80000,4),
 ('ING-011','Fríjol',1,3,5000,40000,8),
 ('ING-012','Harina de maíz',1,3,3000,25000,5),
 ('ING-013','Aceite',2,3,5000,40000,9),
 ('ING-014','Azúcar',1,3,3000,25000,4),
 ('ING-015','Queso campesino',1,4,3000,20000,24),
 ('ING-016','Leche',2,4,5000,40000,4),
 ('ING-017','Gaseosa 350 ml',3,5,60,600,1800),
 ('ING-018','Agua botella',3,5,40,400,1200),
 ('ING-019','Cerveza',3,5,60,600,2600),
 ('ING-020','Pulpa de mora',1,5,3000,20000,12);

INSERT INTO producto (codigo, nombre, id_categoria, precio_venta, tipo) VALUES
 ('P-001','Empanadas x3',1,9000,'cocina'),        -- 1
 ('P-002','Patacón con queso',1,12000,'cocina'),  -- 2
 ('P-003','Chorizo con arepa',1,10000,'cocina'),  -- 3
 ('P-004','Bandeja paisa',2,32000,'cocina'),      -- 4
 ('P-005','Pechuga a la plancha',2,26000,'cocina'),-- 5
 ('P-006','Churrasco',2,38000,'cocina'),          -- 6
 ('P-007','Tilapia frita',2,30000,'cocina'),      -- 7
 ('P-008','Gaseosa',3,4500,'directo'),            -- 8
 ('P-009','Agua',3,3500,'directo'),               -- 9
 ('P-010','Cerveza',3,7000,'directo'),            -- 10
 ('P-011','Limonada natural',3,6000,'cocina'),    -- 11
 ('P-012','Jugo de mora en leche',3,8000,'cocina'),-- 12
 ('P-013','Arroz con leche',4,7000,'cocina'),     -- 13
 ('P-014','Combo almuerzo pollo',5,28000,'paquete'),-- 14
 ('P-015','Combo parrillero',5,46000,'paquete'),  -- 15
 ('P-016','Ensalada de la casa',1,11000,'cocina'),-- 16 (nueva: sin ventas)
 ('P-017','Flan de queso',4,8000,'cocina');       -- 17 (nuevo: sin ventas)

INSERT INTO receta (id_producto, id_ingrediente, cantidad) VALUES
 (1,12,120),(1,1,80),(1,5,60),(1,13,30),
 (2,8,1),(2,15,80),(2,13,30),
 (3,4,1),(3,12,80),
 (4,1,150),(4,4,1),(4,10,150),(4,11,120),(4,8,1),(4,13,40),
 (5,2,220),(5,10,120),(5,7,50),(5,6,60),(5,13,15),
 (6,1,300),(6,5,200),(6,6,50),(6,13,40),
 (7,3,300),(7,10,120),(7,8,1),(7,13,80),
 (8,17,1),(9,18,1),(10,19,1),
 (11,9,3),(11,14,30),
 (12,20,100),(12,16,200),(12,14,25),
 (13,10,50),(13,16,200),(13,14,30),
 (16,7,120),(16,6,100),(16,15,40),
 (17,15,60),(17,16,100),(17,14,40);
INSERT INTO componente_combo VALUES (14,5,1),(14,8,1),(14,13,1),(15,6,1),(15,3,1),(15,10,1);

INSERT INTO caja (nombre) VALUES ('Caja principal');
INSERT INTO impresora (nombre, direccion) VALUES ('Cocina','192.168.0.50'), ('Barra','192.168.0.51');
INSERT INTO ruta_impresion (id_categoria, id_impresora) VALUES (1,1),(2,1),(3,2),(4,1),(5,1);
INSERT INTO metodo_pago_config (nombre, tipo, requiere_referencia) VALUES
 ('Efectivo','efectivo',false), ('Datáfono','tarjeta',true), ('Transferencia','transferencia',true);

-- Inventario inicial: queda registrado como movimiento.
-- El stock lo sube el trigger trg_movimiento_actualiza_stock: aquí solo se registran movimientos.
INSERT INTO movimiento_inventario (id_ingrediente, tipo, cantidad, fecha, motivo)
SELECT id_ingrediente, 'ENTRADA', stock_maximo, timestamp '2026-06-01 07:00', 'Inventario inicial' FROM ingrediente;

-- Simulación diaria usando las mismas funciones que usa la aplicación.
DO $$
DECLARE
  d date; t timestamp; turno int; v int; c int; fac int; compra_id int; k int := 0;
  n_ventas int; j int; l int; total numeric; prop numeric; r record; p record; m int; mesero int;
  -- productos con distinta popularidad
  carta int[] := ARRAY[4,4,4,5,5,6,7,8,8,8,8,9,10,10,10,11,11,12,1,1,2,3,13,14,14,15];
  efectivo_neto numeric;
BEGIN
  FOR d IN SELECT g::date FROM generate_series(date '2026-06-01', date '2026-11-30', interval '1 day') g LOOP
    INSERT INTO turno_caja (id_caja, id_usuario_apertura, fecha_apertura, monto_inicial)
    VALUES (1, 8, d + time '11:00', 200000) RETURNING id_turno_caja INTO turno;

    n_ventas := CASE WHEN extract(isodow FROM d) >= 5 THEN 55 ELSE 32 END + (extract(day FROM d)::int % 7);
    FOR j IN 1..n_ventas LOOP
      k := k + 1;
      t := d + time '11:30' + (j * interval '10 minutes');
      m := 1 + (k * 7) % 20;
      mesero := 5 + k % 3;
      v := tx_abrir_venta(m, mesero, 1 + k % 4, 'Cliente General', NULL, t);
      INSERT INTO comanda (id_venta, id_usuario, fecha_creacion) VALUES (v, mesero, t) RETURNING id_comanda INTO c;
      FOR l IN 1..(1 + k % 4) LOOP
        INSERT INTO detalle_comanda (id_comanda, id_producto, cantidad)
        VALUES (c, carta[1 + (k * 11 + l * 5 + k / 13) % array_length(carta,1)], 1 + (k + l) % 5 / 4);
      END LOOP;
      UPDATE comanda SET estado = 'Entregada', fecha_despachada = t + interval '18 minutes' WHERE id_comanda = c;

      total := fn_total_venta(v);
      prop := CASE WHEN k % 5 = 0 THEN round(total * 0.1, -2) ELSE 0 END;
      total := total + prop;
      fac := CASE
        WHEN k % 17 = 0 THEN tx_facturar_venta(v, 8, turno, floor(total/2), total - floor(total/2), 0, 0, prop, t + interval '50 minutes')
        WHEN k % 10 < 5 THEN tx_facturar_venta(v, 8, turno, total, 0, 0, 0, prop, t + interval '50 minutes')
        WHEN k % 10 < 8 THEN tx_facturar_venta(v, 8, turno, 0, total, 0, 0, prop, t + interval '50 minutes')
        ELSE tx_facturar_venta(v, 8, turno, 0, 0, total, 0, prop, t + interval '50 minutes')
      END;
    END LOOP;

    -- Reposición: si el consumo del día dejaría un ingrediente bajo, se compra antes.
    FOR r IN
      SELECT i.id_ingrediente, i.stock, i.stock_maximo, i.stock_minimo, i.precio_referencia,
             i.id_categoria_ingrediente, sum(x.cantidad * dc.cantidad) AS usado
      FROM comanda co
      JOIN detalle_comanda dc USING (id_comanda)
      JOIN v_consumo_producto x USING (id_producto)
      JOIN ingrediente i ON i.id_ingrediente = x.id_ingrediente
      WHERE co.fecha_creacion >= d AND co.fecha_creacion < d + 1
      GROUP BY i.id_ingrediente
      ORDER BY i.id_ingrediente
    LOOP
      IF r.stock - r.usado < r.stock_minimo * 1.2 THEN
        INSERT INTO compra (id_proveedor, fecha, factura)
        SELECT id_proveedor, d + time '09:00', 'FC-' || to_char(d,'MMDD') || '-' || r.id_ingrediente
        FROM proveedor WHERE id_categoria_ingrediente = r.id_categoria_ingrediente ORDER BY id_proveedor LIMIT 1
        RETURNING id_compra INTO compra_id;
        INSERT INTO detalle_compra VALUES (compra_id, r.id_ingrediente, r.stock_maximo - r.stock + r.usado, r.precio_referencia);
        PERFORM tx_recibir_compra(compra_id, NULL, NULL, d + time '09:30');
      END IF;
      INSERT INTO movimiento_inventario (id_ingrediente, tipo, cantidad, fecha, motivo)
      VALUES (r.id_ingrediente, 'SALIDA', r.usado, d + time '22:00', 'Consumo del día');
    END LOOP;

    -- Nómina quincenal por transferencia.
    IF extract(day FROM d) IN (15, 30) THEN
      FOR p IN SELECT id_usuario, CASE rol WHEN 'Administrador' THEN 1400000 WHEN 'Cocinero' THEN 1000000 ELSE 850000 END AS base
               FROM usuario WHERE rol <> 'Dueno' ORDER BY id_usuario LOOP
        PERFORM tx_pagar_nomina(p.id_usuario, turno, 2, p.base, 0, 'transferencia', d + time '21:00');
      END LOOP;
    END IF;

    SELECT 200000 + coalesce(sum(CASE tipo_pago WHEN 'ingreso' THEN monto ELSE -monto END), 0)
      INTO efectivo_neto FROM historial_caja WHERE id_turno_caja = turno AND metodo_pago = 'efectivo';
    PERFORM tx_cerrar_turno(turno, 8, efectivo_neto - CASE WHEN extract(day FROM d)::int % 11 = 0 THEN 5000 ELSE 0 END,
                            d + time '23:00');
  END LOOP;
END $$;

-- Merma que deja dos ingredientes bajo el mínimo (para la consulta de reposición).
INSERT INTO movimiento_inventario (id_ingrediente, tipo, cantidad, fecha, motivo)
SELECT id_ingrediente, 'SALIDA', stock - round(stock_minimo / 2), timestamp '2026-11-30 23:30', 'Merma por falla de nevera'
FROM ingrediente WHERE id_ingrediente IN (3, 15) AND stock > stock_minimo / 2;

-- Estado "en vivo" para la demostración: turno abierto y dos mesas ocupadas.
INSERT INTO turno_caja (id_caja, id_usuario_apertura, fecha_apertura, monto_inicial)
VALUES (1, 8, '2026-12-01 11:00', 200000);
SELECT tx_abrir_venta(3, 5, 2, 'Cliente General', 'DEMO-A', '2026-12-01 12:00');   -- también deja la mesa Ocupada
SELECT tx_abrir_venta(12, 6, 4, 'Cliente General', 'DEMO-B', '2026-12-01 12:10');
INSERT INTO comanda (id_venta, id_usuario) SELECT id_venta, id_usuario FROM venta WHERE observacion LIKE 'DEMO-%' ORDER BY id_venta;
INSERT INTO detalle_comanda (id_comanda, id_producto, cantidad)
SELECT c.id_comanda, x.prod, x.cant
FROM comanda c JOIN venta v USING (id_venta)
JOIN (VALUES ('DEMO-A',4,2),('DEMO-A',8,2),('DEMO-B',14,3),('DEMO-B',10,2)) AS x(obs,prod,cant) ON x.obs = v.observacion;
COMMIT;
ANALYZE;
