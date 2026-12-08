FROM alpine:3.20
RUN apk add --no-cache bash curl smartmontools tzdata
COPY lib/ /app/lib/
COPY bin/ /app/bin/
COPY tests/fixtures/ /fixtures/
COPY crontab /etc/crontabs/root
COPY entrypoint.sh /app/entrypoint.sh
RUN chmod +x /app/bin/* /app/entrypoint.sh
ENV PATH="/app/bin:$PATH" LIB_DIR=/app/lib STATE_DIR=/state
ENTRYPOINT ["/app/entrypoint.sh"]
