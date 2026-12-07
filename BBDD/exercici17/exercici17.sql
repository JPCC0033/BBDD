use nomina;

DROP PROCEDURE IF EXISTS aumentar_sueldo;

DELIMITER $$

 CREATE PROCEDURE aumentar_sueldo()
     BEGIN
        DECLARE var_id INT;
        DECLARE var_nombre VARCHAR(50);
        DECLARE var_sueldo DECIMAL(10,2);
        DECLARE var_nuevo_sueldo DECIMAL(10,2);
        DECLARE var_eof INT DEFAULT 0;
        DECLARE cur_empleado CURSOR FOR
            SELECT pk_empleado, nombre, sueldo FROM empleados;
        
        DECLARE CONTINUE HANDLER FOR NOT FOUND SET var_eof = 1;
        
        DROP TEMPORARY TABLE IF EXISTS tmp_cambios_sueldo;
        CREATE TEMPORARY TABLE IF NOT EXISTS tmp_cambios_sueldo (
            pk_empleado INT, empleado VARCHAR(50), sueldo_anterior DECIMAL(10,2), nuevo_sueldo DECIMAL(10,2) );

        OPEN cur_empleado;
            bucle: LOOP
            FETCH cur_empleado INTO var_id, var_nombre, var_sueldo;
            IF var_eof = 1 THEN
            LEAVE bucle;
            END IF;
            SET var_nuevo_sueldo = var_sueldo * 1.1;
            UPDATE empleados SET sueldo = var_nuevo_sueldo WHERE pk_empleado = var_id;
            INSERT INTO tmp_cambios_sueldo (pk_empleado, empleado, sueldo_anterior, nuevo_sueldo) VALUES (var_id, var_nombre, var_sueldo, var_nuevo_sueldo);
            END LOOP bucle;
        CLOSE cur_empleado;

        SELECT pk_empleado,
                empleado AS 'Empleado',
                sueldo_anterior AS 'Sueldo Anterior',
                nuevo_sueldo AS 'Nuevo Sueldo'
            FROM tmp_cambios_sueldo;
    END

DELIMITER ;

CALL aumentar_sueldo();

-- Ejercicio 17. Stored Procedures
-- Utilizando la Base de Datos jardinería:
use jardineria;

-- Ejercicio: Cálculo de bonificación escalonada por empleado (CURSOR + NOT FOUND handler)
    -- Crea un procedimiento almacenado llamado sp_calcular_bonificaciones_empleados que recorra mediante un cursor los empleados que atienden clientes con pagos registrados y
    -- calcule una bonificación escalonada según el importe total cobrado de sus clientes asignados:
        -- 1. Tabla de destino: Crea (si no existe) una tabla permanente llamada bonificacion_empleados con las columnas:
            -- codigo_empleado INT PRIMARY KEY
            -- nombre_completo VARCHAR(160)
            -- total_cobrado DECIMAL(15,2)
            -- porcentaje_bono DECIMAL(5,2)
            -- importe_bono DECIMAL(15,2)

        -- Vacía la tabla antes de cada ejecución para reflejar los datos vigentes.
        -- 2. Cursor: Declara un cursor que obtenga, por cada empleado con pagos asociados a sus clientes (empleado → cliente → pago), su pk_empleado, su nombre_completo y la suma
            -- total cobrada (COALESCE(SUM(p.total), 0)).
        -- 3. Manejador de fin de cursor: Declara una variable de control (v_fin INT DEFAULT 0) y un DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_fin = 1; para salir limpiamente del
            -- bucle LOOP cuando no haya más filas.
        -- 4. Reglas de bonificación (condicionales dentro del bucle):
            -- Si total_cobrado es mayor que 50000: porcentaje_bono = 5.00 (5 %).
            -- Si total_cobrado está entre 20000 y 50000 (inclusive): porcentaje_bono = 3.00 (3%).
            -- Si total_cobrado es menor que 20000: porcentaje_bono = 1.00 (1%).
            -- Calcula importe_bono = ROUND(total_cobrado * (porcentaje_bono / 100), 2) e inserta el registro en la tabla bonificacion_empleados.

    -- Puntos clave:
        -- Orden de declaraciones en BEGIN ... END:
            -- En MySQL, las variables (DECLARE v_...), el CURSOR y el HANDLER deben declararse antes de cualquier sentencia ejecutable (CREATE TABLE, TRUNCATE, OPEN, IF, etc.).
                -- Este es uno de los errores de sintaxis más habituales.
        -- Comprobación de v_fin justo después de FETCH: 
            -- Tras FETCH, cuando no quedan más filas, el handler pone v_fin = 1; Comprobarlo inmediatamente con IF v_fin = 1 THEN LEAVE ... END IF;
                -- evita procesar la última fila por duplicado.
        -- Cierre del cursor:
            -- Recordar cerrar siempre CLOSE cur_empleados; al terminar.

DROP PROCEDURE IF EXISTS sp_calcular_bonificaciones_empleados;

DELIMITER $$

CREATE PROCEDURE sp_calcular_bonificaciones_empleados()
    BEGIN
        DECLARE v_pk_empleado INT;
        DECLARE v_nombre_completo VARCHAR(160);
        DECLARE v_total_cobrado DECIMAL(15,2);
        DECLARE v_porcentaje_bono DECIMAL(5,2);
        DECLARE v_importe_bono DECIMAL(15,2);
        DECLARE v_fin INT DEFAULT 0;

        DECLARE cur_empleados CURSOR FOR
            SELECT e.pk_empleado,
                CONCAT_WS(' ', e.nombre, e.apellido1, e.apellido2) as nombre_completo,
                COALESCE(SUM(p.total), 0) as total_cobrado
            FROM empleado e
            INNER JOIN cliente c ON e.pk_empleado = c.fk_representante_ventas
            INNER JOIN pago p ON c.pk_cliente = p.fk_cliente
            GROUP BY e.pk_empleado, e.nombre, e.apellido1, e.apellido2;

        DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_fin = 1;

        DROP TEMPORARY TABLE IF EXISTS bonificacion_empleados;
        CREATE TABLE IF NOT EXISTS bonificacion_empleados (
            codigo_empleado INT PRIMARY KEY,
            nombre_completo VARCHAR(160),
            total_cobrado DECIMAL(15,2),
            porcentaje_bono DECIMAL(5,2),
            importe_bono DECIMAL(15,2)
        );

        TRUNCATE TABLE bonificacion_empleados;

        OPEN cur_empleados;

            bucle_empleados: LOOP
                FETCH cur_empleados INTO v_pk_empleado, v_nombre_completo, v_total_cobrado;

                IF v_fin = 1 THEN
                    LEAVE bucle_empleados;
                END IF;

                IF v_total_cobrado > 50000 THEN
                    SET v_porcentaje_bono = 5.00;
                ELSEIF v_total_cobrado BETWEEN 20000 AND 50000 THEN
                    SET v_porcentaje_bono = 3.00;
                ELSE
                    SET v_porcentaje_bono = 1.00;
                END IF;

                SET v_importe_bono = ROUND(v_total_cobrado * (v_porcentaje_bono / 100), 2);

                INSERT INTO bonificacion_empleados (
                    codigo_empleado,
                    nombre_completo,
                    total_cobrado,
                    porcentaje_bono,
                    importe_bono
                )
                VALUES (
                    v_pk_empleado,
                    v_nombre_completo,
                    v_total_cobrado,
                    v_porcentaje_bono,
                    v_importe_bono
                );

            END LOOP bucle_empleados;

        CLOSE cur_empleados;

        SELECT * FROM bonificacion_empleados ORDER BY total_cobrado DESC;

    END

DELIMITER ;

CALL sp_calcular_bonificaciones_empleados();
