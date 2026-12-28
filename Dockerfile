FROM python:3.12-alpine

# 北京时间；ca-certificates 用于 HTTPS 校验，tzdata 用于容器内日期/日志
ENV PYTHONUNBUFFERED=1 \
    PYTHONUTF8=1 \
    TZ=Asia/Shanghai

ARG PUID=1000
ARG PGID=1000

RUN apk add --no-cache ca-certificates tzdata \
    && addgroup -g "${PGID}" yysbot \
    && adduser -D -u "${PUID}" -G yysbot -h /config -s /sbin/nologin yysbot \
    && mkdir -p /app /config \
    && chown -R yysbot:yysbot /app /config

WORKDIR /app

COPY yys_daily.py /app/yys_daily.py
COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod 0755 /usr/local/bin/entrypoint.sh

# 凭证、会话缓存与执行报告全部保存在此挂载目录
VOLUME ["/config"]

USER yysbot

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["--claim"]
