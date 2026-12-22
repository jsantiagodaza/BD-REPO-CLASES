-- 001: esquema base (el implementado en la Entrega 2).
-- No se edita: las correcciones van en 002.
-- auth.users la provee Supabase; en PostgreSQL puro se crea un sustituto mínimo.
CREATE SCHEMA IF NOT EXISTS auth;
DO $$ BEGIN
  IF to_regclass('auth.users') IS NULL THEN
    CREATE TABLE auth.users (id uuid PRIMARY KEY);
  END IF;
END $$;

CREATE TABLE public.unidad_medida (
  id_unidad integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  nombre character varying NOT NULL UNIQUE,
  abreviatura character varying NOT NULL UNIQUE,
  descripcion character varying,
  activo boolean NOT NULL DEFAULT true,
  CONSTRAINT unidad_medida_pkey PRIMARY KEY (id_unidad)
);
CREATE TABLE public.categoria (
  id_categoria integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  nombre character varying NOT NULL UNIQUE,
  descripcion character varying,
  activo boolean NOT NULL DEFAULT true,
  CONSTRAINT categoria_pkey PRIMARY KEY (id_categoria)
);
CREATE TABLE public.categoria_ingrediente (
  id_categoria_ingrediente integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  nombre character varying NOT NULL UNIQUE,
  activo boolean NOT NULL DEFAULT true,
  CONSTRAINT categoria_ingrediente_pkey PRIMARY KEY (id_categoria_ingrediente)
);
CREATE TABLE public.usuario (
  id_usuario integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  auth_id uuid UNIQUE,
  nombre character varying NOT NULL,
  cedula character varying NOT NULL UNIQUE,
  telefono character varying,
  correo character varying NOT NULL UNIQUE,
  rol character varying NOT NULL DEFAULT 'Caja'::character varying CHECK (rol::text = ANY (ARRAY['Dueno'::character varying, 'Administrador'::character varying, 'Cocinero'::character varying, 'Mesero'::character varying, 'Caja'::character varying]::text[])),
  fecha_registro timestamp with time zone NOT NULL DEFAULT now(),
  activo boolean NOT NULL DEFAULT true,
  CONSTRAINT usuario_pkey PRIMARY KEY (id_usuario),
  CONSTRAINT usuario_auth_id_fkey FOREIGN KEY (auth_id) REFERENCES auth.users(id)
);
CREATE TABLE public.seccion (
  id_seccion integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  nombre character varying NOT NULL UNIQUE,
  orden integer NOT NULL DEFAULT 0,
  limite_mesas integer NOT NULL DEFAULT 10 CHECK (limite_mesas > 0),
  CONSTRAINT seccion_pkey PRIMARY KEY (id_seccion)
);
CREATE TABLE public.mesa (
  id_mesa integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  numero integer NOT NULL UNIQUE,
  estado character varying NOT NULL DEFAULT 'Libre'::character varying CHECK (estado::text = ANY (ARRAY['Libre'::character varying, 'Disponible'::character varying, 'Ocupada'::character varying, 'Reservada'::character varying, 'Pagando'::character varying]::text[])),
  id_seccion integer NOT NULL,
  id_usuario integer,
  capacidad integer NOT NULL DEFAULT 4 CHECK (capacidad > 0),
  CONSTRAINT mesa_pkey PRIMARY KEY (id_mesa),
  CONSTRAINT mesa_id_seccion_fkey FOREIGN KEY (id_seccion) REFERENCES public.seccion(id_seccion),
  CONSTRAINT mesa_id_usuario_fkey FOREIGN KEY (id_usuario) REFERENCES public.usuario(id_usuario)
);
CREATE TABLE public.proveedor (
  id_proveedor integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  documento character varying UNIQUE,
  nombre character varying NOT NULL,
  contacto character varying,
  telefono character varying,
  correo character varying,
  direccion character varying,
  categoria_suministro character varying,
  activo boolean NOT NULL DEFAULT true,
  id_categoria_ingrediente integer,
  CONSTRAINT proveedor_pkey PRIMARY KEY (id_proveedor),
  CONSTRAINT proveedor_id_categoria_ingrediente_fkey FOREIGN KEY (id_categoria_ingrediente) REFERENCES public.categoria_ingrediente(id_categoria_ingrediente)
);
CREATE TABLE public.ingrediente (
  id_ingrediente integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  codigo character varying NOT NULL UNIQUE,
  nombre character varying NOT NULL,
  id_unidad integer NOT NULL,
  id_categoria_ingrediente integer,
  stock numeric NOT NULL DEFAULT 0 CHECK (stock >= 0::numeric),
  stock_minimo numeric NOT NULL DEFAULT 0 CHECK (stock_minimo >= 0::numeric),
  stock_maximo numeric NOT NULL DEFAULT 0 CHECK (stock_maximo >= 0::numeric),
  precio_referencia numeric NOT NULL DEFAULT 0 CHECK (precio_referencia >= 0::numeric),
  caducidad date,
  activo boolean NOT NULL DEFAULT true,
  CONSTRAINT ingrediente_pkey PRIMARY KEY (id_ingrediente),
  CONSTRAINT ingrediente_id_unidad_fkey FOREIGN KEY (id_unidad) REFERENCES public.unidad_medida(id_unidad),
  CONSTRAINT ingrediente_id_categoria_ingrediente_fkey FOREIGN KEY (id_categoria_ingrediente) REFERENCES public.categoria_ingrediente(id_categoria_ingrediente)
);
CREATE TABLE public.producto (
  id_producto integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  codigo character varying NOT NULL UNIQUE,
  nombre character varying NOT NULL,
  id_categoria integer NOT NULL,
  precio_venta numeric NOT NULL CHECK (precio_venta >= 0::numeric),
  descripcion character varying,
  activo boolean NOT NULL DEFAULT true,
  tipo character varying NOT NULL DEFAULT 'cocina'::character varying CHECK (tipo::text = ANY (ARRAY['cocina'::character varying, 'directo'::character varying, 'paquete'::character varying]::text[])),
  CONSTRAINT producto_pkey PRIMARY KEY (id_producto),
  CONSTRAINT producto_id_categoria_fkey FOREIGN KEY (id_categoria) REFERENCES public.categoria(id_categoria)
);
CREATE TABLE public.receta (
  id_producto integer NOT NULL,
  id_ingrediente integer NOT NULL,
  cantidad numeric NOT NULL CHECK (cantidad > 0::numeric),
  CONSTRAINT receta_pkey PRIMARY KEY (id_producto, id_ingrediente),
  CONSTRAINT receta_id_producto_fkey FOREIGN KEY (id_producto) REFERENCES public.producto(id_producto),
  CONSTRAINT receta_id_ingrediente_fkey FOREIGN KEY (id_ingrediente) REFERENCES public.ingrediente(id_ingrediente)
);
CREATE TABLE public.componente_combo (
  id_combo integer NOT NULL,
  id_producto_hijo integer NOT NULL,
  cantidad integer NOT NULL DEFAULT 1 CHECK (cantidad > 0),
  CONSTRAINT componente_combo_pkey PRIMARY KEY (id_combo, id_producto_hijo),
  CONSTRAINT componente_combo_id_combo_fkey FOREIGN KEY (id_combo) REFERENCES public.producto(id_producto),
  CONSTRAINT componente_combo_id_producto_hijo_fkey FOREIGN KEY (id_producto_hijo) REFERENCES public.producto(id_producto)
);
CREATE TABLE public.compra (
  id_compra integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_proveedor integer NOT NULL,
  fecha timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  estado character varying NOT NULL DEFAULT 'REGISTRADA'::character varying CHECK (estado::text = ANY (ARRAY['REGISTRADA'::character varying, 'RECIBIDA'::character varying, 'ANULADA'::character varying]::text[])),
  total numeric NOT NULL DEFAULT 0 CHECK (total >= 0::numeric),
  factura character varying,
  CONSTRAINT compra_pkey PRIMARY KEY (id_compra),
  CONSTRAINT compra_id_proveedor_fkey FOREIGN KEY (id_proveedor) REFERENCES public.proveedor(id_proveedor)
);
CREATE TABLE public.detalle_compra (
  id_compra integer NOT NULL,
  id_ingrediente integer NOT NULL,
  cantidad numeric NOT NULL CHECK (cantidad > 0::numeric),
  precio_aplicado numeric NOT NULL CHECK (precio_aplicado >= 0::numeric),
  CONSTRAINT detalle_compra_pkey PRIMARY KEY (id_compra, id_ingrediente),
  CONSTRAINT detalle_compra_id_compra_fkey FOREIGN KEY (id_compra) REFERENCES public.compra(id_compra),
  CONSTRAINT detalle_compra_id_ingrediente_fkey FOREIGN KEY (id_ingrediente) REFERENCES public.ingrediente(id_ingrediente)
);
CREATE TABLE public.movimiento_inventario (
  id_movimiento integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_ingrediente integer NOT NULL,
  tipo character varying NOT NULL CHECK (tipo::text = ANY (ARRAY['ENTRADA'::character varying, 'SALIDA'::character varying, 'AJUSTE'::character varying]::text[])),
  cantidad numeric NOT NULL CHECK (cantidad > 0::numeric),
  fecha timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  motivo character varying NOT NULL,
  CONSTRAINT movimiento_inventario_pkey PRIMARY KEY (id_movimiento),
  CONSTRAINT movimiento_inventario_id_ingrediente_fkey FOREIGN KEY (id_ingrediente) REFERENCES public.ingrediente(id_ingrediente)
);
CREATE TABLE public.venta (
  id_venta integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_mesa integer,
  cliente character varying NOT NULL DEFAULT 'Cliente General'::character varying,
  personas integer NOT NULL DEFAULT 2 CHECK (personas > 0),
  id_usuario integer,
  estado character varying NOT NULL DEFAULT 'Abierta'::character varying CHECK (estado::text = ANY (ARRAY['Abierta'::character varying, 'Pagada'::character varying, 'Anulada'::character varying]::text[])),
  fecha_apertura timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fecha_cierre timestamp without time zone,
  observacion character varying,
  CONSTRAINT venta_pkey PRIMARY KEY (id_venta),
  CONSTRAINT venta_id_mesa_fkey FOREIGN KEY (id_mesa) REFERENCES public.mesa(id_mesa),
  CONSTRAINT venta_id_usuario_fkey FOREIGN KEY (id_usuario) REFERENCES public.usuario(id_usuario)
);
CREATE TABLE public.comanda (
  id_comanda integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_venta integer NOT NULL,
  id_usuario integer,
  estado character varying NOT NULL DEFAULT 'Pendiente'::character varying CHECK (estado::text = ANY (ARRAY['Pendiente'::character varying, 'En preparación'::character varying, 'Lista'::character varying, 'Entregada'::character varying, 'Cerrado'::character varying]::text[])),
  observacion character varying,
  fecha_creacion timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fecha_despachada timestamp without time zone,
  CONSTRAINT comanda_pkey PRIMARY KEY (id_comanda),
  CONSTRAINT comanda_id_venta_fkey FOREIGN KEY (id_venta) REFERENCES public.venta(id_venta),
  CONSTRAINT comanda_id_usuario_fkey FOREIGN KEY (id_usuario) REFERENCES public.usuario(id_usuario)
);
CREATE TABLE public.detalle_comanda (
  id_detalle_comanda integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_comanda integer NOT NULL,
  id_producto integer NOT NULL,
  cantidad integer NOT NULL CHECK (cantidad > 0),
  nota character varying,
  CONSTRAINT detalle_comanda_pkey PRIMARY KEY (id_detalle_comanda),
  CONSTRAINT detalle_comanda_id_comanda_fkey FOREIGN KEY (id_comanda) REFERENCES public.comanda(id_comanda),
  CONSTRAINT detalle_comanda_id_producto_fkey FOREIGN KEY (id_producto) REFERENCES public.producto(id_producto)
);
CREATE TABLE public.factura (
  id_factura integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_venta integer,
  id_mesa integer,
  id_usuario integer NOT NULL,
  cliente character varying NOT NULL DEFAULT 'Cliente General'::character varying,
  fecha_emision timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  subtotal numeric NOT NULL DEFAULT 0 CHECK (subtotal >= 0::numeric),
  descuento numeric NOT NULL DEFAULT 0 CHECK (descuento >= 0::numeric),
  propina numeric NOT NULL DEFAULT 0 CHECK (propina >= 0::numeric),
  total_pagar numeric NOT NULL DEFAULT 0 CHECK (total_pagar >= 0::numeric),
  metodo_pago character varying NOT NULL DEFAULT 'efectivo'::character varying CHECK (metodo_pago::text = ANY (ARRAY['efectivo'::character varying, 'tarjeta'::character varying, 'transferencia'::character varying, 'mixto'::character varying]::text[])),
  monto_efectivo numeric NOT NULL DEFAULT 0 CHECK (monto_efectivo >= 0::numeric),
  monto_tarjeta numeric NOT NULL DEFAULT 0 CHECK (monto_tarjeta >= 0::numeric),
  monto_transferencia numeric NOT NULL DEFAULT 0 CHECK (monto_transferencia >= 0::numeric),
  estado character varying NOT NULL DEFAULT 'Pagada'::character varying CHECK (estado::text = ANY (ARRAY['Pagada'::character varying, 'Pendiente'::character varying, 'Anulada'::character varying]::text[])),
  CONSTRAINT factura_pkey PRIMARY KEY (id_factura),
  CONSTRAINT factura_id_venta_fkey FOREIGN KEY (id_venta) REFERENCES public.venta(id_venta),
  CONSTRAINT factura_id_mesa_fkey FOREIGN KEY (id_mesa) REFERENCES public.mesa(id_mesa),
  CONSTRAINT factura_id_usuario_fkey FOREIGN KEY (id_usuario) REFERENCES public.usuario(id_usuario)
);
CREATE TABLE public.detalle_factura (
  id_detalle_factura integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_factura integer NOT NULL,
  id_producto integer NOT NULL,
  cantidad integer NOT NULL CHECK (cantidad > 0),
  precio_unitario numeric NOT NULL CHECK (precio_unitario >= 0::numeric),
  subtotal numeric NOT NULL DEFAULT 0 CHECK (subtotal >= 0::numeric),
  CONSTRAINT detalle_factura_pkey PRIMARY KEY (id_detalle_factura),
  CONSTRAINT detalle_factura_id_factura_fkey FOREIGN KEY (id_factura) REFERENCES public.factura(id_factura),
  CONSTRAINT detalle_factura_id_producto_fkey FOREIGN KEY (id_producto) REFERENCES public.producto(id_producto)
);
CREATE TABLE public.caja (
  id_caja integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  nombre character varying,
  activo boolean NOT NULL DEFAULT true,
  CONSTRAINT caja_pkey PRIMARY KEY (id_caja)
);
CREATE TABLE public.turno_caja (
  id_turno_caja integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_caja integer NOT NULL,
  id_usuario_apertura integer NOT NULL,
  id_usuario_cierre integer,
  fecha_apertura timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fecha_cierre timestamp without time zone,
  monto_inicial numeric NOT NULL CHECK (monto_inicial >= 0::numeric),
  monto_final numeric CHECK (monto_final IS NULL OR monto_final >= 0::numeric),
  estado character varying NOT NULL DEFAULT 'Abierto'::character varying CHECK (estado::text = ANY (ARRAY['Abierto'::character varying, 'Cerrado'::character varying]::text[])),
  ventas_efectivo numeric NOT NULL DEFAULT 0 CHECK (ventas_efectivo >= 0::numeric),
  ventas_tarjeta numeric NOT NULL DEFAULT 0 CHECK (ventas_tarjeta >= 0::numeric),
  ventas_transferencia numeric NOT NULL DEFAULT 0 CHECK (ventas_transferencia >= 0::numeric),
  total_generado numeric NOT NULL DEFAULT 0 CHECK (total_generado >= 0::numeric),
  egresos_totales numeric NOT NULL DEFAULT 0 CHECK (egresos_totales >= 0::numeric),
  diferencia numeric NOT NULL DEFAULT 0,
  CONSTRAINT turno_caja_pkey PRIMARY KEY (id_turno_caja),
  CONSTRAINT turno_caja_id_caja_fkey FOREIGN KEY (id_caja) REFERENCES public.caja(id_caja),
  CONSTRAINT turno_caja_id_usuario_apertura_fkey FOREIGN KEY (id_usuario_apertura) REFERENCES public.usuario(id_usuario),
  CONSTRAINT turno_caja_id_usuario_cierre_fkey FOREIGN KEY (id_usuario_cierre) REFERENCES public.usuario(id_usuario)
);
CREATE TABLE public.historial_caja (
  id_historial_caja integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_turno_caja integer NOT NULL,
  id_usuario integer NOT NULL,
  id_factura integer,
  metodo_pago character varying NOT NULL CHECK (metodo_pago::text = ANY (ARRAY['efectivo'::character varying, 'tarjeta'::character varying, 'transferencia'::character varying]::text[])),
  tipo_pago character varying NOT NULL CHECK (tipo_pago::text = ANY (ARRAY['ingreso'::character varying, 'egreso'::character varying]::text[])),
  monto numeric NOT NULL CHECK (monto >= 0::numeric),
  descripcion character varying,
  fecha_movimiento timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT historial_caja_pkey PRIMARY KEY (id_historial_caja),
  CONSTRAINT historial_caja_id_turno_caja_fkey FOREIGN KEY (id_turno_caja) REFERENCES public.turno_caja(id_turno_caja),
  CONSTRAINT historial_caja_id_usuario_fkey FOREIGN KEY (id_usuario) REFERENCES public.usuario(id_usuario),
  CONSTRAINT historial_caja_id_factura_fkey FOREIGN KEY (id_factura) REFERENCES public.factura(id_factura)
);
CREATE TABLE public.historial_mesa (
  id_historial_mesa integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_mesa integer NOT NULL,
  id_venta integer,
  id_usuario integer NOT NULL,
  estado character varying NOT NULL CHECK (estado::text = ANY (ARRAY['Libre'::character varying, 'Disponible'::character varying, 'Ocupada'::character varying, 'Reservada'::character varying, 'Pagando'::character varying]::text[])),
  monto numeric CHECK (monto IS NULL OR monto >= 0::numeric),
  motivo character varying,
  fecha_accion timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT historial_mesa_pkey PRIMARY KEY (id_historial_mesa),
  CONSTRAINT historial_mesa_id_mesa_fkey FOREIGN KEY (id_mesa) REFERENCES public.mesa(id_mesa),
  CONSTRAINT historial_mesa_id_venta_fkey FOREIGN KEY (id_venta) REFERENCES public.venta(id_venta),
  CONSTRAINT historial_mesa_id_usuario_fkey FOREIGN KEY (id_usuario) REFERENCES public.usuario(id_usuario)
);
CREATE TABLE public.pago_nomina (
  id_pago_nomina integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_usuario integer NOT NULL,
  id_turno_caja integer,
  monto_base numeric NOT NULL DEFAULT 0 CHECK (monto_base >= 0::numeric),
  bono numeric NOT NULL DEFAULT 0 CHECK (bono >= 0::numeric),
  monto_total numeric NOT NULL DEFAULT 0 CHECK (monto_total >= 0::numeric),
  metodo_pago character varying NOT NULL DEFAULT 'efectivo'::character varying CHECK (metodo_pago::text = ANY (ARRAY['efectivo'::character varying, 'tarjeta'::character varying, 'transferencia'::character varying]::text[])),
  fecha timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT pago_nomina_pkey PRIMARY KEY (id_pago_nomina),
  CONSTRAINT pago_nomina_id_usuario_fkey FOREIGN KEY (id_usuario) REFERENCES public.usuario(id_usuario),
  CONSTRAINT pago_nomina_id_turno_caja_fkey FOREIGN KEY (id_turno_caja) REFERENCES public.turno_caja(id_turno_caja)
);
CREATE TABLE public.ai_conversacion (
  id_conversacion integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_usuario integer,
  titulo character varying NOT NULL DEFAULT 'Nueva conversación'::character varying,
  contexto character varying NOT NULL DEFAULT 'general'::character varying,
  archivada boolean NOT NULL DEFAULT false,
  fecha_creacion timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fecha_actualizacion timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT ai_conversacion_pkey PRIMARY KEY (id_conversacion),
  CONSTRAINT ai_conversacion_id_usuario_fkey FOREIGN KEY (id_usuario) REFERENCES public.usuario(id_usuario)
);
CREATE TABLE public.ai_mensaje (
  id_mensaje integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_conversacion integer NOT NULL,
  rol character varying NOT NULL CHECK (rol::text = ANY (ARRAY['user'::character varying, 'assistant'::character varying, 'system'::character varying]::text[])),
  contenido text NOT NULL,
  tokens_entrada integer,
  tokens_salida integer,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  fecha timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT ai_mensaje_pkey PRIMARY KEY (id_mensaje),
  CONSTRAINT ai_mensaje_id_conversacion_fkey FOREIGN KEY (id_conversacion) REFERENCES public.ai_conversacion(id_conversacion)
);
CREATE TABLE public.ai_analisis (
  id_analisis integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_usuario integer,
  tipo character varying NOT NULL DEFAULT 'general'::character varying,
  titulo character varying NOT NULL,
  resumen text,
  contenido jsonb NOT NULL DEFAULT '{}'::jsonb,
  periodo_inicio date,
  periodo_fin date,
  fecha_creacion timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT ai_analisis_pkey PRIMARY KEY (id_analisis),
  CONSTRAINT ai_analisis_id_usuario_fkey FOREIGN KEY (id_usuario) REFERENCES public.usuario(id_usuario)
);
CREATE TABLE public.reporte (
  id_reporte integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  tipo character varying NOT NULL DEFAULT 'DIARIO'::character varying CHECK (tipo::text = ANY (ARRAY['DIARIO'::character varying, 'SEMANAL'::character varying]::text[])),
  fecha_inicio date NOT NULL,
  fecha_fin date NOT NULL,
  contenido text NOT NULL,
  fecha_creacion timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT reporte_pkey PRIMARY KEY (id_reporte)
);
CREATE TABLE public.configuracion_negocio (
  id integer NOT NULL DEFAULT 1 CHECK (id = 1),
  nombre character varying NOT NULL DEFAULT 'Sabor & Stock'::character varying,
  nit character varying,
  direccion character varying,
  telefono character varying,
  email character varying,
  moneda character varying NOT NULL DEFAULT 'COP'::character varying,
  logo_url character varying,
  actualizado_en timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT configuracion_negocio_pkey PRIMARY KEY (id)
);
CREATE TABLE public.impresora (
  id_impresora integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  nombre character varying NOT NULL UNIQUE,
  tipo character varying NOT NULL DEFAULT 'Red (IP)'::character varying CHECK (tipo::text = ANY (ARRAY['USB'::character varying, 'Red (IP)'::character varying, 'Bluetooth'::character varying]::text[])),
  direccion character varying NOT NULL,
  activa boolean NOT NULL DEFAULT true,
  auto_print boolean NOT NULL DEFAULT true,
  CONSTRAINT impresora_pkey PRIMARY KEY (id_impresora)
);
CREATE TABLE public.ruta_impresion (
  id_ruta integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_categoria integer NOT NULL UNIQUE,
  id_impresora integer,
  CONSTRAINT ruta_impresion_pkey PRIMARY KEY (id_ruta),
  CONSTRAINT ruta_impresion_id_categoria_fkey FOREIGN KEY (id_categoria) REFERENCES public.categoria(id_categoria),
  CONSTRAINT ruta_impresion_id_impresora_fkey FOREIGN KEY (id_impresora) REFERENCES public.impresora(id_impresora)
);
CREATE TABLE public.metodo_pago_config (
  id_metodo integer GENERATED ALWAYS AS IDENTITY NOT NULL,
  nombre character varying NOT NULL,
  tipo character varying NOT NULL CHECK (tipo::text = ANY (ARRAY['efectivo'::character varying, 'tarjeta'::character varying, 'transferencia'::character varying, 'qr'::character varying]::text[])),
  activo boolean NOT NULL DEFAULT true,
  requiere_referencia boolean NOT NULL DEFAULT false,
  cuenta_destino character varying,
  CONSTRAINT metodo_pago_config_pkey PRIMARY KEY (id_metodo)
);
CREATE TABLE public.configuracion_facturacion (
  id integer NOT NULL DEFAULT 1 CHECK (id = 1),
  habilitada boolean NOT NULL DEFAULT false,
  entorno character varying NOT NULL DEFAULT 'pruebas'::character varying CHECK (entorno::text = ANY (ARRAY['pruebas'::character varying, 'produccion'::character varying]::text[])),
  resolucion character varying,
  prefijo character varying,
  rango_inicial integer,
  rango_final integer,
  fecha_inicio date,
  fecha_fin date,
  clave_tecnica character varying,
  software_id character varying,
  api_key character varying,
  certificado_cargado boolean NOT NULL DEFAULT false,
  actualizado_en timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT configuracion_facturacion_pkey PRIMARY KEY (id)
);
CREATE TABLE public.producto_componente (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  id_combo integer NOT NULL,
  id_producto_hijo integer NOT NULL,
  cantidad numeric NOT NULL DEFAULT 1 CHECK (cantidad > 0::numeric),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT producto_componente_pkey PRIMARY KEY (id),
  CONSTRAINT producto_componente_id_combo_fkey FOREIGN KEY (id_combo) REFERENCES public.producto(id_producto),
  CONSTRAINT producto_componente_id_producto_hijo_fkey FOREIGN KEY (id_producto_hijo) REFERENCES public.producto(id_producto)
);
