-- 008: índices. Claves foráneas usadas en reuniones frecuentes y búsquedas por fecha.
CREATE INDEX idx_factura_fecha ON factura (fecha_emision);
CREATE INDEX idx_detfactura_factura ON detalle_factura (id_factura);
CREATE INDEX idx_detfactura_producto ON detalle_factura (id_producto);
CREATE INDEX idx_factura_usuario ON factura (id_usuario);
CREATE INDEX idx_factura_venta ON factura (id_venta);
CREATE INDEX idx_venta_mesa ON venta (id_mesa);
CREATE INDEX idx_comanda_venta ON comanda (id_venta);
CREATE INDEX idx_detcomanda_comanda ON detalle_comanda (id_comanda);
CREATE INDEX idx_detcomanda_producto ON detalle_comanda (id_producto);
CREATE INDEX idx_histcaja_turno ON historial_caja (id_turno_caja);
CREATE INDEX idx_movinv_ingrediente_fecha ON movimiento_inventario (id_ingrediente, fecha);
CREATE INDEX idx_compra_proveedor ON compra (id_proveedor);
CREATE INDEX idx_detcompra_ingrediente ON detalle_compra (id_ingrediente);
CREATE INDEX idx_receta_ingrediente ON receta (id_ingrediente);
CREATE INDEX idx_producto_categoria ON producto (id_categoria);
CREATE INDEX idx_mesa_seccion ON mesa (id_seccion);
