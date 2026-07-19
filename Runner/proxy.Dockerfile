FROM python:3.13-alpine

RUN addgroup -S -g 10001 astra \
    && adduser -S -D -H -u 10001 -G astra astra

COPY proxy.py /app/proxy.py
USER 10001:10001

EXPOSE 3128
ENTRYPOINT ["python3", "/app/proxy.py"]
