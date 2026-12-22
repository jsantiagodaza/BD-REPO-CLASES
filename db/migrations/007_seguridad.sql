-- 007: privilegios mínimos, pensados para PostgREST.
--
-- Cómo funciona PostgREST con roles:
--   1. Se conecta a la base como 'authenticator' (LOGIN, sin permisos propios).
--   2. En cada petición lee el claim "role" del JWT y hace SET LOCAL ROLE <ese rol>.
--   3. Esa petición solo puede lo que ese rol tenga permitido aquí.
-- Por eso rol_app y rol_analista NO hacen login: solo se "asumen" desde authenticator.
BEGIN;

-- 1. Roles (cambia la contraseña de authenticator antes de producción)
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'rol_app') THEN
    CREATE ROLE rol_app NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'rol_analista') THEN
    CREATE ROLE rol_analista NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticator') THEN
    CREATE ROLE authenticator NOINHERIT LOGIN PASSWORD 'cambiar_esta_clave';
  END IF;
END $$;
GRANT rol_app, rol_analista TO authenticator;

-- 2. Nada por defecto para PUBLIC
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM PUBLIC;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;

GRANT USAGE ON SCHEMA public TO rol_app, rol_analista;

-- 3. Aplicación: lee y escribe la operación
GRANT SELECT, INSERT, UPDATE ON
  unidad_medida, categoria, categoria_ingrediente, usuario, seccion, mesa, proveedor,
  producto, receta, componente_combo, compra, detalle_compra, venta,
  comanda, detalle_comanda, caja, turno_caja, ai_conversacion, ai_mensaje, ai_analisis,
  reporte, configuracion_negocio, impresora, ruta_impresion, metodo_pago_config
  TO rol_app;

-- ingrediente: la app administra el catálogo pero NO la columna stock (ni al crear ni al editar).
-- El stock solo cambia por movimiento_inventario (trigger trg_movimiento_actualiza_stock).
GRANT SELECT ON ingrediente TO rol_app;
GRANT INSERT, UPDATE (codigo, nombre, id_unidad, id_categoria_ingrediente, stock_minimo,
  stock_maximo, precio_referencia, caducidad, activo) ON ingrediente TO rol_app;

-- Necesario para columnas autoincrementales (IDENTITY) al hacer INSERT
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO rol_app;

-- 4. Registros contables y de trazabilidad: solo insertar (nunca modificar ni borrar)
GRANT SELECT, INSERT ON
  movimiento_inventario, historial_caja, historial_mesa, detalle_factura, pago_nomina
  TO rol_app;

GRANT SELECT, INSERT ON factura TO rol_app;
GRANT UPDATE (estado) ON factura TO rol_app;        -- solo para anular (lo vigila trg_factura_no_alterar)

-- 5. Borrado solo donde el negocio lo necesita
GRANT DELETE ON detalle_comanda, detalle_compra, receta, componente_combo TO rol_app;

-- 6. Facturación electrónica: la app no puede leer ni cambiar los secretos
GRANT SELECT (
  id, habilitada, entorno, resolucion, prefijo, rango_inicial, rango_final,
  fecha_inicio, fecha_fin, certificado_cargado, actualizado_en
) ON configuracion_facturacion TO rol_app;

GRANT SELECT ON v_consumo_producto, v_analisis_ventas, v_analisis_personal, v_inventario_critico TO rol_app;

-- 7. Funciones expuestas como /rpc/<nombre>. Solo estas: las funciones de los triggers
--    y fn_quien no se pueden invocar desde la API.
GRANT EXECUTE ON FUNCTION
  fn_total_venta(int),
  fn_costo_producto(int),
  tx_abrir_venta(int, int, int, text, text, timestamp),
  tx_preparar_comanda(int),
  tx_facturar_venta(int, int, int, numeric, numeric, numeric, numeric, numeric, timestamp),
  tx_recibir_compra(int, int, int, timestamp),
  tx_pagar_nomina(int, int, int, numeric, numeric, text, timestamp),
  tx_cerrar_turno(int, int, numeric, timestamp)
  TO rol_app;

-- 8. Análisis: solo lectura sobre vistas y catálogos sin datos personales
GRANT SELECT ON
  v_analisis_ventas, v_analisis_personal, v_inventario_critico, v_consumo_producto,
  producto, categoria, ingrediente, unidad_medida
  TO rol_analista;

ALTER ROLE rol_analista SET default_transaction_read_only = on;

-- 9. Auditoría: nadie la toca desde la API; solo la escriben los triggers SECURITY DEFINER.
ALTER TABLE auditoria ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON auditoria FROM PUBLIC, rol_app, rol_analista;

-- 10. Que PostgREST recargue su caché del esquema
NOTIFY pgrst, 'reload schema';

COMMIT;
