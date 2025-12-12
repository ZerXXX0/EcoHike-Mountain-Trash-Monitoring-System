"""
API Routes

RESTful endpoints for the Mountain Trash Monitor backend.
"""

from datetime import datetime
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..config import settings
from ..crud import detection as crud
from ..schemas import (
    DetectionCreate,
    DetectionResponse,
    DetectionListResponse,
    DetectionFilter,
    SyncRequest,
    SyncResponse,
    HeatmapResponse,
    StatsResponse,
    BoundingBoxResponse,
)
from ..services.image_service import ImageService


router = APIRouter(prefix="/api/v1", tags=["API v1"])


# =============================================================================
# Health Check
# =============================================================================

@router.get("/health")
async def health_check():
    """Health check endpoint."""
    return {
        "status": "healthy",
        "version": settings.app_version,
        "timestamp": datetime.utcnow().isoformat(),
    }


# =============================================================================
# Sync Endpoint (for mobile app)
# =============================================================================

@router.post("/sync", response_model=SyncResponse)
async def sync_detections(
    request: Request,
    sync_request: SyncRequest,
    db: AsyncSession = Depends(get_db),
):
    """
    Sync detections from mobile app.
    
    Accepts a batch of detection records with base64 encoded images.
    Idempotent - will skip already synced records.
    """
    synced_count = 0
    failed_ids = []
    
    base_url = str(request.base_url).rstrip("/")
    
    for detection_data in sync_request.detections:
        try:
            # Save images
            image_path = ImageService.save_image_from_base64(
                detection_data.image_base64,
                detection_data.id,
            )
            
            thumbnail_path = ImageService.save_thumbnail_from_base64(
                detection_data.thumbnail_base64,
                detection_data.id,
            )
            
            # If no thumbnail provided, generate from full image
            if not thumbnail_path and image_path:
                thumbnail_path = ImageService.generate_thumbnail(
                    image_path,
                    detection_data.id,
                )
            
            # Create database record
            await crud.create_detection(
                db,
                detection_data,
                image_path=image_path,
                thumbnail_path=thumbnail_path,
            )
            
            synced_count += 1
            
        except Exception as e:
            print(f"Error syncing detection {detection_data.id}: {e}")
            failed_ids.append(detection_data.id)
    
    return SyncResponse(
        success=len(failed_ids) == 0,
        synced_count=synced_count,
        failed_ids=failed_ids,
        message=f"Synced {synced_count} of {len(sync_request.detections)} detections",
    )


# =============================================================================
# Detection CRUD
# =============================================================================

@router.get("/detections", response_model=DetectionListResponse)
async def list_detections(
    request: Request,
    start_date: Optional[datetime] = Query(None),
    end_date: Optional[datetime] = Query(None),
    class_ids: Optional[str] = Query(None, description="Comma-separated class IDs"),
    min_confidence: Optional[float] = Query(None, ge=0, le=1),
    has_location: Optional[bool] = Query(None),
    device_id: Optional[str] = Query(None),
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    db: AsyncSession = Depends(get_db),
):
    """
    List detections with optional filters.
    
    - **start_date**: Filter by start date (inclusive)
    - **end_date**: Filter by end date (inclusive)
    - **class_ids**: Comma-separated list of class IDs to filter by
    - **min_confidence**: Minimum detection confidence
    - **has_location**: Filter by presence of GPS location
    - **page**: Page number (1-indexed)
    - **page_size**: Items per page (max 100)
    """
    
    # Parse class_ids if provided
    parsed_class_ids = None
    if class_ids:
        try:
            parsed_class_ids = [int(x.strip()) for x in class_ids.split(",")]
        except ValueError:
            raise HTTPException(400, "Invalid class_ids format")
    
    filter_params = DetectionFilter(
        start_date=start_date,
        end_date=end_date,
        class_ids=parsed_class_ids,
        min_confidence=min_confidence,
        has_location=has_location,
        device_id=device_id,
        page=page,
        page_size=page_size,
    )
    
    detections, total = await crud.get_detections(db, filter_params)
    
    base_url = str(request.base_url).rstrip("/")
    
    # Convert to response format
    items = [
        _detection_to_response(d, base_url)
        for d in detections
    ]
    
    pages = (total + page_size - 1) // page_size if total > 0 else 0
    
    return DetectionListResponse(
        items=items,
        total=total,
        page=page,
        page_size=page_size,
        pages=pages,
    )


@router.get("/detections/{detection_id}", response_model=DetectionResponse)
async def get_detection(
    request: Request,
    detection_id: str,
    db: AsyncSession = Depends(get_db),
):
    """Get a single detection by ID."""
    
    detection = await crud.get_detection(db, detection_id)
    
    if not detection:
        raise HTTPException(404, "Detection not found")
    
    base_url = str(request.base_url).rstrip("/")
    return _detection_to_response(detection, base_url)


@router.delete("/detections/{detection_id}")
async def delete_detection(
    detection_id: str,
    db: AsyncSession = Depends(get_db),
):
    """Delete a detection by ID."""
    
    # Delete images first
    ImageService.delete_images(detection_id)
    
    # Delete database record
    success = await crud.delete_detection(db, detection_id)
    
    if not success:
        raise HTTPException(404, "Detection not found")
    
    return {"message": "Detection deleted successfully"}


# =============================================================================
# Heatmap & Statistics
# =============================================================================

@router.get("/heatmap", response_model=HeatmapResponse)
async def get_heatmap(
    start_date: Optional[datetime] = Query(None),
    end_date: Optional[datetime] = Query(None),
    precision: int = Query(3, ge=1, le=6),
    db: AsyncSession = Depends(get_db),
):
    """
    Get heatmap data for geographic visualization.
    
    - **precision**: Decimal precision for grouping (3=~100m, 4=~10m)
    - **start_date**: Filter by start date
    - **end_date**: Filter by end date
    """
    
    points = await crud.get_heatmap_data(
        db,
        precision=precision,
        start_date=start_date,
        end_date=end_date,
    )
    
    total = sum(p.count for p in points)
    
    # Calculate bounds
    bounds = {}
    if points:
        bounds = {
            "min_lat": min(p.latitude for p in points),
            "max_lat": max(p.latitude for p in points),
            "min_lng": min(p.longitude for p in points),
            "max_lng": max(p.longitude for p in points),
        }
    
    return HeatmapResponse(
        points=points,
        total_detections=total,
        bounds=bounds,
    )


@router.get("/stats", response_model=StatsResponse)
async def get_stats(
    db: AsyncSession = Depends(get_db),
):
    """Get detection statistics and dashboard data."""
    
    stats = await crud.get_stats(db)
    return StatsResponse(**stats)


# =============================================================================
# Helpers
# =============================================================================

def _detection_to_response(detection, base_url: str) -> DetectionResponse:
    """Convert database model to API response."""
    
    return DetectionResponse(
        id=detection.id,
        created_at=detection.created_at,
        synced_at=detection.synced_at,
        device_created_at=detection.device_created_at,
        latitude=detection.latitude,
        longitude=detection.longitude,
        altitude=detection.altitude,
        accuracy=detection.accuracy,
        image_url=ImageService.get_image_url(detection.image_path, base_url),
        thumbnail_url=ImageService.get_thumbnail_url(detection.thumbnail_path, base_url),
        device_id=detection.device_id,
        detection_count=len(detection.bounding_boxes),
        bounding_boxes=[
            BoundingBoxResponse(
                id=bbox.id,
                x=bbox.x,
                y=bbox.y,
                width=bbox.width,
                height=bbox.height,
                class_id=bbox.class_id,
                class_name=bbox.class_name,
                confidence=bbox.confidence,
            )
            for bbox in detection.bounding_boxes
        ],
    )
