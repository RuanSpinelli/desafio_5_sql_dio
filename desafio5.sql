
---------------------------------------------------------------
-- 3️⃣ VIEWS
---------------------------------------------------------------
-- Total de pedidos por cliente
CREATE OR REPLACE VIEW vw_total_pedidos_cliente AS
SELECT
    c.id_cliente,
    c.nome,
    COUNT(p.id_pedido) AS total_pedidos
FROM clientes c
LEFT JOIN pedidos p ON p.id_cliente = c.id_cliente
GROUP BY c.id_cliente, c.nome;

-- Clientes e seus pedidos
CREATE OR REPLACE VIEW vw_clientes_pedidos AS
SELECT
    c.nome AS cliente,
    p.id_pedido,
    p.data_pedido
FROM clientes c
JOIN pedidos p ON p.id_cliente = c.id_cliente;

-- Produtos mais vendidos
CREATE OR REPLACE VIEW vw_produtos_mais_vendidos AS
SELECT
    pr.id_produto,
    pr.nome,
    SUM(ip.quantidade) AS total_vendido
FROM produtos pr
JOIN itens_pedido ip ON ip.id_produto = pr.id_produto
GROUP BY pr.id_produto, pr.nome
ORDER BY total_vendido DESC;

-- Detalhes completos dos pedidos
CREATE OR REPLACE VIEW vw_detalhes_pedido AS
SELECT
    p.id_pedido,
    c.nome AS cliente,
    pr.nome AS produto,
    ip.quantidade,
    pr.preco,
    (ip.quantidade * pr.preco) AS valor_total
FROM pedidos p
JOIN clientes c ON c.id_cliente = p.id_cliente
JOIN itens_pedido ip ON ip.id_pedido = p.id_pedido
JOIN produtos pr ON pr.id_produto = ip.id_produto;

---------------------------------------------------------------
-- 4️⃣ CONTROLE DE ACESSO (usuários e permissões)
---------------------------------------------------------------
-- Criar usuários
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'gerente') THEN
        CREATE ROLE gerente LOGIN PASSWORD 'gerente123';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'cliente_app') THEN
        CREATE ROLE cliente_app LOGIN PASSWORD 'cliente123';
    END IF;
END$$;

-- Permissões
GRANT SELECT ON vw_total_pedidos_cliente TO gerente;
GRANT SELECT ON vw_clientes_pedidos TO gerente;
GRANT SELECT ON vw_produtos_mais_vendidos TO gerente;
GRANT SELECT ON vw_detalhes_pedido TO gerente;

GRANT SELECT ON vw_clientes_pedidos TO cliente_app;

---------------------------------------------------------------
-- 5️⃣ TRIGGERS
---------------------------------------------------------------
-- Backup de clientes antes da exclusão
CREATE TABLE IF NOT EXISTS clientes_backup (
    id_cliente INT,
    nome VARCHAR(100),
    email VARCHAR(100),
    data_exclusao TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE OR REPLACE FUNCTION backup_cliente()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO clientes_backup (id_cliente, nome, email)
    VALUES (OLD.id_cliente, OLD.nome, OLD.email);
    RETURN OLD;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_backup_cliente
BEFORE DELETE ON clientes
FOR EACH ROW
EXECUTE FUNCTION backup_cliente();

-- Somar quantidade se produto já existe no pedido
CREATE OR REPLACE FUNCTION somar_quantidade_item()
RETURNS TRIGGER AS $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM itens_pedido
        WHERE id_pedido = NEW.id_pedido
          AND id_produto = NEW.id_produto
    ) THEN
        UPDATE itens_pedido
        SET quantidade = quantidade + NEW.quantidade
        WHERE id_pedido = NEW.id_pedido
          AND id_produto = NEW.id_produto;
        RETURN NULL;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_somar_quantidade
BEFORE INSERT ON itens_pedido
FOR EACH ROW
EXECUTE FUNCTION somar_quantidade_item();

---------------------------------------------------------------
-- 6️⃣ TRANSAÇÃO SIMPLES
---------------------------------------------------------------
BEGIN;

INSERT INTO clientes (nome, email)
VALUES ('Mariana Silva', 'mariana@email.com');

INSERT INTO pedidos (id_cliente, data_pedido)
VALUES (CURRVAL('clientes_id_cliente_seq'), CURRENT_DATE);

INSERT INTO itens_pedido (id_pedido, id_produto, quantidade)
VALUES (CURRVAL('pedidos_id_pedido_seq'), 1, 1);

UPDATE produtos
SET preco = preco + 10
WHERE id_produto = 1;

COMMIT;

---------------------------------------------------------------
-- 7️⃣ TRANSAÇÃO COM PROCEDURE
---------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_transacao_cliente_produto()
LANGUAGE plpgsql
AS $$
BEGIN
    BEGIN
        SAVEPOINT antes_insercao;

        INSERT INTO clientes (nome, email)
        VALUES ('Ana Pereira', 'ana@email.com');

        INSERT INTO pedidos (id_cliente, data_pedido)
        VALUES (CURRVAL('clientes_id_cliente_seq'), CURRENT_DATE);

        INSERT INTO itens_pedido (id_pedido, id_produto, quantidade)
        VALUES (CURRVAL('pedidos_id_pedido_seq'), 2, 2);

        UPDATE produtos
        SET preco = preco + 20
        WHERE id_produto = 2;

        COMMIT;

    EXCEPTION WHEN OTHERS THEN
        ROLLBACK TO SAVEPOINT antes_insercao;
        RAISE NOTICE 'Erro detectado, alterações revertidas parcialmente';
    END;
END;
$$;

-- Chamada da procedure
CALL sp_transacao_cliente_produto();

---------------------------------------------------------------
-- 8️⃣ BACKUP / RECOVERY
---------------------------------------------------------------
-- No terminal:
-- Backup completo do banco:
-- pg_dump -U seu_usuario -d ecommerce -F c -f ecommerce_backup.dump

-- Restaurar backup:
-- pg_restore -U seu_usuario -d ecommerce -1 ecommerce_backup.dump
