/**
 * API Service
 * 
 * Axios-based HTTP client for backend communication.
 */

import axios, { AxiosInstance } from 'axios';
import type {
  Detection,
  DetectionListResponse,
  DetectionFilter,
  HeatmapResponse,
  StatsResponse,
} from '../types';

const API_URL = import.meta.env.VITE_API_URL || 'http://localhost:8000';

class ApiService {
  private client: AxiosInstance;

  constructor() {
    this.client = axios.create({
      baseURL: `${API_URL}/api/v1`,
      headers: {
        'Content-Type': 'application/json',
      },
    });

    // Response interceptor for error handling
    this.client.interceptors.response.use(
      (response) => response,
      (error) => {
        console.error('API Error:', error.response?.data || error.message);
        throw error;
      }
    );
  }

  // =========================================================================
  // Health Check
  // =========================================================================

  async healthCheck(): Promise<{ status: string; version: string }> {
    const response = await this.client.get('/health');
    return response.data;
  }

  // =========================================================================
  // Detections
  // =========================================================================

  async getDetections(filter?: DetectionFilter): Promise<DetectionListResponse> {
    const params: Record<string, string | number | boolean> = {};

    if (filter) {
      if (filter.start_date) params.start_date = filter.start_date;
      if (filter.end_date) params.end_date = filter.end_date;
      if (filter.class_ids?.length) params.class_ids = filter.class_ids.join(',');
      if (filter.min_confidence !== undefined) params.min_confidence = filter.min_confidence;
      if (filter.has_location !== undefined) params.has_location = filter.has_location;
      if (filter.device_id) params.device_id = filter.device_id;
      if (filter.page) params.page = filter.page;
      if (filter.page_size) params.page_size = filter.page_size;
    }

    const response = await this.client.get('/detections', { params });
    return response.data;
  }

  async getDetection(id: string): Promise<Detection> {
    const response = await this.client.get(`/detections/${id}`);
    return response.data;
  }

  async deleteDetection(id: string): Promise<void> {
    await this.client.delete(`/detections/${id}`);
  }

  // =========================================================================
  // Heatmap
  // =========================================================================

  async getHeatmap(params?: {
    start_date?: string;
    end_date?: string;
    precision?: number;
  }): Promise<HeatmapResponse> {
    const response = await this.client.get('/heatmap', { params });
    return response.data;
  }

  // =========================================================================
  // Statistics
  // =========================================================================

  async getStats(): Promise<StatsResponse> {
    const response = await this.client.get('/stats');
    return response.data;
  }
}

export const api = new ApiService();
export default api;
