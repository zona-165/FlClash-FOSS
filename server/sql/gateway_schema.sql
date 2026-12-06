-- 星链云保护网关 数据库 schema
-- 独立库 gateway,不碰 v2board 自己的库
CREATE DATABASE IF NOT EXISTS gateway DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
USE gateway;

-- 设备绑定: 一个 v2board 账号绑定有限台设备
CREATE TABLE IF NOT EXISTS gw_device (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id     BIGINT UNSIGNED NOT NULL,            -- 对应 v2board 用户 id
  device_id   VARCHAR(128)   NOT NULL,             -- 客户端设备指纹(匿名 hash)
  device_name VARCHAR(128)   NOT NULL DEFAULT '',
  platform    VARCHAR(32)    NOT NULL DEFAULT '',  -- android / windows / macos / linux
  status      TINYINT        NOT NULL DEFAULT 1,   -- 1 正常  0 封禁
  first_seen  INT UNSIGNED   NOT NULL,
  last_seen   INT UNSIGNED   NOT NULL,
  UNIQUE KEY uk_user_device (user_id, device_id),
  KEY idx_user (user_id)
) ENGINE=InnoDB;

-- 订阅 token 映射: 网关下发的短 token -> v2board 真实订阅 token
-- 真实 token 永远不出内网
CREATE TABLE IF NOT EXISTS gw_sub_token (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id     BIGINT UNSIGNED NOT NULL,
  token       CHAR(64)       NOT NULL,             -- 下发给客户端的短 token
  real_token  VARCHAR(255)   NOT NULL,             -- v2board 真实订阅 token
  version     INT            NOT NULL DEFAULT 1,   -- 轮换版本号
  revoked     TINYINT        NOT NULL DEFAULT 0,   -- 1 已吊销
  created_at  INT UNSIGNED   NOT NULL,
  expires_at  INT UNSIGNED   DEFAULT NULL,         -- NULL = 不过期
  UNIQUE KEY uk_token (token),
  KEY idx_user (user_id)
) ENGINE=InnoDB;

-- 规则: 全局默认 + 按用户 / 按套餐覆盖 (设备数等可自定义)
CREATE TABLE IF NOT EXISTS gw_rule (
  id             BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  scope          VARCHAR(16)  NOT NULL,            -- global / user / plan
  scope_id       BIGINT UNSIGNED NOT NULL DEFAULT 0, -- user_id 或 plan_id; global 用 0
  max_devices    INT          NOT NULL DEFAULT 4,  -- 绑定设备上限 (3~5 常见, 可改)
  max_ips        INT          NOT NULL DEFAULT 6,  -- 统计窗口内独立出口 IP 上限
  max_concurrent INT          NOT NULL DEFAULT 0,  -- 并发订阅请求上限, 0 = 不限
  ip_window      INT          NOT NULL DEFAULT 86400, -- IP 统计窗口(秒)
  UNIQUE KEY uk_scope (scope, scope_id)
) ENGINE=InnoDB;

-- 访问日志
CREATE TABLE IF NOT EXISTS gw_access_log (
  id        BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id   BIGINT UNSIGNED NOT NULL DEFAULT 0,
  token     CHAR(64)     NOT NULL DEFAULT '',
  device_id VARCHAR(128) NOT NULL DEFAULT '',
  ip        VARCHAR(64)  NOT NULL DEFAULT '',
  ua        VARCHAR(255) NOT NULL DEFAULT '',
  path      VARCHAR(128) NOT NULL DEFAULT '',
  result    VARCHAR(32)  NOT NULL DEFAULT '',      -- ok / bad_sign / ua_reject / dev_limit / ip_limit / revoked ...
  ts        INT UNSIGNED NOT NULL,
  KEY idx_user_ts (user_id, ts),
  KEY idx_token_ts (token, ts)
) ENGINE=InnoDB;

-- IP 黑名单
CREATE TABLE IF NOT EXISTS gw_ip_block (
  ip         VARCHAR(64) PRIMARY KEY,
  reason     VARCHAR(128) NOT NULL DEFAULT '',
  until      INT UNSIGNED NOT NULL DEFAULT 0,       -- 0 = 永久
  created_at INT UNSIGNED NOT NULL
) ENGINE=InnoDB;

-- 管理面板管理员
CREATE TABLE IF NOT EXISTS gw_admin (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  username      VARCHAR(64)  NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,              -- bcrypt
  created_at    INT UNSIGNED NOT NULL
) ENGINE=InnoDB;

-- 默认全局规则
INSERT INTO gw_rule (scope, scope_id, max_devices, max_ips, max_concurrent, ip_window)
VALUES ('global', 0, 4, 6, 0, 86400)
ON DUPLICATE KEY UPDATE scope = scope;
