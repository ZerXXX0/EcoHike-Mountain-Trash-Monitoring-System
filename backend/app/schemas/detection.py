"""
Detection Schemas

Pydantic models for API request/response validation.
"""

from datetime import datetime
from typing import Optional
from pydantic import BaseModel, Field, field_validator


class BoundingBoxCreate(BaseModel):
    """Schema for creating a bounding box."""
    
    x: float = Field(..., ge=0, le=1, description="X coordinate (normalized)")
    y: float = Field(..., ge=0, le=1, description="Y coordinate (normalized)")
    width: float = Field(..., ge=0, le=1, description="Width (normalized)")
    height: float = Field(..., ge=0, le=1, description="Height (normalized)")
    class_id: int = Field(..., ge=0, description="Class ID")
    class_name: str = Field(..., min_length=1, max_length=50)
    confidence: float = Field(..., ge=0, le=1, description="Detection confidence")


class BoundingBoxResponse(BoundingBoxCreate):
    """Schema for bounding box in responses."""
    
    id: int
    
    class Config:
        from_attributes = True


class DetectionCreate(BaseModel):
    """Schema for creating a detection from mobile sync."""
    
    id: str = Field(..., min_length=36, max_length=36, description="UUID from mobile")
    created_at: datetime = Field(..., description="When detection was made on device")
    
    # Location (optional)
    latitude: Optional[float] = Field(None, ge=-90, le=90)
    longitude: Optional[float] = Field(None, ge=-180, le=180)
    altitude: Optional[float] = None
    accuracy: Optional[float] = Field(None, ge=0)
    
    # Image as base64
    image_base64: Optional[str] = Field(None, description="Full image as base64")
    thumbnail_base64: Optional[str] = Field(None, description="Thumbnail as base64")
    
    # Detections
    bounding_boxes: list[BoundingBoxCreate] = Field(default_factory=list)
    
    # Device info
    device_id: Optional[str] = Field(None, max_length=100)


class DetectionResponse(BaseModel):
    """Schema for detection in API responses."""
    
    id: str
    created_at: datetime
    synced_at: datetime
    device_created_at: Optional[datetime] = None
    
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    altitude: Optional[float] = None
    accuracy: Optional[float] = None
    
    image_url: Optional[str] = None
    thumbnail_url: Optional[str] = None
    
    device_id: Optional[str] = None
    detection_count: int
    
    bounding_boxes: list[BoundingBoxResponse] = []
    
    class Config:
        from_attributes = True


class DetectionListResponse(BaseModel):
    """Schema for paginated detection list."""
    
    items: list[DetectionResponse]
    total: int
    page: int
    page_size: int
    pages: int


class SyncRequest(BaseModel):
    """Schema for sync request from mobile."""
    
    detections: list[DetectionCreate] = Field(..., min_length=1, max_length=100)


class SyncResponse(BaseModel):
    """Schema for sync response."""
    
    success: bool
    synced_count: int
    failed_ids: list[str] = []
    message: str = ""


class HeatmapPoint(BaseModel):
    """Single point in heatmap data."""
    
    latitude: float
    longitude: float
    count: int
    class_breakdown: dict[str, int] = {}


class HeatmapResponse(BaseModel):
    """Schema for heatmap API response."""
    
    points: list[HeatmapPoint]
    total_detections: int
    bounds: dict[str, float] = {}


class StatsResponse(BaseModel):
    """Schema for statistics response."""
    
    total_detections: int
    total_items: int
    detections_today: int
    detections_this_week: int
    detections_this_month: int
    class_breakdown: dict[str, int]
    recent_activity: list[dict]


class DetectionFilter(BaseModel):
    """Query parameters for filtering detections."""
    
    start_date: Optional[datetime] = None
    end_date: Optional[datetime] = None
    class_ids: Optional[list[int]] = None
    min_confidence: Optional[float] = Field(None, ge=0, le=1)
    has_location: Optional[bool] = None
    device_id: Optional[str] = None
    page: int = Field(1, ge=1)
    page_size: int = Field(20, ge=1, le=100)
