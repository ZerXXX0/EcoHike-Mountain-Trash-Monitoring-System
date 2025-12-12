/**
 * Detections Page
 * 
 * Browse and filter all detection records.
 */

import { useEffect, useState } from 'react';
import { Filter, Loader2 } from 'lucide-react';
import DetectionList from '../components/DetectionList';
import api from '../services/api';
import type { Detection, DetectionFilter } from '../types';
import { TRASH_CLASSES } from '../types';

export default function Detections() {
  const [detections, setDetections] = useState<Detection[]>([]);
  const [total, setTotal] = useState(0);
  const [page, setPage] = useState(1);
  const [loading, setLoading] = useState(true);
  const [showFilters, setShowFilters] = useState(false);
  
  // Filter state
  const [filter, setFilter] = useState<DetectionFilter>({
    page: 1,
    page_size: 12,
  });

  useEffect(() => {
    loadDetections();
  }, [filter]);

  const loadDetections = async () => {
    try {
      setLoading(true);
      const data = await api.getDetections(filter);
      setDetections(data.items);
      setTotal(data.total);
      setPage(data.page);
    } catch (err) {
      console.error('Error loading detections:', err);
    } finally {
      setLoading(false);
    }
  };

  const handlePageChange = (newPage: number) => {
    setFilter((prev) => ({ ...prev, page: newPage }));
  };

  const handleFilterChange = (key: keyof DetectionFilter, value: unknown) => {
    setFilter((prev) => ({ ...prev, [key]: value, page: 1 }));
  };

  const clearFilters = () => {
    setFilter({ page: 1, page_size: 12 });
  };

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold text-white">Detections</h1>
          <p className="text-gray-400">Browse all trash detection records</p>
        </div>
        
        <button
          onClick={() => setShowFilters(!showFilters)}
          className={`flex items-center gap-2 px-4 py-2 rounded-lg transition-colors ${
            showFilters ? 'bg-primary-500 text-white' : 'bg-dark-400 text-gray-400 hover:text-white'
          }`}
        >
          <Filter className="w-4 h-4" />
          <span>Filters</span>
        </button>
      </div>

      {/* Filters */}
      {showFilters && (
        <div className="bg-dark-400 rounded-xl p-6">
          <div className="grid grid-cols-1 md:grid-cols-3 lg:grid-cols-4 gap-4">
            {/* Date range */}
            <div>
              <label className="block text-sm text-gray-400 mb-2">Start Date</label>
              <input
                type="date"
                value={filter.start_date?.split('T')[0] || ''}
                onChange={(e) => handleFilterChange('start_date', e.target.value ? `${e.target.value}T00:00:00` : undefined)}
                className="w-full px-3 py-2 bg-dark-300 border border-gray-700 rounded-lg text-white"
              />
            </div>
            
            <div>
              <label className="block text-sm text-gray-400 mb-2">End Date</label>
              <input
                type="date"
                value={filter.end_date?.split('T')[0] || ''}
                onChange={(e) => handleFilterChange('end_date', e.target.value ? `${e.target.value}T23:59:59` : undefined)}
                className="w-full px-3 py-2 bg-dark-300 border border-gray-700 rounded-lg text-white"
              />
            </div>

            {/* Class filter */}
            <div>
              <label className="block text-sm text-gray-400 mb-2">Trash Type</label>
              <select
                value={filter.class_ids?.[0] ?? ''}
                onChange={(e) => handleFilterChange('class_ids', e.target.value ? [parseInt(e.target.value)] : undefined)}
                className="w-full px-3 py-2 bg-dark-300 border border-gray-700 rounded-lg text-white"
              >
                <option value="">All Types</option>
                {Object.entries(TRASH_CLASSES).map(([id, { name }]) => (
                  <option key={id} value={id}>
                    {name}
                  </option>
                ))}
              </select>
            </div>

            {/* Has location */}
            <div>
              <label className="block text-sm text-gray-400 mb-2">Location</label>
              <select
                value={filter.has_location === undefined ? '' : filter.has_location.toString()}
                onChange={(e) => handleFilterChange('has_location', e.target.value === '' ? undefined : e.target.value === 'true')}
                className="w-full px-3 py-2 bg-dark-300 border border-gray-700 rounded-lg text-white"
              >
                <option value="">Any</option>
                <option value="true">With GPS</option>
                <option value="false">Without GPS</option>
              </select>
            </div>
          </div>

          <div className="flex justify-end mt-4">
            <button
              onClick={clearFilters}
              className="px-4 py-2 text-gray-400 hover:text-white"
            >
              Clear Filters
            </button>
          </div>
        </div>
      )}

      {/* Results */}
      {loading ? (
        <div className="flex items-center justify-center py-12">
          <Loader2 className="w-8 h-8 animate-spin text-primary-500" />
        </div>
      ) : (
        <DetectionList
          detections={detections}
          total={total}
          page={page}
          pageSize={filter.page_size || 12}
          onPageChange={handlePageChange}
        />
      )}
    </div>
  );
}
