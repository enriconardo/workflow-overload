FROM python:3-slim

RUN useradd --system --uid 10001 --no-create-home overload \
    && mkdir /data && chown overload /data
WORKDIR /app
COPY schema.py store.py server.py ./
USER overload

ENV OVERLOAD_DB=/data/overload.db \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1
EXPOSE 8080
CMD ["python3", "server.py"]
