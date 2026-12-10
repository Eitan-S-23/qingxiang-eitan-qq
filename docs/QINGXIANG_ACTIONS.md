# 轻享AI / ChatflowsAI：GitHub Actions 按需签到与企业微信汇总

适用站点：`https://gogo.aiqingxiang.xyz/check-in` 和 `https://ai.chatflowsai.com/custom/daily-checkin`。

本分支基于 `TheFloodDragon/auto-checkin` 的提交
`68bdeb934715f45cb9528a243c99bcb73735c0e8` 改进，保留 MIT 许可证。
双站专用入口为根目录 `qingxiang_checkin.py`。GitHub Actions 使用 Python 3.11 和固定版本的 `usque` 直接建立 WARP HTTP 代理；不需要 Clash/Mihomo、浏览器、模型 API Key 或付费打码服务。

## 配置与启用

1. 将本分支代码放进你自己的 GitHub 仓库，公开或私有均可。工作流文件必须在仓库默认分支上。
   请保留隐藏目录 `.github/workflows`；上传压缩包本身不会启用 Actions，需要先解压并上传代码。
2. 在仓库 **Settings → Secrets and variables → Actions → New repository secret** 添加：

   | Secret 名称 | 内容 |
   |---|---|
   | `WARP_CONFIG_JSON` | 必填：WARP 仓库 artifact 中的 `usque-config.json` 完整内容，不是 FlClash/Mihomo YAML |
   | `CHECKIN_ACCOUNTS_JSON` | 可选：多组轻享AI / ChatflowsAI 账号的 JSON 数组 |
   | `QINGXIANG_EMAIL` / `QINGXIANG_PASSWORD` | 兼容旧配置：单个轻享AI账号；仅在 JSON Secret 未设置时读取 |
   | `CHATFLOWS_EMAIL` / `CHATFLOWS_PASSWORD` | 兼容旧配置：单个 ChatflowsAI 账号；仅在 JSON Secret 未设置时读取 |
   | `WECOM_WEBHOOK_URL` | 已配置账号共用的企业微信群机器人完整 webhook URL |

   `CHECKIN_ACCOUNTS_JSON` 示例（把真实内容放在 Secret 中，不要提交到仓库）：

   ```json
   [
     {
       "qingxiang": { "email": "qx-one@example.com", "password": "轻享密码" },
       "chatflows": { "email": "chat-one@example.com", "password": "Chatflows密码" }
     },
     {
       "qingxiang": { "email": "qx-two@example.com", "password": "另一个轻享密码" }
     }
   ]
   ```

   每个数组项最多放一个轻享账号和一个 ChatflowsAI 账号，脚本按数组顺序执行，同一项内先轻享、后 ChatflowsAI；可省略不需要的站点。最多配置 8 个站点账号。JSON Secret 非空时会覆盖旧的单账号 Secrets；不设置 JSON Secret 时继续读取旧 Secrets。没有配置账号的站点会被跳过。

   每个已配置账号完成后，脚本会在下一个账号开始前随机等待 20–30 分钟，最后一个账号后不等待。最多 8 个账号时最长有 7 次等待（3.5 小时）；工作流超时设为 6 小时。所有站点共用同一个 WARP 出口，不会为每个账号分配独立 IP。

   `WARP_CONFIG_JSON` 通常只有几 KB，不需要把 400KB 以上的 FlClash/Mihomo YAML 放进 Secret。脚本不会在每次定时运行时重复注册新设备；WARP 启动或健康检查失败时会停止，不会回退到直连。签到请求和企业微信通知都通过本机代理 `127.0.0.1:7897` 发送。

3. 在企业微信支持群机器人的群中添加机器人，复制形如
   `https://qyapi.weixin.qq.com/cgi-bin/webhook/send?key=...` 的地址。
   这是群机器人 webhook，不是企业应用的 CorpID/Secret；机器人地址本身就是凭据。
4. 打开仓库 **Actions → 轻享AI与ChatflowsAI多账号签到及企业微信通知 → Run workflow**，手动执行一次。
   核对 Actions 摘要、群内通知和每个已配置账号的签到状态。
5. 当前 cron 为 `48 */7 * * *`，每天北京时间 **05:48、08:48、15:48、22:48** 执行。
   每轮有已配置站点就发送一条汇总通知；已签到的站点只查询，不重复提交。

GitHub 定时执行可能延迟；首次使用 fork 时需要在 Actions 页面启用工作流。
公开仓库长时间无活动可能被 GitHub 停用定时任务，请留意 Actions 状态。

## 执行与通知

每轮使用邮箱密码登录，访问 Token 只在内存里使用；不读取浏览器登录态、不把 Token 写入文件、缓存或构建产物。
脚本不需要 `ACCOUNTS` Secret，不需要 `sk-...` 模型调用密钥。

每个账号执行顺序：检查配置 → 登录 → 查询状态 → 必要时提交一次签到 → 回读确认。账号失败后仍继续处理后续账号；账号之间按上述时长随机等待，全部处理后统一发送一条企业微信通知。
提交超时、HTTP 错误或服务端拒绝后，仍尝试回读状态；本轮不重复提交签到。
每个账号使用独立的 HTTP 客户端和 Token，登录均使用本站的 `/api/v1/auth/login`。所有请求显式经过本机 `usque` WARP HTTP 代理；代理启动失败会阻止凭据请求。

| 站点 | 查询状态 | 提交签到 | 确认方式 |
|---|---|---|---|
| 轻享AI | `GET /api/v1/check-in/status` | `POST /api/v1/check-in` | `checked_in_today=true`；未开放或要求验证码时不提交 |
| ChatflowsAI | `GET /api/checkin/status` | `POST /api/checkin` | `can_checkin=false`；提交前后 `period_key` 必须一致 |

ChatflowsAI 的自定义菜单实际嵌入 `/checkin/` 页面。脚本使用它的独立接口，以站点返回的签到周期为准，
不把本机日期当作是否已签到的依据。回读跨越周期时报告未确认，留待后续运行重新查询。

企业微信通知包含北京时间、各站点名称、每个账户的标识、签到结果、有效数值格式的奖励/余额及 Actions 运行链接。
账户优先显示登录响应中的邮箱，其次使用已配置的登录邮箱；没有邮箱时显示响应中的账户名，最后回退到已配置的账号标识。
即使登录失败，通知也会使用已配置账号标识。没有配置的站点在汇总中标为“已跳过”。
轻享奖励按美元显示；ChatflowsAI 按页面的“额度”显示，奖励读取签到响应的 `amount`，余额读取回读状态。

Actions 日志和摘要只记录时间、站点、结果、运行链接和通知状态，不包含邮箱、账户名、奖励或余额；
通知失败时也不会将这些内容输出到日志。密码、访问/刷新 Token、Cookie、webhook 地址、原始响应或完整异常不会发送到通知。
企业微信返回 `errcode=0` 才视为通知成功；任一已配置站点签到失败或通知失败都会使工作流显示失败。
webhook 缺失或无效会使通知失败，但不阻止已配置站点的签到。跳过的站点不影响其他站点或整体成功状态。
若通知失败，签到操作不会因此重试；可先在网站核对结果。

公开仓库的代码、提交历史、运行日志和摘要可被其他人查看，签到时间和成功/失败状态也会公开。
Secrets 的值不会因为仓库公开而直接对外展示，但读取 Secrets 的工作流仍有能力将其发出；
合并外部提交前应审查脚本和工作流，特别是网络请求、日志输出及 Secrets 的使用。
专用工作流仅接受定时或有写入权限用户的手动触发，没有 PR 触发器；fork 不会获得原仓库的 Secrets。
请仅在 Actions Secrets 中配置登录邮箱、密码和 webhook，不要把它们提交到源码或填写到普通 Variables 中。

账号要求验证码或二次验证时，脚本会报告需要处理，无法保证这些账号全自动运行。
GitHub runner 或 WARP 出口被站点拒绝访问时会失败并尽可能通知，不会自动切换到未知代理。
自动验证仅使用虚构账号、模拟响应及 GitHub runner 上的回环 HTTP 服务，不读取真实 Secrets，不能代替账号实测。
runner 无法启动、检出失败或任务被强制取消时，Python 通知步骤可能没有机会执行；这类故障需查看 GitHub Actions 自身通知。

## 安全改动

- 专用入口固定两站域名及各自的三个 API 路径，拒绝所有 HTTP 重定向并验证 HTTPS 证书；仅使用工作流显式传入的本机 usque WARP 代理，不读取隐式代理设置。
- 每个账号各自创建客户端，认证头和 Cookie 不会混用；企微另用独立客户端，仅允许官方 `qyapi.weixin.qq.com` HTTPS 群机器人地址。
- 通用 HTTP 客户端拒绝跨域、换端口及 HTTPS 降级跳转，也拒绝绑定账号向其他站点的绝对 URL 发请求。
- 通用接口正文日志默认关闭；凭据整体隐藏，邮箱也会脱敏。专用入口的公开日志只输出预先定义的结果信息，账户标识仅写入企微通知。
- 所有运行账号状态停止从 Actions Cache 恢复或上传；通用工作流结束时清理凭据文件与浏览器状态。
- 工作流设为 `contents: read`，checkout 不持久化 GitHub 凭据，第三方 Actions 固定到提交 SHA。
- 签到入口和 WARP 启动脚本不需要第三方 Python 包；专用工作流下载固定版本的 usque 并校验 SHA-256。通用工作流使用锁定依赖及固定 uv 版本。

### 从旧工作流迁移

如果之前运行过原版，请在 **Actions → Caches** 删除旧的 `*-checkin-results-*` 缓存。
新工作流不会恢复它们，但改代码不会自动删除 GitHub 已保存的旧缓存。
若旧缓存或日志曾暴露给不应访问的人，应在站点撤销旧登录态或刷新相关凭据。

通用多站点工作流默认跳过。只有显式把仓库 Variable `ENABLE_GENERIC_CHECKIN` 设为 `true` 才会运行，
仍使用原有 `ACCOUNTS` Secret；它不会调用本专用入口的企微通知。ChatflowsAI 的本次适配位于专用入口，
通用框架的内置 `sub2api` 模板不包含该站的独立签到接口。
由于不再跨轮保存登录态，**不能依赖通用工作流维持轮换的 refresh token 或 OAuth Cookie**：
应配置可每轮重新登录的凭据，或在受控的本机环境运行原框架。双站专用工作流每轮密码登录，不受此限制。
本机运行通用框架时，`ACCOUNTS.json` 和 `.cache-checkin` 仍属于本机敏感文件，请限制访问权限。

## GitHub Actions 验证

工作流 `Check-in validation` 在提交推送时自动触发，也可手动运行；它只做验证，不执行真实签到或企微推送。
它检出触发事件对应的提交，在 Python 3.11 / 3.14 上执行标准库协议与通知测试，
并在 Python 3.14 上安装锁定依赖（含 GUI），执行离线 pytest 回归和本次相关 Python 文件的 Ruff 检查。
完整测试集分配到两个环境：依赖 Arial 字体的三个 OCR 测试模块在自带该字体的 Windows runner 执行，
其余模块在 Ubuntu runner 执行；不以 Linux 的替代字体生成与已提交模板不一致的验证码样例。
覆盖两站配置的全部 16 种组合、跳过、登录与签到失败隔离、重复签到、提交超时、周期变化及通知隐私。
GitHub Actions 执行编译与测试验收，本机也可运行离线检查。不要把真实 Secrets 注入测试进程。

## 资源

专用工作流在 GitHub runner 上临时运行 Python 和 usque，结束后停止代理，不需要自行租服务器。
20–30 分钟的账号间等待也会占用 Actions 运行时间；8 个账号每轮约需 140–210 分钟等待，另加网络请求和安装时间。Actions 额度以你的 GitHub 套餐为准。
