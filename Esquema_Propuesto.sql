-- =====================================================================
-- 001_esquema_base.sql  |  PostgreSQL 16+  |  Proyecto Integrador BD I
-- Convertido desde el volcado de Supabase. Ejecutable sobre BD vacía.
-- Marcas: [CAMBIO] = diferencia respecto al original
--         [SUPUESTO] = valor asumido que el grupo debe confirmar
-- =====================================================================
BEGIN;

-- [CAMBIO] Se usa IDENTITY (estándar SQL) en vez de sequences manuales.

CREATE TABLE unidad_medida (
  id_unidad   integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nombre      varchar(50)  NOT NULL UNIQUE,
  abreviatura varchar(10)  NOT NULL UNIQUE,
  descripcion varchar(200),
  activo      boolean      NOT NULL DEFAULT true
);

CREATE TABLE categoria (
  id_categoria integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nombre       varchar(80)  NOT NULL UNIQUE,
  descripcion  varchar(200),
  activo       boolean      NOT NULL DEFAULT true
);

CREATE TABLE proveedor (
  id_proveedor integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  documento    varchar(30)  NOT NULL UNIQUE,
  nombre       varchar(120) NOT NULL,
  telefono     varchar(30),
  correo       varchar(120),
  direccion    varchar(200),
  activo       boolean      NOT NULL DEFAULT true
);

CREATE TABLE seccion (
  id_seccion integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nombre     varchar(80) NOT NULL UNIQUE
);

CREATE TABLE caja (
  id_caja integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nombre  varchar(80),
  activo  boolean NOT NULL DEFAULT true          -- [CAMBIO] antes admitía NULL
);

-- [CAMBIO] Se elimina auth_id -> auth.users (esquema exclusivo de Supabase).
--          La autenticación pasa a la aplicación: se guarda solo un HASH.
-- [CAMBIO] El DEFAULT de rol estaba corrupto ('''Caja''::character varying'...).
CREATE TABLE usuario (
  id_usuario      integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nombre          varchar(120) NOT NULL,
  cedula          varchar(20)  NOT NULL UNIQUE,   -- DATO PERSONAL
  telefono        varchar(30),                    -- DATO PERSONAL
  correo          varchar(120) NOT NULL UNIQUE,   -- DATO PERSONAL
  contrasena_hash varchar(255) NOT NULL,          -- nunca texto plano
  rol             varchar(20)  NOT NULL DEFAULT 'Caja',
  fecha_inicio    timestamptz  NOT NULL DEFAULT now(),
  activo          boolean      NOT NULL DEFAULT true,
  -- [SUPUESTO] roles de la aplicación
  CONSTRAINT ck_usuario_rol CHECK (rol IN ('Administrador','Caja','Mesero'))
);

CREATE TABLE ingrediente (
  id_ingrediente    integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  codigo            varchar(30)  NOT NULL UNIQUE,
  nombre            varchar(120) NOT NULL,
  id_unidad         integer      NOT NULL REFERENCES unidad_medida(id_unidad) ON DELETE RESTRICT,
  stock             numeric(12,3) NOT NULL DEFAULT 0 CHECK (stock >= 0),
  stock_minimo      numeric(12,3) NOT NULL DEFAULT 0 CHECK (stock_minimo >= 0),
  precio_referencia numeric(12,2) NOT NULL DEFAULT 0 CHECK (precio_referencia >= 0),
  activo            boolean      NOT NULL DEFAULT true
);

CREATE TABLE producto (
  id_producto  integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  codigo       varchar(30)  NOT NULL UNIQUE,
  nombre       varchar(120) NOT NULL,
  id_categoria integer      NOT NULL REFERENCES categoria(id_categoria) ON DELETE RESTRICT,
  precio_venta numeric(12,2) NOT NULL CHECK (precio_venta >= 0),
  descripcion  varchar(300),
  activo       boolean      NOT NULL DEFAULT true
);

CREATE TABLE receta (
  id_producto    integer NOT NULL REFERENCES producto(id_producto)       ON DELETE CASCADE,
  id_ingrediente integer NOT NULL REFERENCES ingrediente(id_ingrediente) ON DELETE RESTRICT,
  cantidad       numeric(12,3) NOT NULL CHECK (cantidad > 0),
  PRIMARY KEY (id_producto, id_ingrediente)
);

CREATE TABLE compra (
  id_compra    integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_proveedor integer NOT NULL REFERENCES proveedor(id_proveedor) ON DELETE RESTRICT,
  fecha        timestamptz NOT NULL DEFAULT now(),
  estado       varchar(15) NOT NULL DEFAULT 'REGISTRADA'
               CHECK (estado IN ('REGISTRADA','RECIBIDA','ANULADA')),
  total        numeric(14,2) NOT NULL DEFAULT 0 CHECK (total >= 0)
);

CREATE TABLE detalle_compra (
  id_compra       integer NOT NULL REFERENCES compra(id_compra)           ON DELETE CASCADE,
  id_ingrediente  integer NOT NULL REFERENCES ingrediente(id_ingrediente) ON DELETE RESTRICT,
  cantidad        numeric(12,3) NOT NULL CHECK (cantidad > 0),
  precio_aplicado numeric(12,2) NOT NULL CHECK (precio_aplicado >= 0),
  PRIMARY KEY (id_compra, id_ingrediente)
);

CREATE TABLE movimiento_inventario (
  id_movimiento  integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_ingrediente integer NOT NULL REFERENCES ingrediente(id_ingrediente) ON DELETE RESTRICT,
  tipo           varchar(10) NOT NULL CHECK (tipo IN ('ENTRADA','SALIDA','AJUSTE')),
  cantidad       numeric(12,3) NOT NULL CHECK (cantidad > 0),
  fecha          timestamptz NOT NULL DEFAULT now(),
  motivo         varchar(200) NOT NULL
);

CREATE TABLE mesa (
  id_mesa    integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  numero     integer NOT NULL UNIQUE,
  estado     varchar(15) NOT NULL DEFAULT 'Libre',
  id_seccion integer NOT NULL REFERENCES seccion(id_seccion) ON DELETE RESTRICT,
  id_usuario integer REFERENCES usuario(id_usuario) ON DELETE SET NULL,
  -- [SUPUESTO] estados de mesa
  CONSTRAINT ck_mesa_estado CHECK (estado IN ('Libre','Ocupada','Reservada'))
);

CREATE TABLE comanda (
  id_comanda     integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_mesa        integer REFERENCES mesa(id_mesa)       ON DELETE RESTRICT,
  id_usuario     integer REFERENCES usuario(id_usuario) ON DELETE RESTRICT,
  estado         varchar(15) NOT NULL DEFAULT 'Abierto',
  observacion    varchar(300),
  fecha_creacion timestamptz NOT NULL DEFAULT now(),
  -- [SUPUESTO] estados de comanda
  CONSTRAINT ck_comanda_estado CHECK (estado IN ('Abierto','Cerrado','Anulado'))
);

CREATE TABLE detalle_comanda (
  id_detalle_comanda integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_comanda  integer NOT NULL REFERENCES comanda(id_comanda)   ON DELETE CASCADE,
  id_producto integer NOT NULL REFERENCES producto(id_producto) ON DELETE RESTRICT,
  cantidad    integer NOT NULL CHECK (cantidad > 0),
  nota        varchar(200)
);

-- [CAMBIO] Se agrega id_comanda (UNIQUE): la factura sabe qué comanda cobra.
--          Antes solo apuntaba a la mesa y no se podía rastrear el origen.
-- [CAMBIO] CHECK de coherencia: total_pagar = subtotal + propina.
CREATE TABLE factura (
  id_factura    integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_comanda    integer UNIQUE REFERENCES comanda(id_comanda) ON DELETE RESTRICT,
  id_mesa       integer NOT NULL REFERENCES mesa(id_mesa)       ON DELETE RESTRICT,
  id_usuario    integer NOT NULL REFERENCES usuario(id_usuario) ON DELETE RESTRICT,
  fecha_emision timestamptz NOT NULL DEFAULT now(),
  subtotal      numeric(14,2) NOT NULL DEFAULT 0 CHECK (subtotal >= 0),
  propina       numeric(14,2) NOT NULL DEFAULT 0 CHECK (propina >= 0),
  total_pagar   numeric(14,2) NOT NULL DEFAULT 0 CHECK (total_pagar >= 0),
  CONSTRAINT ck_factura_total CHECK (total_pagar = subtotal + propina)
);

-- [CAMBIO] CHECK subtotal = cantidad * precio_unitario.
--          (precio_unitario se conserva a propósito: es un hecho HISTÓRICO,
--           excepción justificada de normalización.)
CREATE TABLE detalle_factura (
  id_detalle_factura integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_factura      integer NOT NULL REFERENCES factura(id_factura)   ON DELETE CASCADE,
  id_producto     integer NOT NULL REFERENCES producto(id_producto) ON DELETE RESTRICT,
  cantidad        integer NOT NULL CHECK (cantidad > 0),
  precio_unitario numeric(12,2) NOT NULL CHECK (precio_unitario >= 0),
  subtotal        numeric(14,2) NOT NULL DEFAULT 0 CHECK (subtotal >= 0),
  CONSTRAINT ck_detfac_subtotal CHECK (subtotal = cantidad * precio_unitario)
);

-- [CAMBIO] CHECK que liga estado con fecha/monto/usuario de cierre.
CREATE TABLE turno_caja (
  id_turno_caja       integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_caja             integer NOT NULL REFERENCES caja(id_caja)       ON DELETE RESTRICT,
  id_usuario_apertura integer NOT NULL REFERENCES usuario(id_usuario) ON DELETE RESTRICT,
  id_usuario_cierre   integer REFERENCES usuario(id_usuario)          ON DELETE RESTRICT,
  fecha_apertura      timestamptz NOT NULL DEFAULT now(),
  fecha_cierre        timestamptz,
  monto_inicial       numeric(14,2) NOT NULL CHECK (monto_inicial >= 0),
  monto_final         numeric(14,2) CHECK (monto_final IS NULL OR monto_final >= 0),
  estado              varchar(10) NOT NULL DEFAULT 'Abierto',
  CONSTRAINT ck_turno_estado CHECK (estado IN ('Abierto','Cerrado')),
  CONSTRAINT ck_turno_fechas CHECK (fecha_cierre IS NULL OR fecha_cierre >= fecha_apertura),
  CONSTRAINT ck_turno_coherencia CHECK (
    (estado = 'Abierto' AND fecha_cierre IS NULL AND monto_final IS NULL AND id_usuario_cierre IS NULL)
 OR (estado = 'Cerrado' AND fecha_cierre IS NOT NULL AND monto_final IS NOT NULL AND id_usuario_cierre IS NOT NULL)
  )
);
-- [CAMBIO] Regla de negocio: una caja no puede tener dos turnos abiertos.
CREATE UNIQUE INDEX uq_turno_abierto_por_caja ON turno_caja(id_caja) WHERE estado = 'Abierto';

CREATE TABLE historial_caja (
  id_historial_caja integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_turno_caja    integer NOT NULL REFERENCES turno_caja(id_turno_caja) ON DELETE RESTRICT,
  id_usuario       integer NOT NULL REFERENCES usuario(id_usuario)       ON DELETE RESTRICT,
  id_factura       integer REFERENCES factura(id_factura)                ON DELETE RESTRICT,
  metodo_pago      varchar(20) NOT NULL,
  tipo_pago        varchar(20) NOT NULL,
  monto            numeric(14,2) NOT NULL CHECK (monto >= 0),
  descripcion      varchar(200),
  fecha_movimiento timestamptz NOT NULL DEFAULT now(),
  -- [SUPUESTO] valores permitidos; ajustar a lo que use la app
  CONSTRAINT ck_hc_metodo CHECK (metodo_pago IN ('Efectivo','Tarjeta','Transferencia')),
  CONSTRAINT ck_hc_tipo   CHECK (tipo_pago   IN ('Ingreso','Egreso'))
);

CREATE TABLE historial_mesa (
  id_historial_mesa integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_mesa      integer NOT NULL REFERENCES mesa(id_mesa)       ON DELETE RESTRICT,
  id_comanda   integer REFERENCES comanda(id_comanda)          ON DELETE RESTRICT,
  id_usuario   integer NOT NULL REFERENCES usuario(id_usuario) ON DELETE RESTRICT,
  estado       varchar(15) NOT NULL,
  monto        numeric(14,2) CHECK (monto IS NULL OR monto >= 0),
  motivo       varchar(200),
  fecha_accion timestamptz NOT NULL DEFAULT now()
);

-- [CAMBIO] Índices sobre claves foráneas (PostgreSQL NO los crea solo).
CREATE INDEX ix_ingrediente_unidad   ON ingrediente(id_unidad);
CREATE INDEX ix_producto_categoria   ON producto(id_categoria);
CREATE INDEX ix_receta_ingrediente   ON receta(id_ingrediente);
CREATE INDEX ix_compra_proveedor     ON compra(id_proveedor);
CREATE INDEX ix_detcompra_ingred     ON detalle_compra(id_ingrediente);
CREATE INDEX ix_movinv_ingrediente   ON movimiento_inventario(id_ingrediente, fecha);
CREATE INDEX ix_mesa_seccion         ON mesa(id_seccion);
CREATE INDEX ix_comanda_mesa         ON comanda(id_mesa);
CREATE INDEX ix_comanda_usuario      ON comanda(id_usuario);
CREATE INDEX ix_detcomanda_comanda   ON detalle_comanda(id_comanda);
CREATE INDEX ix_detcomanda_producto  ON detalle_comanda(id_producto);
CREATE INDEX ix_factura_mesa         ON factura(id_mesa);
CREATE INDEX ix_factura_usuario      ON factura(id_usuario);
CREATE INDEX ix_factura_fecha        ON factura(fecha_emision);
CREATE INDEX ix_detfac_factura       ON detalle_factura(id_factura);
CREATE INDEX ix_detfac_producto      ON detalle_factura(id_producto);
CREATE INDEX ix_hcaja_turno          ON historial_caja(id_turno_caja);
CREATE INDEX ix_hcaja_factura        ON historial_caja(id_factura);
CREATE INDEX ix_hmesa_mesa           ON historial_mesa(id_mesa, fecha_accion);

COMMIT;
