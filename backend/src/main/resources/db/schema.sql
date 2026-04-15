-- 无人售货机毕设：建库 + 6 表 + 测试数据（MySQL 8）
CREATE DATABASE IF NOT EXISTS vending_db DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE vending_db;

SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS recharge_record;
DROP TABLE IF EXISTS consume_record;
DROP TABLE IF EXISTS biz_order;
DROP TABLE IF EXISTS inventory;
DROP TABLE IF EXISTS wallet;
DROP TABLE IF EXISTS product;
SET FOREIGN_KEY_CHECKS = 1;

CREATE TABLE product (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '主键',
  name          VARCHAR(100) NOT NULL COMMENT '名称',
  price         DECIMAL(10,2) NOT NULL DEFAULT 0 COMMENT '售价',
  remark        VARCHAR(255) DEFAULT NULL COMMENT '备注/规格',
  create_time   DATETIME DEFAULT CURRENT_TIMESTAMP,
  update_time   DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) COMMENT='商品';

CREATE TABLE inventory (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT,
  product_id    BIGINT NOT NULL UNIQUE COMMENT '商品ID',
  stock         INT NOT NULL DEFAULT 0 COMMENT '库存（<10 预警）',
  update_time   DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_inv_product FOREIGN KEY (product_id) REFERENCES product (id) ON DELETE CASCADE
) COMMENT='库存';

CREATE TABLE wallet (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT,
  card_no       VARCHAR(32) NOT NULL UNIQUE COMMENT '10位校园卡号',
  uid_hex       VARCHAR(16) DEFAULT NULL COMMENT '13.56M RFID UID',
  balance       DECIMAL(10,2) NOT NULL DEFAULT 0 COMMENT '余额',
  label         VARCHAR(64) DEFAULT NULL,
  create_time   DATETIME DEFAULT CURRENT_TIMESTAMP,
  update_time   DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) COMMENT='电子钱包';

CREATE TABLE consume_record (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT,
  order_id      BIGINT DEFAULT NULL COMMENT '订单ID',
  card_no       VARCHAR(32) NOT NULL,
  product_id    BIGINT NOT NULL,
  product_name  VARCHAR(100) DEFAULT NULL,
  qty           INT NOT NULL,
  unit_price    DECIMAL(10,2) DEFAULT NULL,
  total         DECIMAL(10,2) DEFAULT NULL,
  create_time   DATETIME DEFAULT CURRENT_TIMESTAMP
) COMMENT='消费记录';

CREATE TABLE biz_order (
  id            BIGINT PRIMARY KEY AUTO_INCREMENT,
  order_no      VARCHAR(64) NOT NULL UNIQUE COMMENT '订单号',
  request_id    VARCHAR(64) DEFAULT NULL COMMENT '幂等键',
  card_no       VARCHAR(32) NOT NULL,
  total_amount  DECIMAL(10,2) NOT NULL DEFAULT 0,
  status        TINYINT NOT NULL DEFAULT 1 COMMENT '1完成 0取消',
  pickup_done   TINYINT NOT NULL DEFAULT 0 COMMENT '1已取货',
  create_time   DATETIME DEFAULT CURRENT_TIMESTAMP,
  update_time   DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uk_request_id (request_id)
) COMMENT='订单';

CREATE TABLE recharge_record (
  id              BIGINT PRIMARY KEY AUTO_INCREMENT,
  request_id      VARCHAR(64) DEFAULT NULL,
  card_no         VARCHAR(32) NOT NULL,
  amount          DECIMAL(10,2) NOT NULL,
  balance_after   DECIMAL(10,2) NOT NULL,
  create_time     DATETIME DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uk_rr_request (request_id)
) COMMENT='充值记录';

-- ========== 测试商品（8）==========
INSERT INTO product (id, name, price, remark) VALUES
(1, '矿泉水', 2.00, '550ml'),
(2, '可乐', 3.50, '冷藏'),
(3, '雪碧', 3.50, '330ml'),
(4, '方便面', 5.00, '桶装'),
(5, '面包', 4.50, '奶香'),
(6, '牛奶', 4.50, '250ml'),
(7, '薯片', 6.00, '烧烤味'),
(8, '巧克力', 7.00, '条装');

INSERT INTO inventory (product_id, stock) VALUES
(1, 80), (2, 45), (3, 50), (4, 8), (5, 6), (6, 30), (7, 15), (8, 5);
-- 注意：库存 5、6、8 <10 用于库存预警演示

-- ========== 测试校园卡（13.56M UID + 10位卡号）==========
INSERT INTO wallet (card_no, uid_hex, balance, label) VALUES
('2021001001', 'A1B2C3D4', 100.00, '测试卡-A- RFID-13.56M'),
('2021002002', 'E5F60718', 200.00, '测试卡-B- RFID-13.56M');
