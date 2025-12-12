/**
 * TypeScript Type Definitions
 */

// =============================================================================
// API Types
// =============================================================================

export interface BoundingBox {
  id: number;
  x: number;
  y: number;
  width: number;
  height: number;
  class_id: number;
  class_name: string;
  confidence: number;
}

export interface Detection {
  id: string;
  created_at: string;
  synced_at: string;
  device_created_at: string | null;
  latitude: number | null;
  longitude: number | null;
  altitude: number | null;
  accuracy: number | null;
  image_url: string | null;
  thumbnail_url: string | null;
  device_id: string | null;
  detection_count: number;
  bounding_boxes: BoundingBox[];
}

export interface DetectionListResponse {
  items: Detection[];
  total: number;
  page: number;
  page_size: number;
  pages: number;
}

export interface HeatmapPoint {
  latitude: number;
  longitude: number;
  count: number;
  class_breakdown: Record<string, number>;
}

export interface HeatmapResponse {
  points: HeatmapPoint[];
  total_detections: number;
  bounds: {
    min_lat?: number;
    max_lat?: number;
    min_lng?: number;
    max_lng?: number;
  };
}

export interface StatsResponse {
  total_detections: number;
  total_items: number;
  detections_today: number;
  detections_this_week: number;
  detections_this_month: number;
  class_breakdown: Record<string, number>;
  recent_activity: Array<{
    date: string;
    count: number;
  }>;
}

// =============================================================================
// Filter Types
// =============================================================================

export interface DetectionFilter {
  start_date?: string;
  end_date?: string;
  class_ids?: number[];
  min_confidence?: number;
  has_location?: boolean;
  device_id?: string;
  page?: number;
  page_size?: number;
}

// =============================================================================
// Constants
// =============================================================================

export const TRASH_CLASSES: Record<number, { name: string; color: string }> = {
  0: { name: 'Plastic Bottle', color: '#3B82F6' },
  1: { name: 'Can', color: '#EF4444' },
  2: { name: 'Paper', color: '#F59E0B' },
  3: { name: 'Plastic Bag', color: '#8B5CF6' },
  4: { name: 'Wrapper', color: '#EC4899' },
  5: { name: 'Cigarette', color: '#6B7280' },
  6: { name: 'Glass', color: '#06B6D4' },
  7: { name: 'Organic', color: '#10B981' },
  8: { name: 'Other', color: '#78716C' },
};

export const CLASS_COLORS = Object.values(TRASH_CLASSES).map(c => c.color);
