/**
 * HeatMap Component
 * 
 * Leaflet-based heatmap visualization.
 */

import { useEffect, useMemo } from 'react';
import { MapContainer, TileLayer, CircleMarker, Popup, useMap } from 'react-leaflet';
import type { HeatmapPoint } from '../types';
import { TRASH_CLASSES } from '../types';
import 'leaflet/dist/leaflet.css';

interface HeatMapProps {
  points: HeatmapPoint[];
  bounds?: {
    min_lat?: number;
    max_lat?: number;
    min_lng?: number;
    max_lng?: number;
  };
}

// Component to fit map to bounds
function FitBounds({ bounds }: { bounds: HeatMapProps['bounds'] }) {
  const map = useMap();

  useEffect(() => {
    if (bounds?.min_lat && bounds?.max_lat && bounds?.min_lng && bounds?.max_lng) {
      map.fitBounds([
        [bounds.min_lat, bounds.min_lng],
        [bounds.max_lat, bounds.max_lng],
      ], { padding: [50, 50] });
    }
  }, [map, bounds]);

  return null;
}

export default function HeatMap({ points, bounds }: HeatMapProps) {
  // Calculate circle size based on count
  const getRadius = (count: number) => {
    const maxCount = Math.max(...points.map(p => p.count), 1);
    const minRadius = 10;
    const maxRadius = 40;
    return minRadius + (count / maxCount) * (maxRadius - minRadius);
  };

  // Get color based on count (green -> yellow -> red)
  const getColor = (count: number) => {
    const maxCount = Math.max(...points.map(p => p.count), 1);
    const ratio = count / maxCount;
    
    if (ratio < 0.33) return '#22c55e'; // Green
    if (ratio < 0.66) return '#eab308'; // Yellow
    return '#ef4444'; // Red
  };

  // Default center (Indonesia mountains approximate)
  const defaultCenter: [number, number] = [-6.9, 110.4];
  const center = useMemo(() => {
    if (bounds?.min_lat && bounds?.max_lat && bounds?.min_lng && bounds?.max_lng) {
      return [
        (bounds.min_lat + bounds.max_lat) / 2,
        (bounds.min_lng + bounds.max_lng) / 2,
      ] as [number, number];
    }
    if (points.length > 0) {
      return [points[0].latitude, points[0].longitude] as [number, number];
    }
    return defaultCenter;
  }, [points, bounds]);

  return (
    <MapContainer
      center={center}
      zoom={10}
      className="h-full w-full rounded-xl"
      style={{ minHeight: '400px' }}
    >
      <TileLayer
        attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>'
        url="https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png"
      />

      {bounds && <FitBounds bounds={bounds} />}

      {points.map((point, index) => (
        <CircleMarker
          key={index}
          center={[point.latitude, point.longitude]}
          radius={getRadius(point.count)}
          pathOptions={{
            color: getColor(point.count),
            fillColor: getColor(point.count),
            fillOpacity: 0.6,
            weight: 2,
          }}
        >
          <Popup>
            <div className="p-2">
              <p className="font-bold text-lg">{point.count} items</p>
              <p className="text-sm text-gray-600 mb-2">
                {point.latitude.toFixed(4)}, {point.longitude.toFixed(4)}
              </p>
              {Object.entries(point.class_breakdown).length > 0 && (
                <div className="border-t pt-2 mt-2">
                  <p className="text-xs font-medium mb-1">Breakdown:</p>
                  {Object.entries(point.class_breakdown).map(([className, count]) => (
                    <div key={className} className="flex justify-between text-xs">
                      <span>{className.replace(/_/g, ' ')}</span>
                      <span className="font-medium">{count}</span>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </Popup>
        </CircleMarker>
      ))}
    </MapContainer>
  );
}
