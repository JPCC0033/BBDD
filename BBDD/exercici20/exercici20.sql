DROP DATABASE IF EXISTS tienda_eventos;
CREATE DATABASE tienda_eventos;
USE tienda_eventos;

CREATE TABLE productos (
    id INT AUTO_INCREMENT PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    precio DECIMAL(10,2) NOT NULL,
    en_oferta BOOLEAN DEFAULT FALSE
);

CREATE TABLE registros_auditoria (
    id INT AUTO_INCREMENT PRIMARY KEY,
    accion VARCHAR(150) NOT NULL,
    fecha_registro DATETIME NOT NULL
);

CREATE TABLE carritos_abandonados (
    id INT AUTO_INCREMENT PRIMARY KEY,
    usuario_id INT NOT NULL,
    fecha_creacion DATETIME NOT NULL
);

-- Datos de prueba
INSERT INTO productos (nombre, precio, en_oferta) VALUES
('Teclado Mecánico', 85.00, FALSE),
('Ratón Inalámbrico', 45.00, FALSE),
('Monitor 27"', 260.00, FALSE);

INSERT INTO registros_auditoria (accion, fecha_registro) VALUES
('Inicio de sesión admin', NOW() - INTERVAL 45 DAY),
('Cambio de tarifa', NOW() - INTERVAL 15 DAY),
('Exportación de catálogo', NOW() - INTERVAL 2 DAY);

INSERT INTO carritos_abandonados (usuario_id, fecha_creacion) VALUES
(101, NOW() - INTERVAL 10 DAY),
(102, NOW() - INTERVAL 5 DAY),
(103, NOW() - INTERVAL 1 DAY);

-- Ejercicio 20. Eventos
    -- Contexto
    -- Trabajas como administrador/a de bases de datos en una plataforma de comercio electrónico. 
        -- Necesitas automatizar tareas de mantenimiento, auditoría y promociones sin depender de scripts externos.

    -- Preparación del entorno
    -- Ejecuta el script tienda_eventos.sql que encontrarás en la sección de Bases de Datos de la UF05 para crear la base de datos y las tablas de trabajo:
    -- Ejercicio 1. Comprobación y activación del planificador:
        -- Consulta el estado actual de la variable global event_scheduler.

SHOW VARIABLES LIKE 'event_scheduler';

        -- Si no está activa, habilítala mediante sentencia SQL para que los eventos puedan ejecutarse.
 
SET GLOBAL event_scheduler = ON;

    -- Ejercicio 2. Evento de una sola ejecución (AT y ON COMPLETION PRESERVE):
        -- Crea un evento llamado activar_oferta_flash que se ejecute una sola vez, exactamente 2 minutos después del momento actual: NOW().
        -- El evento debe actualizar la tabla productos poniendo en_oferta = TRUE todos los productos cuyo precio sea superior a 50.00.
        -- Asegúrate de que el evento no se elimine automáticamente tras ejecutarse.

CREATE EVENT activar_oferta_flash
    ON SCHEDULE AT NOW() + INTERVAL 2 MINUTE
    ON COMPLETION PRESERVE
    DO
        UPDATE productos
        SET en_oferta = TRUE
        WHERE precio > 50.00;

    -- Ejercicio 3. Evento recurrente de limpieza (EVERY e INTERVAL):
        -- Crea un evento llamado limpiar_auditoria_antigua que se ejecute cada día, comenzando a partir de mañana a las 02:00:00.
        -- Su acción será eliminar de la tabla registros_auditoria todos los registros con una antigüedad superior a 30 días.

CREATE EVENT limpiar_auditoria_antigua
    ON SCHEDULE EVERY 1 DAY
    STARTS TIMESTAMP(CURDATE() + INTERVAL 1 DAY, '02:00:00')
    DO
        DELETE FROM registros_auditoria
        WHERE fecha_registro < NOW() - INTERVAL 30 DAY;

    -- Ejercicio 4. Evento recurrente acotado en el tiempo (STARTS y ENDS):
        -- Crea un evento llamado depurar_carritos_campana que se ejecute cada 6 horas.
        -- Debe iniciarse dentro de 1 hora y finalizar exactamente 7 días después de su inicio.
        -- En cada ejecución, eliminará de la tabla carritos_abandonados aquellos carritos creados hace más de 7 días.

CREATE EVENT depurar_carritos_campana
    ON SCHEDULE EVERY 6 HOUR
    STARTS NOW() + INTERVAL 1 HOUR
    ENDS NOW() + INTERVAL 1 HOUR + INTERVAL 7 DAY
    DO
        DELETE FROM carritos_abandonados
        WHERE fecha_creacion < NOW() - INTERVAL 7 DAY;

    -- Ejercicio 5. Consulta y verificación de metadatos:
        -- Muestra los eventos de la base de datos tienda_eventos usando SHOW EVENTS.

SHOW EVENTS FROM tienda_eventos;

        -- Realiza una consulta contra INFORMATION_SCHEMA.EVENTS para obtener el nombre del evento (EVENT_NAME), su estado (STATUS), el tipo (EVENT_TYPE), su definición
            -- (EVENT_DEFINITION) y las fechas de inicio y fin (STARTS, ENDS) únicamente para la base de datos tienda_eventos.

SELECT EVENT_NAME, 
        STATUS, 
        EVENT_TYPE, 
        EVENT_DEFINITION, 
        STARTS, 
        ENDS
    FROM INFORMATION_SCHEMA.EVENTS
    WHERE EVENT_SCHEMA = 'tienda_eventos';

    -- Ejercicio 6. Gestión y ciclo de vida:
        -- Deshabilita temporalmente el evento limpiar_auditoria_antigua sin borrarlo.

ALTER EVENT limpiar_auditoria_antigua DISABLE;

        -- Elimina el evento depurar_carritos_campana (evitando errores si no existiera).

DROP EVENT IF EXISTS depurar_carritos_campana;
