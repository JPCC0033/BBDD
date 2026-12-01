-- exemple window functions
use nomina;

SELECT e.nombre, 
        d.departamento, 
        e.sueldo, 
        AVG(e.sueldo) OVER(PARTITION BY d.departamento) as promedio_dpto
FROM empleados as e INNER JOIN departamentos as d 
ON e.fk_departamento = d.pk_departamento;

SELECT e.pk_empleado,
        e.nombre, 
        e.sueldo, 
        sum(e.sueldo) OVER(ORDER BY e.sueldo, e.pk_empleado 
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) as acumulado_sueldo
FROM empleados as e;

SELECT nombre, sueldo,
    RANK() OVER(ORDER BY sueldo DESC) AS ranking
    FROM empleados;


-- Ejercicio 14. Windows Functions

-- Utilizando la Base de Datos jardinería:
use jardineria;
SELECT
    TABLE_NAME AS 'Tabla',
    COLUMN_NAME AS 'Campo',
    DATA_TYPE AS 'Tipo',
    CHARACTER_MAXIMUM_LENGTH AS 'Tamano',
    COLUMN_KEY AS 'Claves',
    COLUMN_COMMENT AS 'Comentarios del campo'
    FROM information_schema.COLUMNS
    WHERE TABLE_SCHEMA = 'jardineria';


-- Ejercicio 1: Promedio por partición sin colapsar filas (PARTITION BY)
        -- Muestra de la tabla pago las columnas id_transaccion, fk_cliente, fecha_pago y total, junto con una columna adicional llamada promedio_cliente que calcule el importe 
        -- medio de pago de ese mismo cliente, manteniendo todas las filas originales.
SELECT COLUMN_NAME 
    FROM INFORMATION_SCHEMA.COLUMNS 
    WHERE TABLE_SCHEMA = 'jardineria' 
      AND TABLE_NAME = 'pago'
    ORDER BY ORDINAL_POSITION;

SELECT p.id_transaccion,
        p.fk_cliente,
        p.fecha_pago,
        p.total,
        AVG(p.total) OVER (PARTITION BY p.fk_cliente) as promedio_cliente
        FROM pago as p;
 
-- Ejercicio 2: Acumulado secuencial usando ROWS
        -- Sobre la tabla pago, muestra id_transaccion, fk_cliente, fecha_pago, total y una columna adicional denominada acumulado_rows con el total acumulado de pagos por
        -- cliente, ordenando cada partición por fecha_pago y desempatando por id_transaccion. Utiliza un marco físico (ROWS) desde el inicio de la partición hasta la fila actual.
SELECT p.id_transaccion,
        p.fk_cliente,
        p.fecha_pago,
        p.total,
        SUM(p.total) OVER (
            PARTITION BY p.fk_cliente 
            ORDER BY p.fecha_pago, p.id_transaccion
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) as acumulado_rows
        FROM pago as p;

-- Ejercicio 3: Efecto de RANGE ante empates en el orden
        -- Calcula el mismo acumulado por cliente del ejercicio anterior (columna acumulado_range), pero ordenando cada partición únicamente por fecha_pago y utilizando un marco
        -- lógico (RANGE) desde el inicio de la partición hasta la fila actual. Observa qué ocurre cuando un mismo cliente realiza dos pagos en la misma fecha y explica por qué 
        -- difiere del resultado obtenido en el Ejercicio 2.
SELECT p.id_transaccion,
        p.fk_cliente,
        p.fecha_pago,
        p.total,
        SUM(p.total) OVER (
            PARTITION BY p.fk_cliente 
            ORDER BY p.fecha_pago
            RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) as acumulado_rows
        FROM pago as p;

/*
 El frame ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW inclou totes les files des de l'inici de la partició i comença l'acumulatiu sequencialment mentre que el RANGE BETWEEN 
 UNBOUNDED PRECEDING AND CURRENT ROW considera els registres que tinguin el mateix valor com la mateixa current row i per tant aplica la funció en aquest cas la suma al mateix 
 temps sense acumular-la per fila. Es veu molt clar en el client 4 per exemple. Mentre que en l'exercici 2 hem vist com s'ha anat acumulant el total després de cada pagament en
 l'exercici 3 només veiem el total a l'acumulat tota l'estona perquè tots els pagaments que va fer comparteixen la data de pagament que és la variable que les ordena
*/


-- Ejercicio 4: Promedio móvil global con ROWS
        -- Sobre la tabla pago, muestra id_transaccion, codigo_cliente, fecha_pago, total y una columna promedio_movil_3 que calcule el promedio móvil global del importe (total)
        -- considerando la fila actual y las 2 filas anteriores, según el orden fecha_pago e id_transaccion. Ordena el resultado final por esos mismos campos.
 SELECT p.id_transaccion,
        p.fk_cliente as codi_client,
        p.fecha_pago,
        p.total,
        AVG(p.total) OVER (
            ORDER BY p.fecha_pago, p.id_transaccion
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) as promedio_movil_3
        FROM pago as p
        ORDER BY p.fecha_pago, p.id_transaccion;
       

-- Ejercicio 5: Suma deslizante por grupo (N PRECEDING)
        -- Haz una vista, denominada view_producto_gama, que muestre todos los productos de la tabla producto junto con el nombre de su gama desde la tabla gama.
        -- A partir de esta vista (view_producto_gama), muestra pk_producto, nombre, gama, precio_venta y una columna suma_3_gama con la suma del precio_venta de la fila actual y 
        -- de las 2 filas anteriores dentro de su misma gama, ordenadas de menor a mayor por precio_venta y desempatando por el pk_producto.
SELECT COLUMN_NAME 
    FROM INFORMATION_SCHEMA.COLUMNS 
    WHERE TABLE_SCHEMA = 'jardineria' 
      AND TABLE_NAME = 'producto'
    ORDER BY ORDINAL_POSITION;
SELECT COLUMN_NAME 
    FROM INFORMATION_SCHEMA.COLUMNS 
    WHERE TABLE_SCHEMA = 'jardineria' 
      AND TABLE_NAME = 'gama_producto'
    ORDER BY ORDINAL_POSITION;

CREATE OR REPLACE VIEW view_producto_gama as
    SELECT po.pk_producto,
            po.nombre,
            po.precio_venta,
            gp.gama
        FROM producto as po 
        INNER JOIN gama_producto as gp ON gp.pk_gama = po.fk_gama;

SELECT *,
        SUM(precio_venta) OVER (
            PARTITION BY gama 
            ORDER BY precio_venta, pk_producto
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) as suma_3_gama
    FROM view_producto_gama;
    
-- Ejercicio 6: Ranking dentro de una partición
        -- Sobre la vista view_producto_gama, del ejercicio anterior, muestra: pk_producto, nombre, gama, precio_venta y una columna ranking_precio_gama que asigne una posición de 
        -- ranking sin saltos en caso de empate dentro de cada gama, ordenando los productos de mayor a menor precio_venta
SELECT *,
        RANK() OVER (ORDER BY precio_venta DESC) as ranking_precio_gama
    FROM view_producto_gama

