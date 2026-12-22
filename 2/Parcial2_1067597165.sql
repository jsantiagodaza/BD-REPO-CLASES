--1067597165
--1
--t1<-(selecion)fecha!='2026-05-06'(prestamo)
--t2<-lector(Reunion_izquierda)t1

--2
--pueden ser null o colocarle un valor minimo para los productos 


--3
Delete from lector where id_lector=1;
references table lector on delete cascade;
--para que se puede eliminar el lector y el prestamo

--4
alter table catalogo update (cod_titulo=Co1) set Otronombre;
alter table catalogo add constraint catalogo_titulo_unicio unique(titulo);
--se actualiza uno de los nombres antes de aañadir el nuevo requerimiento

--5
--(a) solo muestra 2 tuplas ya que solo muestra A,B ya que se repiten y se anula

--(b) solo mostraria E4 ya que es lo que queda despues de la resta con
--el codigo de prestamo_ejemplar

--(c) 0 ya que al momento de hacer la reunion no hay columnas iguales 
--no se puede

--6
--(a) 
--T1<- (selecion)sala=B(ejemplares)
--T2<- (Proyeccion) nombre(T1)

--(b)
--T1<-(selecion)sala=A(ejemplar)
--T2<-prestamos_ejemplar(reunion)T1
--T3<-prestamos(reunion)T2

--7
--no funciona ya que borra los nombres y borraria los
--nombres de personas que tiene el mismo nombre

--T1<-(Pi)id-lector(lector(Reunion)prestamos)
--T2<-id_lecto(lector)-T1
--(pi)nombre(T2)

--8
create table taller(
	codigo_taller integer primary key,
	titulo varchar(60) unique,
	cupo integer 
		constraint cupo_positivo check (cupo>0),
	gratuito boolean 
)

create table inscripcion(
	identificacion integer primary key,
	fecha date 
		constraint fecha_no_igual check(fecha>fecha),
	id_cliente integer unique,
	codigo_taller integer references taller on delete restrict
)

--9
create table socio(
	id_socio integer primary key,
	documento varchar(20) unique,
	nombre varchar(60) not null,
	saldo numeric(10,2) not null
		constraint saldo_positivo check (saldo>0),
	id_sala char(1) not null
		references sala on delete restrict
)
-- el doble presicion no sirve ya que ese no es un variable de sql
--	el eliminar tiene que ser restrict ya que no quieres borrarlos
-- y que el saldo no podria tener cualquier valor 