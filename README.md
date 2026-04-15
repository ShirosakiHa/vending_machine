# 无人售货机管理系统（Vending Machine）

全栈毕设/实训项目：模拟 **校园卡 RFID 刷卡**、电子钱包充值、商品选购与扣款、商家后台管理；前端为 **Vue 3**，后端为 **Spring Boot**，数据存 **MySQL**，消息侧演示 **EMQX (MQTT)**。

---

## 功能概览

| 模块 | 说明 |
|------|------|
| **售货机终端 `/kiosk/*`** | 模拟刷卡建档、购物（选量购买）、充值、消费/充值流水查询 |
| **商家后台 `/admin/*`** | 登录后商品、库存、售价、销售统计等管理 |
| **联动** | REST 业务接口 + 可选 MQTT 上行（浏览器 WebSocket 连 EMQX；Java 连 TCP 1883） |

---

## 技术栈

| 层级 | 技术 |
|------|------|
| 前端 | Vue 3、TypeScript、Vite、Vue Router、Pinia、Element Plus、Axios、MQTT.js |
| 后端 | Spring Boot 2.7、MyBatis-Plus、MySQL 8 |
| 消息 | EMQX（MQTT Broker） |

---

## 目录结构（节选）

```text
vending_machine/
├── backend/                 # Spring Boot 工程（端口默认 8080）
├── src/                     # Vue 前端（开发端口默认 5173）
├── scripts/                 # 数据库初始化等 PowerShell 脚本
├── config/                  # 本地配置（mysql.local.env 被 gitignore，勿提交密码）
├── 0-一键初始化数据库.ps1    # 导入 schema.sql（建库 + 测试数据）
├── start-all.ps1            # 一键拉起依赖 + 后端 + 前端（Windows）
├── .env.development         # 前端开发环境变量（API / MQTT WebSocket 地址）
└── README.md
```

---

## 环境要求

- **Node.js** 20+ / 22+（见 `package.json` engines）
- **JDK 11**、**Maven**（或使用后端目录下 `mvnw`）
- **MySQL 8**，并安装可执行 **`mysql.exe`**（命令行客户端），用于执行初始化 SQL
- **EMQX**（可选）：未启动时，部分 MQTT 演示不可用，但核心业务 REST 仍可使用（前端已做非阻塞处理）

---

## 快速开始

### 1. 克隆仓库

```bash
git clone <你的仓库地址>.git
cd vending_machine
```

### 2. 初始化数据库

在 **Windows PowerShell** 中于项目根目录执行：

```powershell
.\0-一键初始化数据库.ps1
```

按提示输入 MySQL 主机（本机可直接回车）、用户名、密码。脚本会执行 `backend/src/main/resources/db/schema.sql`，创建库 **`vending_db`** 并写入测试商品与测试卡。

若找不到 `mysql.exe`，可设置环境变量 **`VENDING_MYSQL_EXE`** 指向完整路径，或使用参数 `-MysqlExe`，详见脚本内注释。

完成后请确认 `backend/src/main/resources/application.yml` 中 **数据源账号密码** 与本地 MySQL 一致。

### 3. 安装前端依赖

```bash
npm install
```

### 4. 启动后端

```bash
cd backend
# Windows 可用:
.\mvnw.cmd spring-boot:run
# 或已安装 Maven:
mvn spring-boot:run
```

默认监听 **http://127.0.0.1:8080**。

### 5. 启动前端

在项目根目录：

```bash
npm run dev
```

浏览器访问终端提示的地址（一般为 **http://127.0.0.1:5173**），默认进入 **刷卡页** `/kiosk/card`。

### 6. 前端环境变量（开发）

根目录 `.env.development` 示例：

```env
VITE_API_BASE_URL=http://localhost:8080
VITE_MQTT_WS_URL=ws://127.0.0.1:8083/mqtt
```

生产环境部署时请按实际域名修改，并重新执行 `npm run build`。

---

## 测试数据说明

初始化 SQL 中包含示例商品与两张测试校园卡（详见 `schema.sql`），例如：

- 卡号 **`2021001001`**、**`2021002002`**（具体余额以库内为准）

终端侧需先 **验证电子钱包** 再进入购物；重置数据可再次运行数据库初始化脚本（会重建表与种子数据）。

---

## 常用脚本（Windows）

| 脚本 | 说明 |
|------|------|
| `0-一键初始化数据库.ps1` | 建库、导表、测试数据 |
| `start-all.ps1` | 尝试启动本机 MySQL/EMQX 并拉起后端与前端（依赖本机环境） |

---

## 构建与检查

```bash
npm run build      # 类型检查 + Vite 生产构建
npm run type-check
```

---

## 推送到 GitHub（简要）

在本地项目根目录（若尚未初始化 Git）：

```bash
git init
git add .
git commit -m "Initial commit: vending machine full stack project"
```

在 GitHub 新建空仓库后：

```bash
git remote add origin https://github.com/<你的用户名>/<仓库名>.git
git branch -M main
git push -u origin main
```

**注意**：不要将真实数据库密码、生产密钥提交到仓库；`config/mysql.local.env` 已在 `.gitignore` 中。

---

## 许可证与声明

本项目用于 **学习、课程设计或毕设演示**。使用第三方组件请遵循其各自许可证。

如有问题，欢迎提 Issue 或 PR。
