FROM python:3.13-slim
WORKDIR /app
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .
ARG APP_VERSION=local
ENV APP_VERSION=$APP_VERSION
USER 10001:10001
EXPOSE 8000
CMD ["python", "app.py"]
