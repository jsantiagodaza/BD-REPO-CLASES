-- Método: consulta -> plan antes -> índice -> plan después. Consulta: ventas de un día.
SET max_parallel_workers_per_gather = 0;
DROP INDEX IF EXISTS idx_factura_fecha, idx_detfactura_factura;
ANALYZE factura, detalle_factura;
\set consulta 'SELECT d.id_producto, sum(d.cantidad), sum(d.subtotal) FROM factura f JOIN detalle_factura d USING (id_factura) WHERE f.fecha_emision >= ''2026-11-15'' AND f.fecha_emision < ''2026-11-16'' GROUP BY d.id_producto'
\echo '================ ANTES (sin índices) ================'
EXPLAIN (ANALYZE, BUFFERS) :consulta;
CREATE INDEX idx_factura_fecha ON factura (fecha_emision);
CREATE INDEX idx_detfactura_factura ON detalle_factura (id_factura);
ANALYZE factura, detalle_factura;
\echo '================ DESPUÉS (con índices) ================'
EXPLAIN (ANALYZE, BUFFERS) :consulta;
