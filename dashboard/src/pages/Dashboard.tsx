/**
 * Dashboard Page
 * 
 * Main dashboard with stats, charts, and recent detections.
 */

import { useEffect, useState } from 'react';
import StatsCards from '../components/StatsCards';
import { ActivityChart, ClassBreakdownChart } from '../components/Charts';
import DetectionCard from '../components/DetectionCard';
import api from '../services/api';
import type { StatsResponse, Detection } from '../types';
import { Loader2 } from 'lucide-react';

export default function Dashboard() {
  const [stats, setStats] = useState<StatsResponse | null>(null);
  const [recentDetections, setRecentDetections] = useState<Detection[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    loadData();
  }, []);

  const loadData = async () => {
    try {
      setLoading(true);
      setError(null);

      const [statsData, detectionsData] = await Promise.all([
        api.getStats(),
        api.getDetections({ page: 1, page_size: 4 }),
      ]);

      setStats(statsData);
      setRecentDetections(detectionsData.items);
    } catch (err) {
      console.error('Error loading dashboard:', err);
      setError('Failed to load dashboard data');
    } finally {
      setLoading(false);
    }
  };

  if (loading) {
    return (
      <div className="flex items-center justify-center h-full">
        <Loader2 className="w-8 h-8 animate-spin text-primary-500" />
      </div>
    );
  }

  if (error) {
    return (
      <div className="flex flex-col items-center justify-center h-full gap-4">
        <p className="text-red-500">{error}</p>
        <button
          onClick={loadData}
          className="px-4 py-2 bg-primary-500 text-white rounded-lg hover:bg-primary-600"
        >
          Retry
        </button>
      </div>
    );
  }

  return (
    <div className="space-y-6">
      {/* Page header */}
      <div>
        <h1 className="text-2xl font-bold text-white">Dashboard</h1>
        <p className="text-gray-400">Overview of trash detection activity</p>
      </div>

      {/* Stats cards */}
      {stats && (
        <StatsCards
          totalDetections={stats.total_detections}
          totalItems={stats.total_items}
          detectionsToday={stats.detections_today}
          detectionsThisWeek={stats.detections_this_week}
        />
      )}

      {/* Charts */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        {stats && <ActivityChart data={stats.recent_activity} />}
        {stats && <ClassBreakdownChart data={stats.class_breakdown} />}
      </div>

      {/* Recent detections */}
      <div>
        <div className="flex items-center justify-between mb-4">
          <h2 className="text-lg font-semibold text-white">Recent Detections</h2>
          <a
            href="/detections"
            className="text-primary-500 hover:text-primary-400 text-sm"
          >
            View all →
          </a>
        </div>
        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6">
          {recentDetections.map((detection) => (
            <DetectionCard key={detection.id} detection={detection} />
          ))}
        </div>
      </div>
    </div>
  );
}
