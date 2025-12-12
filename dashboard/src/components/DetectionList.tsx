/**
 * Detection List Component
 * 
 * Grid list of detection cards with pagination.
 */

import { useState } from 'react';
import { ChevronLeft, ChevronRight } from 'lucide-react';
import DetectionCard from './DetectionCard';
import type { Detection } from '../types';

interface DetectionListProps {
  detections: Detection[];
  total: number;
  page: number;
  pageSize: number;
  onPageChange: (page: number) => void;
  onDetectionClick?: (detection: Detection) => void;
}

export default function DetectionList({
  detections,
  total,
  page,
  pageSize,
  onPageChange,
  onDetectionClick,
}: DetectionListProps) {
  const totalPages = Math.ceil(total / pageSize);

  return (
    <div className="space-y-6">
      {/* Grid */}
      <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-6">
        {detections.map((detection) => (
          <DetectionCard
            key={detection.id}
            detection={detection}
            onClick={() => onDetectionClick?.(detection)}
          />
        ))}
      </div>

      {/* Empty state */}
      {detections.length === 0 && (
        <div className="text-center py-12 text-gray-500">
          <p>No detections found</p>
        </div>
      )}

      {/* Pagination */}
      {totalPages > 1 && (
        <div className="flex items-center justify-between">
          <p className="text-sm text-gray-400">
            Showing {(page - 1) * pageSize + 1} - {Math.min(page * pageSize, total)} of {total}
          </p>

          <div className="flex items-center gap-2">
            <button
              onClick={() => onPageChange(page - 1)}
              disabled={page === 1}
              className="p-2 rounded-lg bg-dark-400 text-gray-400 hover:text-white disabled:opacity-50 disabled:cursor-not-allowed"
            >
              <ChevronLeft className="w-5 h-5" />
            </button>

            {Array.from({ length: Math.min(5, totalPages) }, (_, i) => {
              let pageNum;
              if (totalPages <= 5) {
                pageNum = i + 1;
              } else if (page <= 3) {
                pageNum = i + 1;
              } else if (page >= totalPages - 2) {
                pageNum = totalPages - 4 + i;
              } else {
                pageNum = page - 2 + i;
              }

              return (
                <button
                  key={pageNum}
                  onClick={() => onPageChange(pageNum)}
                  className={`w-10 h-10 rounded-lg text-sm font-medium transition-colors ${
                    page === pageNum
                      ? 'bg-primary-500 text-white'
                      : 'bg-dark-400 text-gray-400 hover:text-white'
                  }`}
                >
                  {pageNum}
                </button>
              );
            })}

            <button
              onClick={() => onPageChange(page + 1)}
              disabled={page === totalPages}
              className="p-2 rounded-lg bg-dark-400 text-gray-400 hover:text-white disabled:opacity-50 disabled:cursor-not-allowed"
            >
              <ChevronRight className="w-5 h-5" />
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
