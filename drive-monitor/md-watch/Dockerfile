FROM alpine:3.20
LABEL org.opencontainers.image.source="https://github.com/jdarby6/zimaos-drive-monitor" \
      org.opencontainers.image.description="md-watch: mdadm RAID, SMART and bad-sector alerts via ntfy" \
      org.opencontainers.image.licenses="MIT"
RUN apk add --no-cache bash curl smartmontools tzdata
COPY lib/ /app/lib/
COPY bin/ /app/bin/
COPY tests/fixtures/ /fixtures/
COPY crontab /etc/crontabs/root
COPY entrypoint.sh /app/entrypoint.sh
RUN chmod +x /app/bin/* /app/entrypoint.sh
ENV PATH="/app/bin:$PATH" LIB_DIR=/app/lib STATE_DIR=/state
ENTRYPOINT ["/app/entrypoint.sh"]
