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

