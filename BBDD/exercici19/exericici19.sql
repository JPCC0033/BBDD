-- Ejercicio 19. Gestión de Usuarios
-- Utilizando la Base de Datos jardinería:
use jardineria;
    -- Crea dos usuarios en MySQL 8.x para trabajar sobre la base de datos jardineria:
    -- 1. Usuario lector (lector_jardineria):
        -- Debe poder conectarse desde localhost.
        -- Solo debe tener permiso de lectura (SELECT) sobre todas las tablas de la base de datos jardineria.
        -- No debe poder modificar datos ni estructura.

CREATE USER 'lector_jardineria'@'localhost' IDENTIFIED BY 'lector_jardineria123456!';

GRANT SELECT ON jardineria.* TO 'lector_jardineria'@'localhost';

    -- 2. Usuario gestor de pedidos y pagos (gestor_ventas_jardineria):
        -- Debe poder conectarse desde localhost.
        -- Debe poder consultar (SELECT) todas las tablas de jardineria.
        -- Solo debe poder insertar y actualizar (INSERT, UPDATE) registros en las tablas pedido y pago (sin permiso de borrado DELETE ni permisos administrativos o de esquema).

CREATE USER 'gestor_ventas_jardineria'@'localhost' IDENTIFIED BY 'gestor_ventas_jardineria123456!';

GRANT SELECT ON jardineria.* TO 'gestor_ventas_jardineria'@'localhost';
GRANT INSERT, UPDATE ON jardineria.pedido TO 'gestor_ventas_jardineria'@'localhost';
GRANT INSERT, UPDATE ON jardineria.pago TO 'gestor_ventas_jardineria'@'localhost';

    -- 3. Verificación
        -- Comprueba los permisos asignados a ambos usuarios.

SHOW GRANTS FOR 'lector_jardineria'@'localhost';
SHOW GRANTS FOR 'gestor_ventas_jardineria'@'localhost';

    -- 4. Conexión
        -- Crea el botón de conexión desde Workbench a ambos usuarios.

