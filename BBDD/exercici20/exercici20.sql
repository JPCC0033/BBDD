-- Ejercicio 20. Eventos
    -- Contexto
    -- Trabajas como administrador/a de bases de datos en una plataforma de comercio electrónico. 
        -- Necesitas automatizar tareas de mantenimiento, auditoría y promociones sin depender de scripts externos.

    -- Preparación del entorno
    -- Ejecuta el script tienda_eventos.sql que encontrarás en la sección de Bases de Datos de la UF05 para crear la base de datos y las tablas de trabajo:
    -- Ejercicio 1. Comprobación y activación del planificador:
        -- Consulta el estado actual de la variable global event_scheduler.
        -- Si no está activa, habilítala mediante sentencia SQL para que los eventos puedan ejecutarse.

    -- Ejercicio 2. Evento de una sola ejecución (AT y ON COMPLETION PRESERVE):
        -- Crea un evento llamado activar_oferta_flash que se ejecute una sola vez, exactamente 2 minutos después del momento actual: NOW().
        -- El evento debe actualizar la tabla productos poniendo en_oferta = TRUE todos los productos cuyo precio sea superior a 50.00.
        -- Asegúrate de que el evento no se elimine automáticamente tras ejecutarse.

    -- Ejercicio 3. Evento recurrente de limpieza (EVERY e INTERVAL):
        -- Crea un evento llamado limpiar_auditoria_antigua que se ejecute cada día, comenzando a partir de mañana a las 02:00:00.
        -- Su acción será eliminar de la tabla registros_auditoria todos los registros con una antigüedad superior a 30 días.
    -- Ejercicio 4. Evento recurrente acotado en el tiempo (STARTS y ENDS):
        -- Crea un evento llamado depurar_carritos_campana que se ejecute cada 6 horas.
        -- Debe iniciarse dentro de 1 hora y finalizar exactamente 7 días después de su inicio.
        -- En cada ejecución, eliminará de la tabla carritos_abandonados aquellos carritos creados hace más de 7 días.
    -- Ejercicio 5. Consulta y verificación de metadatos:
        -- Muestra los eventos de la base de datos tienda_eventos usando SHOW EVENTS.
        -- Realiza una consulta contra INFORMATION_SCHEMA.EVENTS para obtener el nombre del evento (EVENT_NAME), su estado (STATUS), el tipo (EVENT_TYPE), su definición
            -- (EVENT_DEFINITION) y las fechas de inicio y fin (STARTS, ENDS) únicamente para la base de datos tienda_eventos.
    -- Ejercicio 6. Gestión y ciclo de vida:
        -- Deshabilita temporalmente el evento limpiar_auditoria_antigua sin borrarlo.
        -- Elimina el evento depurar_carritos_campana (evitando errores si no existiera).