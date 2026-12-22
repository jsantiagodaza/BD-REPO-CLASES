
select * 
	from libro 
--10
create function anio_de(p int) returns int as $$
declare a int;
Begin 
	select anio into a from libro where id_libro=p;
	if not found then
		raise exception 'no hay ningun libro con el numero %', p
		using hint='los que hay son de 10 al 15';
	end if;
	return a;
end; $$ Language plpgsql;


select anio_de(10);

-- Ventana A                                   -- Ventana B
BEGIN ISOLATION LEVEL REPEATABLE READ;
SELECT multa FROM socio WHERE id_socio = 2;    -- 2000
                                               UPDATE socio SET multa = multa + 500 WHERE id_socio = 2;
                                               -- (autoconfirma)
SELECT multa FROM socio WHERE id_socio = 2;    -- sigue 2000
UPDATE socio SET multa = multa + 100 WHERE id_socio = 2;
-- ERROR: could not serialize access (40001)
COMMIT;   -- contesta ROLLBACK

select * from socio;

CREATE FUNCTION tope_de_prestamos() RETURNS trigger AS $$
DECLARE cuantos int;
BEGIN
  SELECT count(*) INTO cuantos FROM prestamo
  WHERE id_socio = NEW.id_socio AND NOT devuelto;
  IF cuantos > 2 THEN
    RAISE EXCEPTION 'el socio % ya tiene % libros sin devolver y el tope son 2',
      NEW.id_socio, cuantos;
  END IF;
  RETURN NULL;   -- en AFTER se ignora
END; $$ LANGUAGE plpgsql;

CREATE TRIGGER t_tope AFTER INSERT ON prestamo
FOR EACH ROW EXECUTE FUNCTION tope_de_prestamos();