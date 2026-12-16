FROM python:3.12-slim
WORKDIR /app
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY main.py record_merge.py import_export.py avito_inventory.py avito_service.py ./
CMD ["uvicorn","main:app","--host","0.0.0.0","--port","8080"]
