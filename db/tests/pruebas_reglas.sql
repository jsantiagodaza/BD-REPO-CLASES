-- Pruebas negativas: cada operación prohibida DEBE fallar. No deja cambios (ROLLBACK).
\set QUIET on
BEGIN;
CREATE FUNCTION pg_temp.debe_fallar(nombre text, sentencia text) RETURNS text LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE sentencia;
  RETURN 'FALLO LA PRUEBA (se permitió): ' || nombre;
EXCEPTION WHEN OTHERS THEN
  RETURN 'OK rechazado: ' || nombre || ' -> ' || SQLERRM;
END $$;
\pset tuples_only on
SELECT pg_temp.debe_fallar('stock negativo', 'UPDATE ingrediente SET stock = -1 WHERE id_ingrediente = 1');
SELECT pg_temp.debe_fallar('borrar factura', 'DELETE FROM factura WHERE id_factura = 1');
SELECT pg_temp.debe_fallar('alterar factura pagada', 'UPDATE factura SET cliente = ''otro'' WHERE id_factura = 1');
SELECT pg_temp.debe_fallar('consumo en venta pagada', 'INSERT INTO detalle_comanda (id_comanda,id_producto,cantidad) VALUES (1,8,1)');
SELECT pg_temp.debe_fallar('dos ventas abiertas en una mesa', 'INSERT INTO venta (id_mesa) VALUES (3)');
SELECT pg_temp.debe_fallar('combo dentro de combo', 'INSERT INTO componente_combo VALUES (14,15,1)');
SELECT pg_temp.debe_fallar('total de factura incoherente', 'INSERT INTO factura (id_usuario,subtotal,total_pagar,monto_efectivo) VALUES (8,100,50,50)');
SELECT pg_temp.debe_fallar('borrar producto vendido', 'DELETE FROM producto WHERE id_producto = 4');
SELECT pg_temp.debe_fallar('salida mayor al stock', 'INSERT INTO movimiento_inventario (id_ingrediente,tipo,cantidad,motivo) VALUES (1,''SALIDA'',999999999,''prueba'')');
SELECT pg_temp.debe_fallar('quitar producto de comanda ya entregada', 'DELETE FROM detalle_comanda WHERE id_comanda = 1');
SELECT pg_temp.debe_fallar('abrir venta en mesa ocupada', 'SELECT tx_abrir_venta(3, 5)');
SELECT pg_temp.debe_fallar('anular factura y cambiar su total a la vez', 'UPDATE factura SET estado = ''Anulada'', total_pagar = 1 WHERE id_factura = 1');

-- Trigger de stock: una ENTRADA sube el stock sin tocar la tabla ingrediente.
CREATE TEMP TABLE _antes AS SELECT stock FROM ingrediente WHERE id_ingrediente = 1;
INSERT INTO movimiento_inventario (id_ingrediente, tipo, cantidad, motivo) VALUES (1, 'ENTRADA', 100, 'prueba');
SELECT 'OK trigger de stock: ' || (SELECT stock FROM _antes) || ' -> ' || stock FROM ingrediente WHERE id_ingrediente = 1;

SET LOCAL ROLE rol_analista;
SELECT pg_temp.debe_fallar('analista lee usuario (datos personales)', 'SELECT cedula FROM usuario');
SELECT pg_temp.debe_fallar('analista lee factura (cliente)', 'SELECT cliente FROM factura');
SELECT 'OK permitido: analista lee la vista (' || count(*) || ' filas)' FROM v_analisis_ventas;
RESET ROLE;
SET LOCAL ROLE rol_app;
SELECT pg_temp.debe_fallar('app borra factura', 'DELETE FROM factura WHERE id_factura = 1');
SELECT pg_temp.debe_fallar('app escribe auditoria', 'DELETE FROM auditoria');
SELECT pg_temp.debe_fallar('app lee api_key', 'SELECT api_key FROM configuracion_facturacion');
SELECT pg_temp.debe_fallar('app cambia el stock a mano', 'UPDATE ingrediente SET stock = stock + 1 WHERE id_ingrediente = 1');
SELECT pg_temp.debe_fallar('app llama a una función de trigger', 'SELECT fn_quien()');
-- La app sí puede operar con sus privilegios mínimos (preparar, cobrar, cerrar caja).
SELECT 'OK permitido: app prepara comanda' || tx_preparar_comanda(c.id_comanda)::text
FROM comanda c JOIN venta v USING (id_venta) WHERE v.observacion = 'DEMO-B';
SELECT 'OK permitido: app cobra, factura ' || tx_facturar_venta(v.id_venta, 8, t.id_turno_caja, p_efectivo => fn_total_venta(v.id_venta))
FROM venta v, turno_caja t WHERE v.observacion = 'DEMO-A' AND t.estado = 'Abierto';
SELECT 'OK permitido: app cierra turno, diferencia ' || tx_cerrar_turno(id_turno_caja, 8, 273000)
FROM turno_caja WHERE estado = 'Abierto';
-- La app sí puede cambiar un precio y el trigger lo audita.
UPDATE producto SET precio_venta = precio_venta + 500 WHERE id_producto = 8;
RESET ROLE;
SELECT 'OK auditado: ' || campo || ' ' || valor_anterior || ' -> ' || valor_nuevo FROM auditoria ORDER BY id_auditoria DESC LIMIT 1;
ROLLBACK;
