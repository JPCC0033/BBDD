-- Ejercicio 16. Stored Procedures
-- Utilizando la Base de Datos nomina:
use nomina; 

-- Ejercicio 1. Stored Procedure: sp_empleados_departamento
    -- Crear un Stored Procedure al cual se le envíe como parámetro de entrada el pk_departamento y que devuelva los empleados que trabajan en el mismo:
        -- Campos a devolver: pk_empleado, nombre_completo, fk_departamento, nombre departamento
        -- Si el departamento no existe, que devuelva el mensaje: 'El departamento no existe'
        -- Si no hay empleados en el departamento, que devuelva el mensaje: 'El departamento no tiene empleados'
DROP PROCEDURE IF EXISTS sp_empleados_departamento;

DELIMITER $$

    CREATE PROCEDURE sp_empleados_departamento(IN guessed_departamento INT)
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM departamentos WHERE pk_departamento = guessed_departamento) THEN
                SELECT 'El departamento no existe' as mensaje;

            ELSEIF NOT EXISTS (SELECT 1 FROM empleados WHERE fk_departamento = guessed_departamento) THEN
                SELECT 'El departamento no tiene empleados' as mensaje;

            ELSE
                SELECT 
                    e.pk_empleado,
                    CONCAT(e.nombre, ' ', e.apellido) AS nombre_completo,
                    e.fk_departamento,
                    d.departamento
                FROM empleados e
                INNER JOIN departamentos d ON e.fk_departamento = d.pk_departamento
                WHERE e.fk_departamento = guessed_departamento;
            END IF;
        END

DELIMITER ;

CALL sp_empleados_departamento(3);
   
   
-- Utilizando la Base de Datos jardinería:
use jardineria;

-- Ejercicio 2: Clasificación del nivel de stock de un producto (IF / ELSEIF / ELSE)
    -- Crea un Stored Procedure al cual denominarás sp_clasificar_stock_producto que reciba como parámetro de entrada codigo_producto y devuelva mediante 
        -- un parámetro de salida estado_stock el nivel de inventario del producto:
            -- Si cantidad_en_stock es menor o igual a 0: 'Sin stock'.
            -- Si cantidad_en_stock está entre 1 y 15 (ambos inclusive): 'Stock bajo'.
            -- Si cantidad_en_stock es mayor que 15: 'Stock disponible'.
            -- Si el código de producto no existe en la tabla producto: 'Producto no encontrado'.
DROP PROCEDURE IF EXISTS sp_clasificar_stock_producto;

DELIMITER $$


    CREATE PROCEDURE sp_clasificar_stock_producto(
        IN guessed_producto VARCHAR(15),
        OUT estado_stock VARCHAR(30)
    )
        BEGIN
            DECLARE v_stock INT;

            SELECT cantidad_en_stock INTO v_stock
            FROM producto
            WHERE codigo_producto = guessed_producto;

            IF v_stock IS NULL THEN
                SET estado_stock = 'Producto no encontrado';
            ELSEIF v_stock <= 0 THEN
                SET estado_stock = 'Sin stock';
            ELSEIF v_stock BETWEEN 1 AND 15 THEN
                SET estado_stock = 'Stock bajo';
            ELSE
                SET estado_stock = 'Stock disponible';
            END IF;
        END

DELIMITER ;

CALL sp_clasificar_stock_producto("22225",@estado_stock);
SELECT @estado_stock;

-- Ejercicio 3: Categorización del volumen de pagos de un cliente (CASE)
    -- Crea un Stored Procedure al cual llamarás sp_evaluar_cliente_pagos que reciba el parámetro codigo_cliente y muestre un mensaje (SELECT) con el nombre del cliente, 
        -- el total acumulado pagado en la tabla pago (usando 0 si no tiene pagos registrados) y su categoría según el importe total acumulado:
            -- Menor de 1000: 'Cliente inicial'
            -- De 1000 a 10000 (inclusive): 'Cliente habitual'
            -- Mayor de 10000: 'Cliente VIP'
            -- Utiliza una estructura CASE para asignar la categoría.
DROP PROCEDURE IF EXISTS sp_evaluar_cliente_pagos;

DELIMITER $$

    CREATE PROCEDURE sp_evaluar_cliente_pagos(IN p_codigo_cliente INT)
        BEGIN
            DECLARE v_nombre VARCHAR(50);
            DECLARE v_total DECIMAL(15,2);
            DECLARE v_categoria VARCHAR(30);

            SET v_nombre = (SELECT nombre_cliente 
                            FROM cliente 
                            WHERE pk_cliente = p_codigo_cliente);

            SET v_total = IFNULL((SELECT SUM(total) 
                                  FROM pago 
                                  WHERE fk_cliente = p_codigo_cliente), 0);

            CASE
                WHEN v_total < 1000 THEN
                    SET v_categoria = 'Cliente inicial';
                WHEN v_total BETWEEN 1000 AND 10000 THEN
                    SET v_categoria = 'Cliente habitual';
                ELSE
                    SET v_categoria = 'Cliente VIP';
            END CASE;

            SELECT 
                v_nombre AS nombre_cliente,
                v_total AS total_pagado,
                v_categoria AS categoria;
        END

DELIMITER ;

CALL sp_evaluar_cliente_pagos(23);

-- Ejercicio 4: Generación de calendario y detección de fechas sin pedidos (REPEAT, tabla permanente y TEMPORARY TABLE)
    -- Crea un Stored Procedure llamado sp_generar_fechas_sin_pedidos que reciba como parámetro de entrada anio y realice las siguientes acciones:
        -- 1. Crear una tabla permanente de calendario llamada calendario_fechas con una columna fecha tipo DATE como clave primaria (PRIMARY KEY). 
            -- Esta tabla debe conservar las fechas de distintos años que se vayan cargando en ejecuciones sucesivas.
        -- 2. Comprobación de pedidos: Verificar si existen registros en la tabla pedido correspondientes al año anio: (YEAR(fecha_pedido) = anio).
        -- 3. Rellenar el año haciendo uso de un bucle REPEAT: Si hay pedidos en ese año, inserta todas las fechas desde el 1 de enero hasta el 31 de diciembre del anio recibido, usando
            -- un bucle REPEAT ... UNTIL ... END REPEAT. Evita duplicados si el año ya estaba cargado previamente en calendario_fechas. Para ello puedes usar la sentencia INSERT IGNORE.
        -- 4. Tabla temporal de resultado: Si hubo pedidos en anio, crea o reemplaza una tabla temporal llamada fechas_sin_pedidos que almacene todas las fechas (campo fecha) de ese año en las
            -- que no haya habido pedidos, junto con una columna dia_semana que indique el día de la semana en minúsculas (lunes, martes, miércoles, jueves, viernes, sábado, domingo), ordenada por fecha.
        -- 5. Si no hubo pedidos en anio, muestra un mensaje indicándolo.
-- Ejercicio 5: Generación de calendario con bucle WHILE
    -- Rehacer el procedimiento del ejercicio anterior usando un bucle WHILE ... DO ... END WHILE en lugar de REPEAT, manteniendo exactamente el resto de la lógica (comprobación de
        -- pedidos del año, tabla permanente calendario_fechas sin duplicados, tabla temporal fechas_sin_pedidos con los campos fecha y dia_semana y mensaje si no hay pedidos).
        -- Nombra el procedimiento sp_generar_fechas_sin_pedidos_while.

-- Ejercicio 6: Generación de calendario con bucle LOOP
    -- Rehacer el procedimiento del ejercicio anterior usando un bucle LOOP (con etiqueta y sentencia LEAVE para salir al superar el 31 de diciembre) en lugar de REPEAT, manteniendo el resto de la
        -- lógica y la salida esperada. Nombra el procedimiento sp_generar_fechas_sin_pedidos_loop.
        -- A tomar en cuenta
            -- Comprobación de existencia (IS NULL): Evita errores silenciosos o resultados confusos usando IS NULL para verificar
            -- COALESCE con SUM: En el segundo ejercicio, si un cliente aún no ha realizado pagos, SUM(total) devolvería NULL; envolverlo con COALESCE(..., 0.00) 
                -- garantiza que sea reportado como 'Cliente inicial' sin problemas.

