# 星链云 保护网关 (xlcloud-gateway)

夹在星链云客户端和 v2board 面板之间的独立鉴权网关。v2board 原版不改、只在内网运行,
所有防护集中在网关 + 独立管理面板。

## 架构

```
                      ┌─────────────────────────┐
   星链云客户端  ──►   │   保护网关 (中间件)        │  ──►  v2board 面板
   (带设备ID/          │  · UA/签名校验            │       (原版不动,
    UA/短token)        │  · 设备绑定               │        只在内网,
                      │  · token 轮换/吊销         │        不对外暴露)
                      │  · IP/并发限制             │
                      └───────────┬─────────────┘
                                  │
                      ┌───────────┴─────────────┐
                      │  管理面板 + Redis + DB    │
                      │  (查设备、吊token、看规则) │
                      └─────────────────────────┘
```

- **v2board 的真实订阅 token 永远不下发给客户端。** 客户端只拿网关地址 + 网关签发的短 token。
- 网关校验通过后在内网用真实 token 向 v2board 取订阅,再返回。

## 四项防护

| 防护 | 实现位置 | 说明 |
|---|---|---|
| 设备绑定 | `internal/device` + `gw_device` | 每账号绑定 N 台(可按用户/套餐自定义), 超限拒绝 |
| UA / 签名校验 | `internal/middleware/verify.go` | UA 前缀 + HMAC 签名 + 时间戳 + nonce 防重放 |
| token 轮换 / 吊销 | `internal/handler/token.go` + `gw_sub_token` | 短 token 可吊销、可轮换, 真实 token 不外泄 |
| IP / 并发限制 | `subscribe.go` + Redis | 窗口内独立 IP 集合 + 并发计数, 超限拒绝 |

### 诚实的边界
签名密钥内置在客户端里,逆向出官方客户端的人仍能伪造签名——这是客户端侧的固有上限。
网关挡的是「复制订阅 URL 到第三方客户端」和脚本滥用;真正把分享压下去的是**设备数 + IP/并发限制**。
不要对外宣称「无法破解」。

## 客户端 ↔ 网关 接口契约

### 0. 客户端 UA (固定规范)
所有「客户端 → 网关」请求统一带以下 User-Agent:

    NetFlow-xlcloud/<version>+<build> (<platform>; <os_version>)

- 示例: `NetFlow-xlcloud/1.0.0+1 (android; 14)` / `NetFlow-xlcloud/1.0.0+1 (windows; 11)`
- `<platform>`: android | windows | macos | linux
- 网关校验: 以 `NetFlow-xlcloud` 开头即放行(对应 `GW_ALLOWED_UA_PREFIX=NetFlow-xlcloud`), 其余一律拒绝
- `<version>` 供服务端做最低版本 / 强制更新判断
- 客户端里这串由 app 版本号 + 平台自动拼接, 全程固定不变
- 注意: UA 可被伪造, 只是第一道粗筛; 真正的身份校验靠 `X-Sign` 签名(见 §2)

### 1. 登录
客户端用账号密码直接调 v2board `POST /api/v1/passport/auth/login`(经网关或直连内部接口),
拿到 v2board 的 `auth_data` 和真实订阅 token。随后由**内部调用**换取网关短 token:

```
POST /internal/token/issue        (仅内网可达)
{ "user_id": 123, "real_token": "<v2board订阅token>", "ttl": 0 }
→ { "token": "<64位短token>" }
```
客户端保存这个短 token,真实 token 不落客户端。

### 2. 取订阅
```
GET /sub/<短token>
Headers:
  User-Agent : <见 §0, 如 NetFlow-xlcloud/1.0.0+1 (android; 14)>
  X-Device-Id: <设备指纹>              # 匿名 hash, 见下
  X-Device-Name: <可选, 展示用>
  X-Platform : android|windows|macos|linux
  X-Timestamp: <unix秒>
  X-Nonce    : <随机串>
  X-Sign     : hex(HMAC_SHA256(secret, method+"\n"+path+"\n"+ts+"\n"+nonce+"\n"+deviceId))
→ 200: clash 订阅内容(内核直接可用)
→ 403: { "error": "dev_limit|ip_limit|bad_sign|ua_reject|revoked|..." }
```

### 设备指纹建议
- Android: `Settings.Secure.ANDROID_ID` + 应用签名,再 SHA-256
- Windows: MachineGuid(注册表) + 卷序列号,再 SHA-256
- 不采集可定位个人的信息,只要一个稳定的匿名 hash。

## 部署

```bash
cp .env.example .env            # 改掉所有 change_me
# 把 v2board 的镜像/构建填进 docker-compose.yml 的 v2board 服务
docker compose up -d --build
# gateway 库由 sql/gateway_schema.sql 在 mysql 首启时自动建
```

- 对外: nginx 只放行 `/sub/`(网关) 和管理面板域名。
- `/internal/` 和 v2board 都只在内网。
- 生产务必上 TLS(certbot)并给管理面板加 IP 白名单。

## 还需补的(下一步填代码)
- [ ] `/internal/` 的内部密钥中间件
- [ ] 管理面板: 登录(JWT)、解绑/封设备、吊销/轮换 token、规则 CRUD、日志查询、IP 封禁
- [ ] token Rotate 的 real_token 复用逻辑
- [ ] 按 v2board 套餐(plan)映射不同设备数(ResolveRule 的 plan 级)
- [ ] IP 超限自动封禁策略(目前只记录+拒绝该次)
- [ ] 客户端 SDK: 设备指纹生成 + 签名

## 目录
```
docker-compose.yml      编排(nginx/gateway/admin/v2board/mysql/redis)
.env.example            配置
sql/gateway_schema.sql  网关库表
gateway/                Go 网关(订阅代理 + 四项防护)
admin/                  独立管理面板(Go 后端 + 静态前端骨架)
nginx/conf.d/           反代, 只暴露网关和面板
```
