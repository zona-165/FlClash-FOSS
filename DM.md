# 星链云 (xlcloud) · 项目框架与进度 (DM)

> 本文档记录项目整体框架与进度,每完成一步更新一次。
> 最后更新:2026-12-06
>
> ⚠️ 真实运营信息(面板域名、客服 ID、邀请链接、密钥)一律**不写入本仓库**,
> 继续走 `ConFigOss` 远程配置加载。本文档只记结构与进度。

---

## 一、项目构成

| 部分 | 内容 | 位置 |
|---|---|---|
| 客户端 | 基于 FlClash(concord-net v0.9.5)二开,品牌 = 星链云 | 仓库根目录 |
| 服务端 | 保护网关(中间件) + v2board 面板 | `server/` |

## 二、架构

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

详细接口契约见 `server/README.md`。

## 三、关键约定(已定稿)

| 项 | 值 |
|---|---|
| 应用名 / ID | 星链云 / xlcloud |
| 包名 | `com.xlcloud.app`(Android/Win/macOS 统一) |
| 客户端→网关 UA | `NetFlow-xlcloud/<版本>+<build> (<平台>; <系统>)`,网关认 `NetFlow-xlcloud` 前缀 |
| 对外出站 UA | 大众浏览器 UA(不暴露 FlClash/clash/mihomo) |
| 内核 | 第一版用 FlClash 配套的 Clash.Meta 分支现版,跑通后再评估升级 |
| 面板对接 | v2board(wyx2685),订阅用 `flag=clash` |
| 远程配置 | `ConFigOss.json`(字段:hosts / InviteLink / UpdateUrl / notice / exchange / TrafficDetails / OnlineTicket / Customer / crisp 等) |
| 平台 | 先 Android + Windows,macOS 后续 |

## 四、功能清单

**账号**:登录 · 注册(邀请码,按面板规则必填/选填) · 改密码 · 忘记密码 · 退出
**我的**:套餐与流量 · 公告 · 邀请与佣金 · 重置订阅 · 在线设备 ·(二期)购买/订单/工单/文档/客服
**代理**:选节点 · 模式切换 · 测延迟 · TUN/系统代理开关
**隐藏**:禁止用户看到任何订阅入口;配置新增/导入/编辑/分享/二维码/YAML/覆写/WebDAV 全部移除
**加固**:证书 pin · 安全存储 · 混淆 · 反调试 · 用完清内存

## 五、进度

### 服务端(保护网关)
- [x] 网关骨架:订阅代理主流程 + UA/签名校验中间件 + 设备绑定 + IP/并发限制
- [x] 独立管理面板骨架(Go 后端 + 静态前端)
- [x] docker-compose(nginx/gateway/admin/v2board/mysql/redis)+ 数据库 schema
- [x] UA 固定为 NetFlow-xlcloud
- [ ] `/internal` 内部鉴权中间件
- [ ] 管理面板功能:登录(JWT)、解绑/封设备、吊销/轮换 token、规则 CRUD、日志、IP 封禁
- [ ] 按套餐映射设备数;IP 超限自动封禁策略
- [ ] 客户端签名 SDK(设备指纹 + HMAC)

### 客户端(星链云)
- [ ] **阶段一 · 品牌 + 出包流水线**
  - [x] 导入 FlClash 基座到仓库根 + 子模块 HTTPS 适配
  - [x] Android 品牌化(名字=星链云 / 包名=com.xlcloud.app / v1.0.0+1)
  - [x] 图标替换(星链云 logo, 自适应图标居中留安全区, 各形状完整显示)
  - [x] Windows 出包(便携 zip 已发布, tag windows-test)
  - [ ] Windows 品牌化字符串(窗口标题/产物名 FlClash→星链云)
  - [x] GitHub Actions 出包流水线:编译成功 + 自动发布到 Releases(tag android-test, 3 个 ABI)
  - [ ] 产物文件名改为星链云(当前仍为 FlClash-*.apk)
- [ ] **阶段二 · 账号系统**
  - [x] 基础逻辑层(lib/xlcloud/):ConFigOss 加载 / v2board 客户端 / 数据模型 / 登录态存储
  - [x] 轻量 check 流程(dart analyze lib/xlcloud,数十秒,不触发完整编译)
  - [x] riverpod provider 集成 + 启动流程接入(强制登录门禁 XlcloudGate)
  - [x] 登录/注册 UI 第一版(标准组件,待实测+美化);改密码 UI 待做
  - [ ] 我的页面(套餐/流量/邀请/公告)
  - [ ] 购买套餐/订单
- [ ] **阶段三 · 隐藏入口 + 加固**:移除所有订阅入口、接保护网关、客户端加固、出站 UA 伪装
- [ ] **阶段四 · 完善**:我的页面各功能、更新检查、客服

## 六、更新日志

- **2026-12-06**
  - 审计 Mundo-Connect/FlClash-FOSS:内核被换成闭源二进制且不入库,不采用;底座改用原版 concord-net/FlClash v0.9.5。
  - 服务端保护网关骨架完成并上传(`server/`)。
  - 固定客户端→网关 UA 为 `NetFlow-xlcloud`。
  - 建立本进度文档(DM)。
  - 阶段一:导入 FlClash 基座(concord-net v0.9.5)到仓库根,子模块(Clash.Meta/prism_ui)改 HTTPS。
  - 阶段一:Android 品牌化(星链云 / com.xlcloud.app / v1.0.0+1)。
  - 阶段一:出包 GitHub Actions **首次编译成功**(17m56s);配置自动发布 apk 到 Releases。
  - 阶段一:第二次编译成功,apk(arm64/armv7/amd64)**已发布到 Releases**(tag android-test)。出包流水线打通。
  - 阶段一:Windows 便携版首次编译成功,zip **已发布**(tag windows-test)。
  - 阶段一:替换为星链云图标(自适应图标居中留安全区,圆/方/squircle 各形状完整)。
  - 阶段一:带新图标 Android apk 编译成功并发布(commit e443198)。**阶段一出包目标达成**(Android+Windows 均可自动出包)。
  - 修复:版本间安装冲突——改用 CI 缓存的固定 keystore 签名(密钥不入库),包名转正 `com.xlcloud.app`,workflow 发布前自动清旧 asset。
  - 验证:与原版 FlClash(com.follow.clash)可共存——权限/provider/action 均用 `${applicationId}`,无 sharedUserId,无硬编码冲突点。
  - ⚠️ 测试签名(密码 xlcloud-signing)仅供测试;正式发布前换成保密的正式 keystore(走 GitHub secret)。
  - 修复:安装失败("未安装应用程序")——诊断(workflow Inspect APK 步骤)确认包名/签名正常,真因是 targetSdk=37(非正式版本号,部分设备拒装),已降至 36。
  - 改为单个 universal 全兼容 APK(约 138MB,含所有 ABI),一个包通装;签名读取改走环境变量(防 Flutter 覆盖 local.properties)。
  - 注:enableV1Signing=true 在 minSdk24 下 AGP 仍只生成 V2(V1=false);V2 对 Android 7+ 足够,若仍有设备装不上再补 V1 或关 release R8。
  - **阶段一完成**:用户确认安装正常(targetSdk36+universal 修好)。
  - 阶段二:基础逻辑层完成(lib/xlcloud 的 oss_config/api_client/models/session),check 快速验证通过;build workflow 加 '!lib/xlcloud/**' 排除,纯逻辑改动不再触发完整编译。
  - 去除原版免责声明弹窗(bootstrap.dart `_handlerDisclaimer` 直接返回 true,删配套代码/import)。
  - 阶段二:登录/注册页 UI 就绪(lib/xlcloud/views/login_page.dart,标准组件,check 通过)。
  - 阶段二:接入启动流程——account_provider(AsyncNotifier,riverpod 3.x 注意用 asData?.value 而非 valueOrNull)+ login_gate 门禁,application.dart 入口 HomePage→XlcloudGate。
  - 阶段二:修复登录页灰屏——根因是 PrismApp 的 localizationsDelegates 缺 Material 本地化(release 下 Material 组件报错显示灰块);已全局补 GlobalMaterialLocalizations + GlobalCupertinoLocalizations.delegate。
  - 阶段二:邀请码/邮箱验证码跟随面板规则(is_invite_force/is_email_verify),面板关闭则客户端隐藏对应输入框。
  - **阶段二里程碑(用户确认):正常登录进主界面——「配置→连面板→登录认证→进应用」整条链路打通。**
  - 待办(登录后):①把订阅接进内核(getSubscribe→写 FlClash profile)让能连代理;②隐藏订阅入口(配置页添加/导入、工具页);③我的页面(套餐/流量/邀请);⑤美化登录页。
  - 工具页清理:去掉「请求」导航项(按 PageLabel.requests 过滤)、去掉整个「其他」区(免责声明+关于+开发者)、常规页去掉「日志与诊断」区;新增「退出账号」(调 account_provider.logout,经 XlcloudGate 回登录页)。
  - **底部「配置」tab 换成「套餐」**:导航 PageLabel.profiles 的 builder 改为 PlansView(lib/xlcloud/views/plans_page.dart),图标换 layers,文案改「套餐」(l10n_labels)。原配置/订阅导入入口从主界面移除(隐藏订阅入口)。
  - 套餐页:拉取 /user/plan/fetch 展示套餐卡(名称/价格/流量/设备/说明),购买走 /user/order/save → getPaymentMethod → /user/order/checkout;余额支付即时同步,在线支付用 url_launcher 打开收银台。
  - **订阅自动注入**:登录成功或已登录启动时,若账号有有效套餐(plan_id 且未过期),自动 getSubscribe→installXlcloudSubscription 写入内核(不跳转配置页),代理页即出现节点。购买成功后 forceResyncSubscription 立即刷新。
  - 安装失败「档案发生问题」排查:CI 产包后改为剥离 V1 残留、apksigner 仅签 V2/V3(同一 keystore,证书 f3ce76… 不变)。模拟器 adb 实装验证:Android 9 / 14 / 16 / 17.0 / 17.2(Play+16KB 页)全部安装成功,原生库 16KB 对齐合格 → 包本身没问题,用户真机(Android 17)仍装不上,原因在手机安装路径一侧,待用户提供机型/系统版本/进阶保护设置继续查。发布仍只出单个 universal 包。
  - 工具页再清理:删「DNS 查询」(PageLabel.dns 过滤),「资源」从顶部动态区挪到「设置」区(_ResourcesItem)。
  - **工具页新增「内核」入口**(lib/xlcloud/views/kernel_page.dart):①检查更新——打 GitHub API 取 MetaCubeX/mihomo 最新内核版本 + 本仓库 android-test 最新 App 构建,展示并给「下载最新 App」(Android 内核编进 libclash.so,随 App 更新);②更新 GEO 数据——geoResourceActionProvider 更新 geoip/geosite/mmdb/asn(源 MetaCubeX),完成后 restartVpn 重启内核生效。
