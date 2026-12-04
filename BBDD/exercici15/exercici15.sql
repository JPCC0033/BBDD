use jardineria;
DROP FUNCTION IF EXISTS total_renglon;
DROP FUNCTION IF EXISTS numero_productos_gama;



DELIMITER $$
    CREATE FUNCTION total_renglon(cant INT, precio DECIMAL(8,2), iva DECIMAL(8,2))
        RETURNS DECIMAL(8,2) UNSIGNED
        DETERMINISTIC
        NO SQL
        BEGIN
        DECLARE total DECIMAL(8,2) UNSIGNED;
        SET total = (cant * precio) * (1 + iva);
        RETURN total;
    END
DELIMITER ;

SELECT d.numero_linea, d. fk_pedido, d.fk_producto, p.nombre as producto,
        d.cantidad, d.precio_unidad, 0.21 as iva,
        total_renglon(d.cantidad, d.precio_unidad, 0.21) as subtotal
    FROM producto as p JOIN detalle_pedido as d
    ON p.pk_producto = d.fk_producto;

DELIMITER $$
    CREATE FUNCTION numero_productos_gama(id_gama INT)
        RETURNS INT UNSIGNED
        DETERMINISTIC
        READS SQL DATA
        BEGIN
        DECLARE numero_productos INT;
        SELECT COUNT(pk_producto) INTO numero_productos
        FROM producto
        WHERE producto.fk_gama = id_gama;
        RETURN numero_productos;
    END
DELIMITER ;

SELECT pk_producto,
        nombre AS producto,
        fk_gama,
        numero_productos_gama(fk_gama) as productos_gama
    FROM producto;

SELECT * FROM gama_producto;

SELECT numero_productos_gama(2);

SELECT p.pk_producto,
        p.nombre,
        p.fk_gama,
        g.gama,
        numero_productos_gama(p.fk_gama)
    FROM producto as p
    INNER JOIN gama_producto as g ON g.pk_gama = p.fk_gama;


-- Ejercicio 15. Funciones y Stored Procedures
-- Usando la Base de Datos nomina:
use nomina;
DROP FUNCTION IF EXISTS nombre_resumido;
DROP FUNCTION IF EXISTS fx_bonos_mes;

-- Ejercicio 1. Función: fx_nombre_resumido
    -- Crear una función UDF llamada nombre_resumido que reciba como parámetros un nombre y un apellido y retorne un nombre en formato inicial de nombre + "." + apellido en mayúsculas. Ejemplo: M. RODRIGUEZ.
        -- Probar la función con una consulta basada en la tabla empleado. La consulta deberá mostrar el pk_empleado, el nombre resumido (proveniente de la función) además de sus nombres y apellidos y estar ordenadas por su apellido.
-- 1. Creació de la funció
DELIMITER $$

    CREATE FUNCTION nombre_resumido (
            nombre VARCHAR(100),
            apellido VARCHAR(100)
        )
        RETURNS VARCHAR(105)
        DETERMINISTIC
        BEGIN
            DECLARE resultado VARCHAR(105);    
            SET resultado = CONCAT(UPPER(LEFT(LTRIM(nombre), 1)), '. ', UPPER(LTRIM(apellido)));
            RETURN resultado;
        END

DELIMITER ;


-- 2. Consulta de prova sobre la taula empleado
SELECT pk_empleado,
        nombre_resumido(nombre, apellido) AS nombre_resumido,
        nombre,
        apellido
    FROM empleados
    ORDER BY apellido;


-- Ejercicio 2. Función: fx_bonos_mes
    -- 1. Crea una función llamado fx_bonos_mes que reciba como parámetros: un mes (entre 1 y 12), la fecha de nacimiento, la fecha de contratación y el sueldo de un empleado.
        -- o Si el empleado cumple años ese mes, entonces tendrá un bono de 500€
        -- o Si el empleado cumple años en la empresa ese mes, entonces tendrá un bono del 10% de su sueldo.
DELIMITER $$

    CREATE FUNCTION fx_bonos_mes (
            p_mes INT,
            p_fecha_nacimiento DATE,
            p_fecha_contratacion DATE,
            p_sueldo DECIMAL(10, 2)
        )
        RETURNS DECIMAL(10, 2)
        DETERMINISTIC
        BEGIN
            DECLARE bono_total DECIMAL(10, 2) DEFAULT 0;

            IF MONTH(p_fecha_nacimiento) = p_mes THEN
                SET bono_total = bono_total + 500;
            END IF;

            IF MONTH(p_fecha_contratacion) = p_mes THEN
                SET bono_total = bono_total + (p_sueldo * 0.10);
            END IF;

            RETURN bono_total;
        END 

DELIMITER ;

-- 2. Probar la función creando una consulta basada en la tabla empleado.
    -- La consulta deberá mostrar el código del empleado, su nombre y apellidos concatenados, el mes actual, el sueldo, la fecha de contratación y la de nacimiento además del bono a cobrar y estar ordenada por el Bono de forma descendente.
SELECT pk_empleado as codigo_empleado,
        CONCAT(nombre, ' ', apellido) as nombre_completo,
        MONTH(CURDATE()) as mes_actual,
        sueldo,
        fecha_contrato,
        fecha_nacimiento,
        fx_bonos_mes(MONTH(CURDATE()), fecha_nacimiento, fecha_contrato, sueldo) as bono
    FROM empleados
    ORDER BY bono DESC;

-- 3. Guarda la consulta como una vista llamada vista_bonos_del_mes.
DROP VIEW IF EXISTS vista_bonos_del_mes;

CREATE VIEW vista_bonos_del_mes AS
    SELECT pk_empleado as codigo_empleado,
            CONCAT(nombre, ' ', apellido) as nombre_completo,
            MONTH(CURDATE()) as mes_actual,
            sueldo,
            fecha_contrato,
            fecha_nacimiento,
            fx_bonos_mes(MONTH(CURDATE()), fecha_nacimiento, fecha_contrato, sueldo) as bono
        FROM empleados
        ORDER BY bono DESC;

SELECT * FROM vista_bonos_del_mes;
-- Utilizando la Base de Datos jardinería:
use jardineria;
DROP PROCEDURE IF EXISTS sp_mayor_limite_credito;

-- Ejercicio 3: Stored Procedure sp_mayor_limite_credito(IN lc)
    -- Crea un Stored Procedure que devuelva el nombre de los clientes con un límite de Crédito superior al argumento lc del Stored Procedure.

DELIMITER $$

    CREATE PROCEDURE IF NOT EXISTS sp_mayor_limite_credito(IN lc DECIMAL(15,2))
        BEGIN
            SELECT nombre_cliente
            FROM cliente
            WHERE limite_credito > lc;
        END

DELIMITER ;

CALL sp_mayor_limite_credito(33000);