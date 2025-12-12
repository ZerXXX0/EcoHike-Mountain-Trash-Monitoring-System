# Mountain Trail Trash Monitor

A complete full-stack solution for **offline-first mountain trail trash detection** using AI-powered mobile detection with GPS tracking, cloud synchronization, and a web dashboard for visualization.

## 🌟 Features

### Mobile App (Flutter)
- **Real-time trash detection** using YOLOv12 TFLite inference
- **9 trash categories**: plastic bottle, can, paper, plastic bag, wrapper, cigarette, glass, organic, other
- **GPS location tracking** for each detection
- **Offline-first architecture** with SQLite local storage
- **Auto-sync** when connectivity is restored
- **Camera integration** with live bounding box overlay

### Backend (FastAPI)
- **RESTful API** for data synchronization
- **PostgreSQL/SQLite** database support
- **Heatmap endpoint** for geographic visualization
- **Image storage** with automatic thumbnail generation
- **Statistics API** for dashboard metrics

### Dashboard (React)
- **Interactive heatmap** showing detection hotspots
- **Statistics dashboard** with charts and metrics
- **Detection browser** with filters and pagination
- **Real-time updates** and responsive design

### ML Tools
- **PyTorch → TFLite** conversion pipeline
- **INT8/FP16 quantization** for smaller models
- **Postprocessing utilities** for mobile integration
- **Test inference** scripts for validation

## 📁 Project Structure

```
adikaruy/
├── lib/                    # Flutter mobile app
│   ├── main.dart           # App entry point
│   ├── models/             # Data models
│   ├── screens/            # UI screens
│   ├── services/           # Business logic
│   ├── utils/              # Utilities
│   └── widgets/            # Reusable widgets
├── backend/                # FastAPI backend
│   ├── app/
│   │   ├── main.py         # API entry point
│   │   ├── api/            # Route handlers
│   │   ├── crud/           # Database operations
│   │   ├── models/         # SQLAlchemy models
│   │   ├── schemas/        # Pydantic schemas
│   │   └── services/       # Business services
│   ├── alembic/            # Database migrations
│   └── Dockerfile
├── dashboard/              # React dashboard
│   ├── src/
│   │   ├── components/     # UI components
│   │   ├── pages/          # Page views
│   │   ├── services/       # API client
│   │   └── types/          # TypeScript types
│   └── Dockerfile
├── tools/                  # ML conversion tools
│   ├── convert_to_tflite.py
│   ├── test_inference.py
│   ├── postprocess.py
│   └── quantization.py
├── docker-compose.yml      # Full stack deployment
└── README.md
```

## 🚀 Quick Start

### Prerequisites

- Flutter 3.16+
- Python 3.10+
- Node.js 18+
- Docker & Docker Compose (optional)

### 1. Mobile App

```bash
# Install dependencies
flutter pub get

# Add your TFLite model
mkdir -p assets/models
cp your-yolov12.tflite assets/models/yolov12.tflite

# Run on device
flutter run
```

### 2. Backend

```bash
cd backend

# Create virtual environment
python -m venv venv
source venv/bin/activate  # or venv\Scripts\activate on Windows

# Install dependencies
pip install -r requirements.txt

# Configure environment
cp .env.example .env

# Run development server
uvicorn app.main:app --reload
```

### 3. Dashboard

```bash
cd dashboard

# Install dependencies
npm install

# Configure environment
cp .env.example .env

# Run development server
npm run dev
```

### 4. Docker Deployment

```bash
# Start all services
docker-compose up -d

# View logs
docker-compose logs -f
```

Services will be available at:
- **Backend API**: http://localhost:8000
- **Dashboard**: http://localhost:3000
- **API Docs**: http://localhost:8000/docs

## 🔧 Configuration

### Mobile App

Configure in `lib/services/backend_service.dart` or via Settings screen:
- Backend URL
- API Key (optional)

### Backend

Environment variables (`.env`):
```env
DATABASE_URL=postgresql+asyncpg://user:pass@localhost:5432/db
SECRET_KEY=your-secret-key
API_KEY=optional-api-key
UPLOAD_DIR=./uploads
DEBUG=true
```

### Dashboard

Environment variables (`.env`):
```env
VITE_API_URL=http://localhost:8000
```

## 📊 API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/api/v1/health` | Health check |
| POST | `/api/v1/sync` | Sync detections from mobile |
| GET | `/api/v1/detections` | List detections (paginated) |
| GET | `/api/v1/detections/{id}` | Get single detection |
| DELETE | `/api/v1/detections/{id}` | Delete detection |
| GET | `/api/v1/heatmap` | Get heatmap data |
| GET | `/api/v1/stats` | Get statistics |

## 🤖 Model Conversion

Convert YOLOv12 PyTorch model to TFLite:

```bash
cd tools

# Install dependencies
pip install -r requirements.txt

# Convert with FP16 quantization
python convert_to_tflite.py \
    --weights path/to/yolov12.pt \
    --output yolov12.tflite \
    --quantize fp16

# Test inference
python test_inference.py \
    --model yolov12.tflite \
    --image test.jpg
```

## 📱 Mobile App Architecture

```
┌─────────────────────────────────────────────┐
│                   UI Layer                   │
│  (Screens, Widgets, State Management)        │
├─────────────────────────────────────────────┤
│               Service Layer                  │
│  DetectionService, SyncService, GpsService   │
├─────────────────────────────────────────────┤
│            Data Layer                        │
│  DbService (SQLite), BackendService (HTTP)   │
├─────────────────────────────────────────────┤
│           ML Layer                           │
│  TfliteService (YOLOv12 inference)          │
└─────────────────────────────────────────────┘
```

## 🔄 Sync Flow

1. **Detection made** → Saved to SQLite with `pending` status
2. **Connectivity restored** → SyncService triggers
3. **Batch upload** → POST to `/api/v1/sync`
4. **Success** → Status updated to `synced`
5. **Failure** → Status set to `failed`, retry later

## 🎨 Trash Categories

| ID | Name | Color |
|----|------|-------|
| 0 | Plastic Bottle | Blue |
| 1 | Can | Red |
| 2 | Paper | Orange |
| 3 | Plastic Bag | Purple |
| 4 | Wrapper | Pink |
| 5 | Cigarette | Gray |
| 6 | Glass | Cyan |
| 7 | Organic | Green |
| 8 | Other | Brown |

## 📝 Development

### Flutter

```bash
# Run tests
flutter test

# Build APK
flutter build apk --release

# Build iOS
flutter build ios --release
```

### Backend

```bash
# Run tests
pytest

# Create migration
alembic revision --autogenerate -m "description"

# Apply migrations
alembic upgrade head
```

### Dashboard

```bash
# Run tests
npm test

# Build for production
npm run build
```

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Commit your changes
4. Push to the branch
5. Open a Pull Request

## 📄 License

MIT License - see [LICENSE](LICENSE) for details.

## 🙏 Acknowledgments

- YOLOv12 by Ultralytics
- Flutter team for the excellent mobile framework
- FastAPI for the modern Python web framework
- React and Vite for the frontend tooling

