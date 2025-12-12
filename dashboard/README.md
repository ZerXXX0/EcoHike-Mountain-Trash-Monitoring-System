# Mountain Trash Monitor - React Dashboard

Modern React dashboard for visualizing mountain trail trash detection data.

## Features

- **Heatmap Visualization** - Interactive map showing detection hotspots
- **Statistics Dashboard** - Charts and metrics for trash detection data
- **Detection Browser** - Browse and filter all detection records
- **Real-time Updates** - Auto-refresh for live monitoring

## Tech Stack

- React 18 with TypeScript
- Vite for fast development
- Leaflet for maps
- Recharts for data visualization
- Tailwind CSS for styling
- Axios for API communication

## Quick Start

### 1. Install Dependencies

```bash
cd dashboard
npm install
```

### 2. Configure Environment

```bash
cp .env.example .env
# Edit .env with your backend URL
```

### 3. Start Development Server

```bash
npm run dev
```

Open [http://localhost:5173](http://localhost:5173) in your browser.

## Project Structure

```
dashboard/
├── public/
├── src/
│   ├── components/
│   │   ├── Header.tsx
│   │   ├── Sidebar.tsx
│   │   ├── HeatMap.tsx
│   │   ├── StatsCards.tsx
│   │   ├── DetectionList.tsx
│   │   ├── DetectionCard.tsx
│   │   └── Charts.tsx
│   ├── pages/
│   │   ├── Dashboard.tsx
│   │   ├── Detections.tsx
│   │   ├── Map.tsx
│   │   └── Settings.tsx
│   ├── services/
│   │   └── api.ts
│   ├── types/
│   │   └── index.ts
│   ├── App.tsx
│   ├── main.tsx
│   └── index.css
├── package.json
├── vite.config.ts
├── tailwind.config.js
├── tsconfig.json
└── Dockerfile
```

## Building for Production

```bash
npm run build
```

Static files will be generated in the `dist` folder.

## Docker Deployment

```bash
docker build -t trash-monitor-dashboard .
docker run -p 3000:80 trash-monitor-dashboard
```

## Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| VITE_API_URL | http://localhost:8000 | Backend API URL |
| VITE_MAP_TILE_URL | OpenStreetMap | Map tile server URL |

## License

MIT
