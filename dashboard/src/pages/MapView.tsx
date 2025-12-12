/**
 * Map View Page
 * 
 * Full-page heatmap visualization.
 */

import { useEffect, useState } from 'react';
import { Loader2, Calendar } from 'lucide-react';
import HeatMap from '../components/HeatMap';
import api from '../services/api';
import type { HeatmapResponse } from '../types';

export default function MapView() {
  const [heatmapData, setHeatmapData] = useState<HeatmapResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [dateRange, setDateRange] = useState<{ start?: string; end?: string }>({});

  useEffect(() => {
    loadHeatmapData();
  }, [dateRange]);

  const loadHeatmapData = async () => {
    try {
      setLoading(true);
      const data = await api.getHeatmap({
        start_date: dateRange.start,
        end_date: dateRange.end,
        precision: 3,
      });
      setHeatmapData(data);
    } catch (err) {
      console.error('Error loading heatmap:', err);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="h-full flex flex-col">
      {/* Header */}
      <div className="flex items-center justify-between mb-6">
        <div>
          <h1 className="text-2xl font-bold text-white">Heatmap</h1>
          <p className="text-gray-400">Geographic distribution of trash detections</p>
        </div>

        {/* Date filter */}
        <div className="flex items-center gap-4">
          <div className="flex items-center gap-2 bg-dark-400 px-4 py-2 rounded-lg">
            <Calendar className="w-4 h-4 text-gray-400" />
            <input
              type="date"
              value={dateRange.start?.split('T')[0] || ''}
              onChange={(e) => setDateRange(prev => ({
                ...prev,
                start: e.target.value ? `${e.target.value}T00:00:00` : undefined
              }))}
              className="bg-transparent text-white text-sm border-none outline-none"
              placeholder="Start date"
            />
            <span className="text-gray-500">to</span>
            <input
              type="date"
              value={dateRange.end?.split('T')[0] || ''}
              onChange={(e) => setDateRange(prev => ({
                ...prev,
                end: e.target.value ? `${e.target.value}T23:59:59` : undefined
              }))}
              className="bg-transparent text-white text-sm border-none outline-none"
              placeholder="End date"
            />
          </div>

          {heatmapData && (
            <div className="bg-dark-400 px-4 py-2 rounded-lg">
              <span className="text-gray-400 text-sm">Total: </span>
              <span className="text-white font-bold">{heatmapData.total_detections}</span>
            </div>
          )}
        </div>
      </div>

      {/* Map */}
      <div className="flex-1 bg-dark-400 rounded-xl overflow-hidden relative">
        {loading ? (
          <div className="absolute inset-0 flex items-center justify-center bg-dark-400">
            <Loader2 className="w-8 h-8 animate-spin text-primary-500" />
          </div>
        ) : heatmapData ? (
          <HeatMap points={heatmapData.points} bounds={heatmapData.bounds} />
        ) : (
          <div className="absolute inset-0 flex items-center justify-center">
            <p className="text-gray-500">No data available</p>
          </div>
        )}
      </div>

      {/* Legend */}
      <div className="mt-4 flex items-center justify-center gap-8">
        <div className="flex items-center gap-2">
          <div className="w-4 h-4 rounded-full bg-green-500" />
          <span className="text-sm text-gray-400">Low</span>
        </div>
        <div className="flex items-center gap-2">
          <div className="w-4 h-4 rounded-full bg-yellow-500" />
          <span className="text-sm text-gray-400">Medium</span>
        </div>
        <div className="flex items-center gap-2">
          <div className="w-4 h-4 rounded-full bg-red-500" />
          <span className="text-sm text-gray-400">High</span>
        </div>
      </div>
    </div>
  );
}
