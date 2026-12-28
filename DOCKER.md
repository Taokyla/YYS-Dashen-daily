# Docker / GHCR 使用说明

本目录把 `yys_daily.py` 打包为无第三方 Python 依赖的轻量镜像，并通过 GitHub Actions 自动发布到 **GitHub Container Registry (GHCR)**。

镜像地址：`ghcr.io/asora1/yys-dashen-daily:latest`（同时提供 `main`、`v*` 版本和 commit SHA 标签，支持 `linux/amd64` 与 `linux/arm64`）。

## 一、通过工作流发布镜像

1. 将本仓库的 `Dockerfile`、`.dockerignore`、`docker/entrypoint.sh`、`.github/workflows/docker-publish.yml` 提交并推送到 `main` 分支；或打 `v*` 标签 / 在 Actions 页面手动触发 `Build and publish Docker image to GHCR`。
2. 工作流先执行 `python -m unittest discover -s tests -v`，通过后再用 `GITHUB_TOKEN` 登录 `ghcr.io` 构建并推送镜像（无需额外配置 Secrets）。
3. **首次发布后**：打开 GitHub → 右侧 Packages → 找到 `yys-dashen-daily` → Package settings → 将可见性改为 **Public**（否则拉取前需要 `docker login ghcr.io`，使用具备 `read:packages` 权限的 PAT）。

发布标签规则：`latest`（默认分支）、`main`、`v1.2.3`、`v1.2`、`sha-<commit>`。

## 二、快速开始（推荐 Compose）

在包含 `docker-compose.yml` 的目录执行：

```bash
# 1. 拉取镜像并生成空白配置（不会联网、不会覆盖已有配置）
docker compose pull
docker compose run --rm yys-daily --init

# 2. 按 README 说明，从已登录浏览器把 cookie / device_id / uid / xsrf_token
#    等填入宿主机 ./config/config.json（Linux 建议 chmod 600 config/config.json）

# 3. 仅查询，确认角色与会员等级无误
docker compose run --rm yys-daily --check

# 4. 实际领取
docker compose run --rm yys-daily --claim
```

容器固定使用 `/config/config.json`，对应宿主机 `./config`；会话缓存 `config.session.cookies`、脱敏报告 `config.last-run.json` 和锁文件也都保存在该目录，重建容器不会丢失。

## 三、容器内定时运行（每天北京时间 00:10）

```bash
docker compose --profile schedule up -d yys-daily-scheduler
docker compose logs -f yys-daily-scheduler
```

自定义执行时间或调试间隔（在 `docker-compose.yml` 的 `environment` 中取消注释，或用 `.env` 传入）：

```yaml
environment:
  YYS_RUN_TIME: "00:10"          # 北京时间 HH:MM，默认 00:10
  YYS_INTERVAL_SECONDS: "3600"   # 设置后改为固定间隔执行（优先级高于 YYS_RUN_TIME）
```

也可以用宿主机 cron 触发一次性容器，无需常驻进程：

```cron
10 0 * * * cd /opt/yys-daily && docker compose run --rm yys-daily --claim >> /opt/yys-daily/cron.log 2>&1
```

## 四、权限问题排查（如 iStoreOS / OpenWrt 只有 root 用户）

出现 `无法访问配置目录或获取运行锁，请检查文件权限` 或 `无法保存执行报告` 时，通常是容器默认以非 root（UID/GID 1000）运行，无法读写 root 属主的 `./config`。两种解决方式任选其一：

**方式 A：以 root 身份运行容器（最简单，适合只有 root 的路由器）**

在 `docker-compose.yml` 同目录创建 `.env`：

```dotenv
YYS_UID=0
YYS_GID=0
```

然后重新执行 `docker compose run --rm yys-daily --check`，无需重建镜像。也可以临时验证：`docker compose run --rm --user 0:0 yys-daily --check`。

**方式 B：保持非 root，把配置目录交给 UID 1000**

```bash
chown -R 1000:1000 ./config
chmod 700 ./config
chmod 600 ./config/config.json
```

## 五、本地构建（不依赖 GHCR）

```bash
docker compose -f docker-compose.yml -f docker-compose.build.yml build
docker compose -f docker-compose.yml -f docker-compose.build.yml run --rm yys-daily --check
```

Linux 宿主机如遇到 `./config` 权限问题，可指定与宿主机一致的 UID/GID 重新构建：

```bash
PUID=$(id -u) PGID=$(id -g) docker compose -f docker-compose.yml -f docker-compose.build.yml build
```

等价的纯 `docker run` 用法：

```bash
docker run --rm --user "$(id -u):$(id -g)" -v "$(pwd)/config:/config" -e TZ=Asia/Shanghai \
  ghcr.io/asora1/yys-dashen-daily:latest --check
```

## 六、入口参数与环境变量

| 参数 | 说明 |
| --- | --- |
| `--init` | 生成空白配置，已存在则不覆盖 |
| `--check` | 仅查询状态（默认脚本行为） |
| `--claim` | 领取主签到及符合条件的日/周/月礼包（镜像默认 CMD） |
| `--schedule` | 常驻定时模式，每天北京时间 00:10 执行 `--claim` |
| 其他参数 | 直接透传给 `yys_daily.py`，例如 `--config /config/other.json` |

| 环境变量 | 默认值 | 说明 |
| --- | --- | --- |
| `YYS_CONFIG` | `/config/config.json` | 容器内配置文件路径 |
| `YYS_RUN_TIME` | `00:10` | 定时模式的北京时间 `HH:MM` |
| `YYS_INTERVAL_SECONDS` | 空 | 间隔秒数，设置后按间隔执行 |
| `TZ` | `Asia/Shanghai` | 容器时区 |
| `IMAGE` | `ghcr.io/asora1/yys-dashen-daily:latest` | Compose 使用的镜像 |
| `YYS_UID` / `YYS_GID` | `1000` / `1000` | Compose 中容器的运行 UID/GID；root-only 主机设为 `0` / `0` |

## 七、安全提示

- 镜像只复制 `yys_daily.py` 与入口脚本，`config/`、`.git`、报告与会话文件均被 `.dockerignore` 排除，**凭证不会进入镜像层**。
- 容器默认以非 root 用户 `yysbot`（UID/GID 1000，可构建时通过 `PUID`/`PGID` 调整，运行时可通过 `YYS_UID`/`YYS_GID` 覆盖）运行，脚本生成的配置与会话文件权限为 `600`。
- 不要把 `config/config.json`、`config.session.cookies` 上传到公开仓库或分享给他人；`.gitignore` 已忽略 `config/` 下除 `.gitkeep` 外的全部文件。
