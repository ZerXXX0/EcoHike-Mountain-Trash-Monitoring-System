/**
 * Stats Cards Component
 * 
 * Dashboard statistics cards.
 */

import { TrendingUp, TrendingDown, Camera, Trash2, MapPin, Calendar } from 'lucide-react';

interface StatsCardProps {
  title: string;
  value: string | number;
  change?: number;
  icon: React.ReactNode;
  color?: string;
}

function StatsCard({ title, value, change, icon, color = 'primary' }: StatsCardProps) {
  const colorClasses: Record<string, string> = {
    primary: 'bg-primary-500/10 text-primary-500',
    blue: 'bg-blue-500/10 text-blue-500',
    orange: 'bg-orange-500/10 text-orange-500',
    purple: 'bg-purple-500/10 text-purple-500',
  };

  return (
    <div className="bg-dark-400 rounded-xl p-6 card-hover">
      <div className="flex items-start justify-between">
        <div>
          <p className="text-gray-400 text-sm">{title}</p>
          <p className="text-2xl font-bold text-white mt-1">{value}</p>
          {change !== undefined && (
            <div className={`flex items-center gap-1 mt-2 text-sm ${change >= 0 ? 'text-green-500' : 'text-red-500'}`}>
              {change >= 0 ? <TrendingUp className="w-4 h-4" /> : <TrendingDown className="w-4 h-4" />}
              <span>{Math.abs(change)}% from last week</span>
            </div>
          )}
        </div>
        <div className={`p-3 rounded-lg ${colorClasses[color]}`}>
          {icon}
        </div>
      </div>
    </div>
  );
}

interface StatsCardsProps {
  totalDetections: number;
  totalItems: number;
  detectionsToday: number;
  detectionsThisWeek: number;
}

export default function StatsCards({
  totalDetections,
  totalItems,
  detectionsToday,
  detectionsThisWeek,
}: StatsCardsProps) {
  return (
    <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6">
      <StatsCard
        title="Total Detections"
        value={totalDetections.toLocaleString()}
        icon={<Camera className="w-6 h-6" />}
        color="primary"
      />
      <StatsCard
        title="Total Items Found"
        value={totalItems.toLocaleString()}
        icon={<Trash2 className="w-6 h-6" />}
        color="blue"
      />
      <StatsCard
        title="Today"
        value={detectionsToday}
        icon={<Calendar className="w-6 h-6" />}
        color="orange"
      />
      <StatsCard
        title="This Week"
        value={detectionsThisWeek}
        icon={<MapPin className="w-6 h-6" />}
        color="purple"
      />
    </div>
  );
}
