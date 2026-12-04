FROM python:3.11-slim

WORKDIR /app

COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt

COPY python/ ./python/

ENV PORT=8000
ENV APP_TIMEZONE_OFFSET_HOURS=7

EXPOSE 8000

CMD ["sh", "-c", "uvicorn python.main:app --host 0.0.0.0 --port ${PORT:-8000}"]
