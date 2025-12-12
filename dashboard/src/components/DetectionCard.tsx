/**
 * Detection Card Component
 * 
 * Card display for individual detection records.
 */

import { MapPin, Clock, Trash2 } from 'lucide-react';
import type { Detection } from '../types';
import { TRASH_CLASSES } from '../types';

interface DetectionCardProps {
  detection: Detection;
  onClick?: () => void;
}

export default function DetectionCard({ detection, onClick }: DetectionCardProps) {
  const formatDate = (dateStr: string | null) => {
    if (!dateStr) return 'Unknown';
    return new Date(dateStr).toLocaleDateString('en-US', {
      month: 'short',
      day: 'numeric',
      hour: '2-digit',
      minute: '2-digit',
    });
  };

  const getClassColor = (classId: number) => {
    return TRASH_CLASSES[classId]?.color || '#78716C';
  };

  return (
    <div
      onClick={onClick}
      className="bg-dark-400 rounded-xl overflow-hidden card-hover cursor-pointer"
    >
      {/* Image */}
      <div className="aspect-video bg-dark-300 relative">
        {detection.thumbnail_url ? (
          <img
            src={detection.thumbnail_url}
            alt="Detection"
            className="w-full h-full object-cover"
          />
        ) : (
          <div className="w-full h-full flex items-center justify-center">
            <Trash2 className="w-12 h-12 text-gray-600" />
          </div>
        )}
        
        {/* Detection count badge */}
        <div className="absolute top-2 right-2 bg-primary-500 text-white text-xs font-bold px-2 py-1 rounded-full">
          {detection.detection_count} items
        </div>
      </div>

      {/* Content */}
      <div className="p-4">
        {/* Class chips */}
        <div className="flex flex-wrap gap-1 mb-3">
          {detection.bounding_boxes.slice(0, 3).map((bbox, i) => (
            <span
              key={i}
              className="text-xs px-2 py-0.5 rounded-full"
              style={{
                backgroundColor: `${getClassColor(bbox.class_id)}20`,
                color: getClassColor(bbox.class_id),
              }}
            >
              {bbox.class_name.replace(/_/g, ' ')}
            </span>
          ))}
          {detection.bounding_boxes.length > 3 && (
            <span className="text-xs px-2 py-0.5 rounded-full bg-gray-700 text-gray-400">
              +{detection.bounding_boxes.length - 3}
            </span>
          )}
        </div>

        {/* Meta info */}
        <div className="flex items-center gap-4 text-xs text-gray-400">
          <div className="flex items-center gap-1">
            <Clock className="w-3 h-3" />
            <span>{formatDate(detection.device_created_at)}</span>
          </div>
          
          {detection.latitude && detection.longitude && (
            <div className="flex items-center gap-1">
              <MapPin className="w-3 h-3" />
              <span>
                {detection.latitude.toFixed(4)}, {detection.longitude.toFixed(4)}
              </span>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
