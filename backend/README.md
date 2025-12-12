# Mountain Trash Monitor - FastAPI Backend

Python FastAPI backend for the Mountain Trash Monitor mobile application.

## Features

- **RESTful API** for detection data synchronization
- **PostgreSQL/SQLite** database support
- **Alembic** database migrations
- **Heatmap endpoint** for geographic visualization
- **Image storage** with thumbnail generation
- **JWT authentication** (optional)

## Quick Start

### 1. Install Dependencies

```bash
cd backend
pip install -r requirements.txt
```

### 2. Configure Environment

```bash
cp .env.example .env
# Edit .env with your database settings
```

### 3. Run Database Migrations

```bash
alembic upgrade head
```

### 4. Start Development Server

```bash
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

## API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/api/v1/health` | Health check |
| POST | `/api/v1/sync` | Sync detections from mobile |
| GET | `/api/v1/detections` | List detections with filters |
| GET | `/api/v1/detections/{id}` | Get single detection |
| DELETE | `/api/v1/detections/{id}` | Delete detection |
| GET | `/api/v1/heatmap` | Get heatmap data |
| GET | `/api/v1/stats` | Get statistics |

## Project Structure

```
backend/
├── app/
│   ├── __init__.py
│   ├── main.py           # FastAPI app entry
│   ├── config.py         # Settings configuration
│   ├── database.py       # Database connection
│   ├── models/
│   │   ├── __init__.py
│   │   └── detection.py  # SQLAlchemy models
│   ├── schemas/
│   │   ├── __init__.py
│   │   └── detection.py  # Pydantic schemas
│   ├── crud/
│   │   ├── __init__.py
│   │   └── detection.py  # Database operations
│   ├── api/
│   │   ├── __init__.py
│   │   └── routes.py     # API routes
│   └── services/
│       ├── __init__.py
│       └── image_service.py
├── alembic/
│   ├── env.py
│   └── versions/
├── tests/
├── alembic.ini
├── requirements.txt
├── Dockerfile
└── docker-compose.yml
```

## Docker Deployment

```bash
docker-compose up -d
```

## Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| DATABASE_URL | sqlite:///./data/app.db | Database connection string |
| SECRET_KEY | changeme | JWT secret key |
| API_KEY | | Optional API key for mobile auth |
| UPLOAD_DIR | ./uploads | Image upload directory |
| MAX_UPLOAD_SIZE | 10485760 | Max upload size (10MB) |
| DEBUG | false | Debug mode |

## License

MIT
