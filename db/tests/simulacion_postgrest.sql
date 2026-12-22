-- Simula lo que hace PostgREST en cada petición HTTP:
--   BEGIN; SET LOCAL ROLE <role del JWT>; set_config('request.jwt.claims', <JWT>); <la llamada>; COMMIT/ROLLBACK
-- Cada bloque SAVEPOINT ... = una petición. Si falla, PostgREST hace ROLLBACK y responde el error
-- (aquí: ROLLBACK TO). Al final se deshace todo, la base queda igual. Ejecutar como dueño de la base.
\set QUIET on
\pset tuples_only on
BEGIN;

\echo '--- POST /rpc/tx_abrir_venta  {"p_id_mesa":5,"p_id_usuario":5}   (JWT sub=mesero-5)'
SAVEPOINT peticion;
SET LOCAL ROLE rol_app;
SELECT set_config('request.jwt.claims', '{"role":"rol_app","sub":"mesero-5"}', true) AS _ \gset
SELECT tx_abrir_venta(5, 5, 2, 'Cliente General', 'SIM') AS id_venta \gset
RELEASE peticion; RESET ROLE;

\echo '--- POST /comanda y POST /detalle_comanda'
SAVEPOINT peticion;
SET LOCAL ROLE rol_app;
INSERT INTO comanda (id_venta, id_usuario) VALUES (:id_venta, 5) RETURNING id_comanda \gset
INSERT INTO detalle_comanda (id_comanda, id_producto, cantidad) VALUES (:id_comanda, 8, 2), (:id_comanda, 10, 1);
RELEASE peticion; RESET ROLE;

\echo '--- POST /rpc/tx_preparar_comanda  (descuenta inventario)'
SAVEPOINT peticion;
SET LOCAL ROLE rol_app;
SELECT tx_preparar_comanda(:id_comanda) AS _ \gset
RELEASE peticion; RESET ROLE;
SELECT 'movimientos de la comanda: ' || count(*) FROM movimiento_inventario WHERE motivo = 'Comanda #' || :id_comanda;

\echo '--- POST /rpc/tx_facturar_venta con pago incompleto  -> debe fallar y no dejar nada'
SAVEPOINT peticion;
SET LOCAL ROLE rol_app;
SELECT tx_facturar_venta(:id_venta, 8, (SELECT id_turno_caja FROM turno_caja WHERE estado = 'Abierto'), p_efectivo => 1000);
ROLLBACK TO peticion; RESET ROLE;
SELECT 'despues del error: venta ' || estado || ', facturas ' || (SELECT count(*) FROM factura WHERE id_venta = :id_venta)
FROM venta WHERE id_venta = :id_venta;

\echo '--- POST /rpc/tx_facturar_venta con pago mixto  -> OK'
SAVEPOINT peticion;
SET LOCAL ROLE rol_app;
SELECT tx_facturar_venta(:id_venta, 8, (SELECT id_turno_caja FROM turno_caja WHERE estado = 'Abierto'),
         p_efectivo => 5000, p_tarjeta => fn_total_venta(:id_venta) - 5000) AS id_factura \gset
RELEASE peticion; RESET ROLE;
SELECT 'factura ' || :id_factura || ' ' || metodo_pago || ' total ' || total_pagar || ' | venta ' ||
       (SELECT estado FROM venta WHERE id_venta = :id_venta) || ' | mesa 5 ' || (SELECT estado FROM mesa WHERE numero = 5)
FROM factura WHERE id_factura = :id_factura;

\echo '--- PATCH /producto?id_producto=eq.8  {"precio_venta":9999}   (JWT sub=admin-2)  -> queda en auditoria'
SAVEPOINT peticion;
SET LOCAL ROLE rol_app;
SELECT set_config('request.jwt.claims', '{"role":"rol_app","sub":"admin-2"}', true) AS _ \gset
UPDATE producto SET precio_venta = 9999 WHERE id_producto = 8;
RELEASE peticion; RESET ROLE;
SELECT 'auditoria: ' || campo || ' ' || valor_anterior || ' -> ' || valor_nuevo || ' por ' || usuario
FROM auditoria ORDER BY id_auditoria DESC LIMIT 1;

\echo '--- JWT con role=rol_analista llama a una transacción  -> debe fallar (403)'
SAVEPOINT peticion;
SET LOCAL ROLE rol_analista;
SELECT tx_abrir_venta(6, 5);
ROLLBACK TO peticion; RESET ROLE;

ROLLBACK;   -- deja la base como estaba
